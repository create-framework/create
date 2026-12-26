"""What SDL leaves to its caller on X11.

Only while SDL runs its X11 driver: SDL has the library open
then, so `load_library` gives the copy SDL calls."""

from std.ffi import _DLHandle

from create._library import load_library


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
