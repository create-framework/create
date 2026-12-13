struct FillRule(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """How a `Shape` decides what its outlines enclose, where they overlap
    or cross: which places are inside and which are holes.

    Both rules count how many times the outlines wind round a point, each
    one running counter-clockwise adding one and each running clockwise
    taking one away.

    | Rule | Inside where the count is |
    |---|---|
    | `EVEN_ODD` | Odd: an outline inside another is a hole, whichever way each runs (the default) |
    | `NONZERO` | Anything but 0: an outline inside another is a hole only when it runs the other way |

    Under `EVEN_ODD` a ring is two circles, one inside the other, and a
    five-pointed star drawn as one crossing outline has a hole in its
    middle. Under `NONZERO` the star is solid, as a `Polygon` always is,
    and a ring needs its inner circle to run the other way.

    It is part of the `Shape`, not of the style, so `shape.contains` agrees
    with what `canvas.draw(shape)` fills. A type of its own, so a bare
    number never passes for one.
    """

    var value: Int

    comptime EVEN_ODD = FillRule(0)
    comptime NONZERO = FillRule(1)

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: FillRule) -> Bool:
        return self.value == other.value

    def __ne__(self, other: FillRule) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        if self == FillRule.EVEN_ODD:
            writer.write("FillRule.EVEN_ODD")
        elif self == FillRule.NONZERO:
            writer.write("FillRule.NONZERO")
        else:
            writer.write("FillRule(", self.value, ")")
