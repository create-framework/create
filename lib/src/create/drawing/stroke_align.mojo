from std.reflection import call_location

from create._stop import _stop


struct StrokeAlign(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """Where a region's stroke sits against the shape's edge.

    | Alignment | Stroke |
    |---|---|
    | `INSIDE` | Within the shape, its outer edge on the shape's (the default) |
    | `CENTER` | Centred on the edge, half its thickness either side |
    | `OUTSIDE` | Around the shape, its inner edge on the shape's |

    The fill always meets the stroke's inner edge, so `OUTSIDE` leaves the
    fill the whole shape and `INSIDE` erodes it by the thickness. The
    default keeps what is drawn within what `contains`, `intersects`, and
    `clip` see. Only regions have an inside: a rectangle, circle, triangle,
    sector, or polygon. Lines and curves are always stroked centred, and a
    self-crossing polygon's seams (edges running through its inside) stay
    centred too.

    Set with `canvas.stroke_alignment(alignment)`, `Style(stroke_alignment=)`,
    or `canvas.style(stroke_alignment=)`; like all style, it lasts for every
    frame when set in `__init__`, and until the end of the frame when set in
    `update`. A type of its own, so a bare number never passes for one.
    """

    var _value: Int

    comptime INSIDE = StrokeAlign(0)
    comptime CENTER = StrokeAlign(1)
    comptime OUTSIDE = StrokeAlign(2)

    @always_inline
    def __init__(out self, value: Int):
        """The alignment numbered `value`, from 0 to 2 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 2):
            _stop(
                "StrokeAlign",
                String("value must be from 0 to 2, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The alignment's number, which `StrokeAlign(value)` turns back into it.
        """
        return self._value

    def __eq__(self, other: StrokeAlign) -> Bool:
        return self._value == other._value

    def __ne__(self, other: StrokeAlign) -> Bool:
        return self._value != other._value

    def _offset_fraction(self) -> Float64:
        """How far out the stroke's outer edge lies past the shape's, as a
        fraction of the thickness: 0 inside, 0.5 centred, 1 outside."""
        if self == StrokeAlign.CENTER:
            return 0.5
        if self == StrokeAlign.OUTSIDE:
            return 1.0
        return 0.0

    def write_to[W: Writer](self, mut writer: W):
        if self == StrokeAlign.INSIDE:
            writer.write("StrokeAlign.INSIDE")
        elif self == StrokeAlign.CENTER:
            writer.write("StrokeAlign.CENTER")
        else:
            writer.write("StrokeAlign.OUTSIDE")
