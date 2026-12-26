"""What SDL doesn't say about a window on X11, asked of the X server.

Only for a window SDL opened with its X11 driver: SDL has the library open
then, so `load_library` gives the copy SDL calls."""

from std.ffi import _DLHandle

from create._library import load_library

comptime _ATTRIBUTES_LENGTH = 34
"""The size of an `XWindowAttributes`, in `Int32`s."""

comptime _MAP_STATE = 23
"""Where its `map_state` is, in `Int32`s."""

comptime _IS_VIEWABLE: Int32 = 2


struct X11Window:
    """The X window behind one of SDL's."""

    var x11: _DLHandle
    var display: Int
    var window: Int

    def __init__(out self, display: Int, window: Int) raises:
        self.x11 = load_library("libX11", 6)
        self.display = display
        self.window = window

    def is_visible(self) -> Bool:
        """Whether the window is on the screen. A window manager hides it for
        a moment while it adds a title bar."""
        var attributes = List[Int32](length=_ATTRIBUTES_LENGTH, fill=0)
        _ = self.x11.call["XGetWindowAttributes", Int32](
            self.display, self.window, attributes.unsafe_ptr()
        )
        return attributes[_MAP_STATE] == _IS_VIEWABLE

    def is_framed(self) -> Bool:
        """Whether a window manager has put the window inside a frame of its
        own, which holds the title bar."""
        var root = List[Int](length=1, fill=0)
        var parent = List[Int](length=1, fill=0)
        var children = List[Int](length=1, fill=0)
        var count = List[UInt32](length=1, fill=0)
        var found = self.x11.call["XQueryTree", Int32](
            self.display,
            self.window,
            root.unsafe_ptr(),
            parent.unsafe_ptr(),
            children.unsafe_ptr(),
            count.unsafe_ptr(),
        )
        if found == 0:
            return False
        if children[0] != 0:
            _ = self.x11.call["XFree", Int32](children[0])
        return parent[0] != root[0]


struct IgnoredXErrors:
    """`with IgnoredXErrors():` ignores the X errors that arrive in the block,
    where Xlib's own handler prints one and ends the program."""

    var x11: _DLHandle
    var previous: Int

    def __init__(out self) raises:
        self.x11 = load_library("libX11", 6)
        self.previous = 0

    def __enter__(mut self):
        self.previous = self.x11.call["XSetErrorHandler", Int](_ignore)

    def __exit__(mut self):
        _ = self.x11.call["XSetErrorHandler", Int](self.previous)


def _ignore(display: Int, error: Int) abi("C") -> Int32:
    """The handler; Xlib ignores what it returns."""
    return 0
