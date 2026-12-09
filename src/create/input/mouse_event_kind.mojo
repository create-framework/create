struct MouseEventKind(
    Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """What happened in a `MouseEvent`: the pointer moving, a button going
    down or coming up, or the wheel turning. Compare kinds with `==`:
    `event.kind == MouseEventKind.MOVE`.
    """

    var value: Int

    comptime PRESS = MouseEventKind(0)
    """A button went down."""
    comptime RELEASE = MouseEventKind(1)
    """A button came up, or was let go because the window lost focus."""
    comptime MOVE = MouseEventKind(2)
    """The pointer moved."""
    comptime WHEEL = MouseEventKind(3)
    """The wheel turned, or a trackpad scrolled."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: MouseEventKind) -> Bool:
        return self.value == other.value

    def __ne__(self, other: MouseEventKind) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        if self == MouseEventKind.PRESS:
            writer.write("MouseEventKind.PRESS")
        elif self == MouseEventKind.RELEASE:
            writer.write("MouseEventKind.RELEASE")
        elif self == MouseEventKind.MOVE:
            writer.write("MouseEventKind.MOVE")
        elif self == MouseEventKind.WHEEL:
            writer.write("MouseEventKind.WHEEL")
        else:
            writer.write("MouseEventKind(", self.value, ")")
