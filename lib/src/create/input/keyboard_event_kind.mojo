struct KeyboardEventKind(
    Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """What happened in a `KeyboardEvent`: a key going down, repeating, or
    coming up, or text typed. Compare kinds with `==`:
    `event.kind == KeyboardEventKind.TEXT`.
    """

    var value: Int

    comptime PRESS = KeyboardEventKind(0)
    """A key went down."""
    comptime REPEAT = KeyboardEventKind(1)
    """A held key repeated, at the system's repeat rate."""
    comptime RELEASE = KeyboardEventKind(2)
    """A key came up, or was let go because the window lost focus."""
    comptime TEXT = KeyboardEventKind(3)
    """Text was typed: the event's `text` holds it."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: KeyboardEventKind) -> Bool:
        return self.value == other.value

    def __ne__(self, other: KeyboardEventKind) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        if self == KeyboardEventKind.PRESS:
            writer.write("KeyboardEventKind.PRESS")
        elif self == KeyboardEventKind.REPEAT:
            writer.write("KeyboardEventKind.REPEAT")
        elif self == KeyboardEventKind.RELEASE:
            writer.write("KeyboardEventKind.RELEASE")
        elif self == KeyboardEventKind.TEXT:
            writer.write("KeyboardEventKind.TEXT")
        else:
            writer.write("KeyboardEventKind(", self.value, ")")
