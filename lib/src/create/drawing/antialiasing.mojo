from std.math import max
from std.reflection import call_location

from create._stop import _stop


# A type of its own, like `RenderBackend` and `WindowMode`: an `Int` in
# `run`'s signature would make a bare number silently valid, and the
# constructor is not `@implicit` for the same reason.
struct Antialiasing(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """How smoothly the edges of shapes are drawn.

    `run`'s `antialiasing` argument is the starting level; `canvas.set_antialiasing`
    changes it for the whole frame it is called in and every later one.

    The levels name a quality, not a technique, because each backend reaches
    it its own way:

    | Level | GPU (MSAA samples) | CPU (samples per pixel) |
    |---|---|---|
    | `OFF` | none | 1, the pixel centre |
    | `LOW` | 2 | 2 x 2 |
    | `MEDIUM` | 4 | 4 x 4 |
    | `HIGH` | 8 | 8 x 8 |

    The GPU draws the frame into an offscreen multisampled framebuffer and
    resolves it. Where the graphics card has no such sample count, the frame
    gets the next one up, or else the most there are, and fewer when the card
    is short of memory. The CPU replays each shape through its own
    rasteriser on a grid that much finer and composites the coverage once,
    fill and stroke together, so a shape's edge has no seam between the two.
    Shapes only: text and images are smooth already. A clip's edge is
    antialiased like a shape's on both. Pixel reads and `save_image` replay
    on the CPU at the same level, under either backend.
    """

    var _value: Int

    comptime OFF = Antialiasing(0)
    """Hard, aliased edges."""
    comptime LOW = Antialiasing(1)
    """Some smoothing, at little cost."""
    comptime MEDIUM = Antialiasing(2)
    """Smooth edges. The default."""
    comptime HIGH = Antialiasing(3)
    """The smoothest edges, at the most cost."""

    @always_inline
    def __init__(out self, value: Int):
        """The level numbered `value`, from 0 to 3 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 3):
            _stop(
                "Antialiasing",
                String("value must be from 0 to 3, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The level's number, which `Antialiasing(value)` turns back into it.
        """
        return self._value

    def __eq__(self, other: Antialiasing) -> Bool:
        return self._value == other._value

    def __ne__(self, other: Antialiasing) -> Bool:
        return self._value != other._value

    def _gpu_samples(self) -> Int:
        """The samples a pixel the GPU backend asks for: 0, 2, 4, or 8."""
        return 0 if self == Antialiasing.OFF else 1 << self._value

    def _cpu_grid(self) -> Int:
        """Samples along each axis of a pixel on the CPU: 1, 2, 4, or 8."""
        return 1 << self._value

    def _lower(self) -> Antialiasing:
        """The next level down, `OFF` staying `OFF`."""
        return Antialiasing(max(self._value - 1, 0))

    def write_to[W: Writer](self, mut writer: W):
        if self == Antialiasing.OFF:
            writer.write("Antialiasing.OFF")
        elif self == Antialiasing.LOW:
            writer.write("Antialiasing.LOW")
        elif self == Antialiasing.MEDIUM:
            writer.write("Antialiasing.MEDIUM")
        else:
            writer.write("Antialiasing.HIGH")
