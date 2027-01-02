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

    Text has one more line to anchor by, its baseline: the line its letters
    stand on, which the tail of a "g" hangs below. `BASELINE` is the middle
    of it, and `BASELINE_LEFT` and `BASELINE_RIGHT` its ends. Of text over
    several lines it is the first line's. A box that isn't text has no
    baseline, so for a `Rectangle` or an image these are its bottom edge.

    `TOP` and `BOTTOM` mean the visual top and bottom even
    though y grows upward, because glyphs are not flipped by the coordinate
    system; only their anchor point is mapped.
    """

    var value: Int

    comptime TOP = Align(0)
    comptime CENTER = Align(1)
    comptime BOTTOM = Align(2)
    comptime LEFT = Align(3)
    comptime RIGHT = Align(4)
    comptime TOP_LEFT = Align(5)
    comptime BOTTOM_LEFT = Align(6)
    comptime TOP_RIGHT = Align(7)
    comptime BOTTOM_RIGHT = Align(8)
    comptime BASELINE = Align(9)
    comptime BASELINE_LEFT = Align(10)
    comptime BASELINE_RIGHT = Align(11)

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: Align) -> Bool:
        return self.value == other.value

    def __ne__(self, other: Align) -> Bool:
        return self.value != other.value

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
        elif self == Align.BOTTOM_RIGHT:
            writer.write("Align.BOTTOM_RIGHT")
        elif self == Align.BASELINE:
            writer.write("Align.BASELINE")
        elif self == Align.BASELINE_LEFT:
            writer.write("Align.BASELINE_LEFT")
        elif self == Align.BASELINE_RIGHT:
            writer.write("Align.BASELINE_RIGHT")
        else:
            writer.write("Align(", self.value, ")")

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
            or self == Align.BASELINE_LEFT
        )

    def _right(self) -> Bool:
        return (
            self == Align.RIGHT
            or self == Align.TOP_RIGHT
            or self == Align.BOTTOM_RIGHT
            or self == Align.BASELINE_RIGHT
        )

    def _top(self) -> Bool:
        return (
            self == Align.TOP
            or self == Align.TOP_LEFT
            or self == Align.TOP_RIGHT
        )

    def _bottom(self) -> Bool:
        """Whether it is on the bottom edge, where a box without text has its
        baseline too. Text asks `_baseline` first."""
        return (
            self == Align.BOTTOM
            or self == Align.BOTTOM_LEFT
            or self == Align.BOTTOM_RIGHT
            or self._baseline()
        )

    def _baseline(self) -> Bool:
        return (
            self == Align.BASELINE
            or self == Align.BASELINE_LEFT
            or self == Align.BASELINE_RIGHT
        )
