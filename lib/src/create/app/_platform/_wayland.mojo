"""When a window on Wayland can show another frame, asked of the display server.

Only for a window SDL opened with its Wayland driver: SDL has the library open
then, so `load_library` gives the copy SDL calls.

A graphics driver that waits for the display waits for the server to ask for a
frame, and a server asks for none while the window is covered, minimised, or on
another workspace. The driver then never returns, and the program freezes. So
the wait is done here, where it can end, and the driver is told not to wait.
SDL's own OpenGL windows do the same.

Every function used here is in Wayland 1.11 and later, which is older than SDL
itself takes. `wl_display_dispatch_queue_timeout` would do most of
`_wait_for_answer`, but a program built with `mojo build` can run on a system
whose library doesn't have it.
"""

from std.ffi import _DLHandle, external_call
from std.time import perf_counter_ns

from create._library import load_library

comptime _LONGEST_WAIT = 50_000_000
"""The most nanoseconds to wait for the server: a hidden window's program goes on
at 20 frames a second."""

comptime _SURFACE_FRAME: UInt32 = 3
"""`wl_surface.frame`, by its number in the protocol."""

comptime _POLLIN: Int32 = 1
"""`poll`'s flag for a file with something to read."""


comptime _Answer = def(Int, Int, UInt32) thin abi("C") -> None
"""A `wl_callback_listener`, which holds nothing but its `done`."""


struct WaylandFrames(Movable):
    """The frames the server asks for on one surface."""

    var _wayland: _DLHandle
    var _display: Int
    var _queue: Int
    """An event queue of this struct's own, so waiting on it runs none of SDL's
    handlers."""
    var _surface: Int
    """The surface, as an object whose events go to `_queue`."""
    var _callback: Int
    """What the server answers when it wants the next frame, 0 when it has
    been answered."""
    var _answered: List[Int32]
    """Whether it has, as 0 or 1. On the heap, where `_answer` writes it."""
    var _listener: List[_Answer]
    """`_answer`, on the heap too: the library keeps its address."""

    def __init__(out self, display: Int, surface: Int) raises:
        """For the `wl_surface` at `surface`, on the `wl_display` at
        `display`."""
        self._wayland = load_library("libwayland-client", 0)
        self._display = display
        self._queue = self._wayland.call["wl_display_create_queue", Int](
            display
        )
        self._surface = self._wayland.call["wl_proxy_create_wrapper", Int](
            surface
        )
        self._wayland.call["wl_proxy_set_queue"](self._surface, self._queue)
        self._callback = 0
        self._answered = [0]
        self._listener = [_answer]

    def __deinit__(deinit self):
        if self._callback != 0:
            self._wayland.call["wl_proxy_destroy"](self._callback)
        self._wayland.call["wl_proxy_wrapper_destroy"](self._surface)
        self._wayland.call["wl_event_queue_destroy"](self._queue)

    def wait(mut self):
        """Return once the server wants another frame after the last, or
        after `_LONGEST_WAIT`. Call it just before a frame is shown: showing the
        frame is what sends the request for the next."""
        if self._callback != 0:
            self._wait_for_answer()
        if self._callback == 0:
            self._ask()

    def _wait_for_answer(mut self):
        var end = Int(perf_counter_ns()) + _LONGEST_WAIT
        while self._answered[0] == 0:
            var left = end - Int(perf_counter_ns())
            if left <= 0:
                return
            # It refuses while events wait in the queue, which are then handled
            # instead. Otherwise `_read_events` has to follow.
            var is_empty = (
                self._wayland.call["wl_display_prepare_read_queue", Int32](
                    self._display, self._queue
                )
                == 0
            )
            if is_empty and not self._read_events(left):
                return
            var dispatched = self._wayland.call[
                "wl_display_dispatch_queue_pending", Int32
            ](self._display, self._queue)
            if dispatched < 0:
                # The server is gone, which SDL reports as a quit.
                return
        self._wayland.call["wl_proxy_destroy"](self._callback)
        self._callback = 0

    def _read_events(self, nanoseconds: Int) -> Bool:
        """Read what the server sends within `nanoseconds` into the queues it is
        for, and return whether it sent anything."""
        # The server answers only a request it has.
        _ = self._wayland.call["wl_display_flush", Int32](self._display)
        # A `pollfd`: the file, then the flags asked for and those it answers
        # with, 16 bits each.
        var file: List[Int32] = [
            self._wayland.call["wl_display_get_fd", Int32](self._display),
            _POLLIN,
        ]
        # Rounded up, or the last wait would be of 0 ms, over and over.
        var ready = external_call["poll", Int32](
            file.unsafe_ptr(),
            UInt64(1),
            Int32((nanoseconds + 999_999) // 1_000_000),
        )
        _ = file^
        if ready <= 0:
            self._wayland.call["wl_display_cancel_read"](self._display)
            return False
        return (
            self._wayland.call["wl_display_read_events", Int32](self._display)
            == 0
        )

    def _ask(mut self):
        self._answered[0] = 0
        # The one argument is the id of the new object, which the library sets.
        var arguments: List[Int] = [0]
        self._callback = self._wayland.call[
            "wl_proxy_marshal_array_constructor_versioned", Int
        ](
            self._surface,
            _SURFACE_FRAME,
            arguments.unsafe_ptr(),
            Int(
                self._wayland.get_symbol[UInt8]("wl_callback_interface").value()
            ),
            self._wayland.call["wl_proxy_get_version", UInt32](self._surface),
        )
        _ = arguments^
        _ = self._wayland.call["wl_proxy_add_listener", Int32](
            self._callback,
            self._listener.unsafe_ptr(),
            self._answered.unsafe_ptr(),
        )


def _answer(answered: Int, callback: Int, time: UInt32) abi("C") -> None:
    """The server's `done`, with the `_answered` it was given to write."""
    Pointer[Int32, MutUntrackedOrigin](unsafe_from_address=answered)[] = 1
