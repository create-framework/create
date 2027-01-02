from create.math import Vector


struct Anchor(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """Which point of a box goes at a position: one value for both axes.

    `Rectangle(position, width, height, anchor=Anchor.BOTTOM)` stands on
    `position` rather than being centred on it, as does
    `canvas.image(image, position, anchor=Anchor.BOTTOM)`. In a user
    interface it says which side of the room it is given a widget is set
    against, such as `Column(align=Anchor.LEFT)`. Text is placed by a
    `TextAlign`, which has its baseline too.

    The nine constants are the nine points of the box:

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
    """

    var value: Int

    comptime TOP = Anchor(0)
    comptime CENTER = Anchor(1)
    comptime BOTTOM = Anchor(2)
    comptime LEFT = Anchor(3)
    comptime RIGHT = Anchor(4)
    comptime TOP_LEFT = Anchor(5)
    comptime BOTTOM_LEFT = Anchor(6)
    comptime TOP_RIGHT = Anchor(7)
    comptime BOTTOM_RIGHT = Anchor(8)

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: Anchor) -> Bool:
        return self.value == other.value

    def __ne__(self, other: Anchor) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        if self == Anchor.TOP:
            writer.write("Anchor.TOP")
        elif self == Anchor.CENTER:
            writer.write("Anchor.CENTER")
        elif self == Anchor.BOTTOM:
            writer.write("Anchor.BOTTOM")
        elif self == Anchor.LEFT:
            writer.write("Anchor.LEFT")
        elif self == Anchor.RIGHT:
            writer.write("Anchor.RIGHT")
        elif self == Anchor.TOP_LEFT:
            writer.write("Anchor.TOP_LEFT")
        elif self == Anchor.BOTTOM_LEFT:
            writer.write("Anchor.BOTTOM_LEFT")
        elif self == Anchor.TOP_RIGHT:
            writer.write("Anchor.TOP_RIGHT")
        elif self == Anchor.BOTTOM_RIGHT:
            writer.write("Anchor.BOTTOM_RIGHT")
        else:
            writer.write("Anchor(", self.value, ")")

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

    # The two axes, decoded for layout. Internal: a program picks a point,
    # not an axis.

    def _left(self) -> Bool:
        return (
            self == Anchor.LEFT
            or self == Anchor.TOP_LEFT
            or self == Anchor.BOTTOM_LEFT
        )

    def _right(self) -> Bool:
        return (
            self == Anchor.RIGHT
            or self == Anchor.TOP_RIGHT
            or self == Anchor.BOTTOM_RIGHT
        )

    def _top(self) -> Bool:
        return (
            self == Anchor.TOP
            or self == Anchor.TOP_LEFT
            or self == Anchor.TOP_RIGHT
        )

    def _bottom(self) -> Bool:
        return (
            self == Anchor.BOTTOM
            or self == Anchor.BOTTOM_LEFT
            or self == Anchor.BOTTOM_RIGHT
        )
