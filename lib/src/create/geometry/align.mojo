from std.reflection import call_location

from create._stop import _stop
from create.math import Vector


struct Align(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """Which point of a box a position names: one value for both axes.

    The nine constants are the nine points of the box, so a single argument
    says everything `canvas.text_alignment` or a `Rectangle`'s `anchor`
    needs:

    ```
    # # # # # # # # # # # # # # # # # # # # # #
    # TOP_LEFT ———————— TOP ——————— TOP_RIGHT #
    # |                  |                  | #
    # |                  |                  | #
    # LEFT —————————— CENTER —————————— RIGHT #
    # |                  |                  | #
    # |                  |                  | #
    # BOTTOM_LEFT ——— BOTTOM ——— BOTTOM_RIGHT #
    # # # # # # # # # # # # # # # # # # # # # #
    ```

    The one-word constants name an edge's midpoint: `TOP` is top-centre,
    `LEFT` is middle-left, `CENTER` is the middle of the box.

    Edges of the box, not typographic baselines: there is no separate
    `text_baseline`. `TOP` and `BOTTOM` mean the visual top and bottom even
    though y grows upward, because glyphs are not flipped by the coordinate
    system; only their anchor point is mapped.
    """

    var _value: Int

    comptime TOP = Align(0)
    comptime CENTER = Align(1)
    comptime BOTTOM = Align(2)
    comptime LEFT = Align(3)
    comptime RIGHT = Align(4)
    comptime TOP_LEFT = Align(5)
    comptime BOTTOM_LEFT = Align(6)
    comptime TOP_RIGHT = Align(7)
    comptime BOTTOM_RIGHT = Align(8)

    @always_inline
    def __init__(out self, value: Int):
        """The point numbered `value`, from 0 to 8 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 8):
            _stop(
                "Align",
                String("value must be from 0 to 8, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The point's number, which `Align(value)` turns back into it."""
        return self._value

    def __eq__(self, other: Align) -> Bool:
        return self._value == other._value

    def __ne__(self, other: Align) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        if self == Align.TOP:
            writer.write("Align.TOP")
        elif self == Align.CENTER:
            writer.write("Align.CENTER")
        elif self == Align.BOTTOM:
            writer.write("Align.BOTTOM")
        elif self == Align.LEFT:
            writer.write("Align.LEFT")
        elif self == Align.RIGHT:
            writer.write("Align.RIGHT")
        elif self == Align.TOP_LEFT:
            writer.write("Align.TOP_LEFT")
        elif self == Align.BOTTOM_LEFT:
            writer.write("Align.BOTTOM_LEFT")
        elif self == Align.TOP_RIGHT:
            writer.write("Align.TOP_RIGHT")
        else:
            writer.write("Align.BOTTOM_RIGHT")

    def _to_center(self, width: Float64, height: Float64) -> Vector:
        """How far the centre of a `width` by `height` box is from this
        point of it: what to add to the point to reach the centre."""
        var x = 0.0
        var y = 0.0
        if self._left():
            x = width / 2.0
        elif self._right():
            x = -width / 2.0
        if self._top():
            y = -height / 2.0
        elif self._bottom():
            y = height / 2.0
        return Vector(x, y)

    # The two axes, decoded for layout. Internal: a consumer picks a point,
    # not an axis, so only the text layout ever asks which half of one it is.

    def _left(self) -> Bool:
        return (
            self == Align.LEFT
            or self == Align.TOP_LEFT
            or self == Align.BOTTOM_LEFT
        )

    def _right(self) -> Bool:
        return (
            self == Align.RIGHT
            or self == Align.TOP_RIGHT
            or self == Align.BOTTOM_RIGHT
        )

    def _top(self) -> Bool:
        return (
            self == Align.TOP
            or self == Align.TOP_LEFT
            or self == Align.TOP_RIGHT
        )

    def _bottom(self) -> Bool:
        return (
            self == Align.BOTTOM
            or self == Align.BOTTOM_LEFT
            or self == Align.BOTTOM_RIGHT
        )
