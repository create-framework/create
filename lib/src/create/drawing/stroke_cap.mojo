from std.reflection import call_location

from create._stop import _stop


struct StrokeCap(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """How the two open ends of a stroked line or curve are finished.

    | Cap | End |
    |---|---|
    | `FLAT` | Square, flush with the end point (the default) |
    | `ROUND` | A half disc, its diameter the stroke thickness |
    | `SQUARE` | Square, pushed out past the end point by half the thickness |

    SVG and many libraries call `FLAT` a "butt" cap.

    Only open ends have caps: a `Line`, a `Bezier`, an `Arc` short of a whole
    turn, and an open `Spline`. A closed curve and the stroke of a region
    (rectangle, circle, triangle, sector, polygon) have none, unless the
    stroke is dashed (`StrokeDash`): then each dash has two. A line of no
    length draws a dot under `ROUND`, a square lined up with the local axes
    under `SQUARE`, and nothing under `FLAT`.

    Set with `canvas.stroke_cap(cap)`, `Style(stroke_cap=)`, or
    `canvas.style(stroke_cap=)`; like all style, it lasts for every frame when
    set in `__init__`, and until the end of the frame when set in `update`. A
    type of its own, so a bare number never passes for one.
    """

    var _value: Int

    comptime FLAT = StrokeCap(0)
    comptime ROUND = StrokeCap(1)
    comptime SQUARE = StrokeCap(2)

    @always_inline
    def __init__(out self, value: Int):
        """The cap numbered `value`, from 0 to 2 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 2):
            _stop(
                "StrokeCap",
                String("value must be from 0 to 2, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The cap's number, which `StrokeCap(value)` turns back into it."""
        return self._value

    def __eq__(self, other: StrokeCap) -> Bool:
        return self._value == other._value

    def __ne__(self, other: StrokeCap) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        if self == StrokeCap.FLAT:
            writer.write("StrokeCap.FLAT")
        elif self == StrokeCap.ROUND:
            writer.write("StrokeCap.ROUND")
        else:
            writer.write("StrokeCap.SQUARE")
