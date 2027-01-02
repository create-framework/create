from std.reflection import call_location

from create._stop import _stop


# A type of its own, not an `Int`: `mode` sits ahead of `width`/`height` in
# `run`'s signature, where an `Int` would make `run("T", 800)` a silently
# valid mode. The constructor is not `@implicit` for the same reason. One
# value is exactly one mode, which independent bools could not guarantee.
struct WindowMode(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """How the window presents itself: `run`'s `mode`, and
    read with `app.window.mode()`.

    `WINDOWED` is the default. Compare modes with `==`.
    """

    var _value: Int

    comptime WINDOWED = WindowMode(0)
    """An ordinary decorated window of the design size."""
    comptime FULLSCREEN = WindowMode(1)
    """The whole display, with the design scaled onto it."""
    comptime BORDERLESS = WindowMode(2)
    """A window of the design size with no title bar or border."""
    comptime MAXIMIZED = WindowMode(3)
    """A decorated window filling the display's work area, with the design
    scaled onto it."""

    @always_inline
    def __init__(out self, value: Int):
        """The mode numbered `value`, from 0 to 3 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 3):
            _stop(
                "WindowMode",
                String("value must be from 0 to 3, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The mode's number, which `WindowMode(value)` turns back into it."""
        return self._value

    def __eq__(self, other: WindowMode) -> Bool:
        return self._value == other._value

    def __ne__(self, other: WindowMode) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        if self == WindowMode.WINDOWED:
            writer.write("WindowMode.WINDOWED")
        elif self == WindowMode.FULLSCREEN:
            writer.write("WindowMode.FULLSCREEN")
        elif self == WindowMode.BORDERLESS:
            writer.write("WindowMode.BORDERLESS")
        else:
            writer.write("WindowMode.MAXIMIZED")
