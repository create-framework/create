# A type of its own, not an `Int`: `mode` sits ahead of `width`/`height` in
# `run`'s signature, where an `Int` would make `run("T", 800)` a silently
# valid mode. The constructor is not `@implicit` for the same reason. One
# value is exactly one mode, which independent bools could not guarantee.
struct WindowMode(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """How the window presents itself: `run`'s `mode`, and
    read with `app.window.mode()`.

    `WINDOWED` is the default. Compare modes with `==`.
    """

    var value: Int

    comptime WINDOWED = WindowMode(0)
    """An ordinary decorated window of the design size."""
    comptime FULLSCREEN = WindowMode(1)
    """The whole display, with the design scaled onto it."""
    comptime BORDERLESS = WindowMode(2)
    """A window of the design size with no title bar or border."""
    comptime MAXIMIZED = WindowMode(3)
    """A decorated window filling the display's work area, with the design
    scaled onto it."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: WindowMode) -> Bool:
        return self.value == other.value

    def __ne__(self, other: WindowMode) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        comptime for i in range(len(_NAMED_MODES)):
            comptime entry = _NAMED_MODES[i]
            if self == entry[0]:
                writer.write("WindowMode.", entry[1])
                return
        writer.write("WindowMode(", self.value, ")")

    @staticmethod
    def from_name(name: String) -> Optional[WindowMode]:
        """The mode whose constant is `name`, in upper or lower case:
        `"fullscreen"`, `"borderless"`. `None` for an unknown name: for a
        setting read from a file, where a misspelled constant would have
        failed to compile.
        """
        var upper = name.upper()
        comptime for i in range(len(_NAMED_MODES)):
            comptime entry = _NAMED_MODES[i]
            if upper == entry[1]:
                return entry[0]
        return None


# Every `WindowMode` constant with its name, for printing and `from_name`.
comptime _NAMED_MODES = [
    (WindowMode.WINDOWED, StaticString("WINDOWED")),
    (WindowMode.FULLSCREEN, StaticString("FULLSCREEN")),
    (WindowMode.BORDERLESS, StaticString("BORDERLESS")),
    (WindowMode.MAXIMIZED, StaticString("MAXIMIZED")),
]
