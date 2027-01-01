from std.math import max, min
from std.reflection import call_location

from create._stop import _stop


struct BlendMode(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """How a shape, glyph, or image combines with what is already rendered.

    Set with `canvas.blend_mode` or the `blend_mode` keyword of
    `canvas.style`/`Style`, and read by every render call after it, like any
    other style setting. Each mode is a per-channel formula over the source
    colour `s` and the colour already there, `d`, both as fractions of 255:

    | Mode | Result | Looks like |
    |---|---|---|
    | `NORMAL` | `s` | Paint over paint: the default |
    | `ADD` | `d + s` | Light: glows, sparks, fire. Only brightens |
    | `SUBTRACT` | `d - s` | Removing light. Only darkens |
    | `MULTIPLY` | `d * s` | Stacked tinted film: shadows. Only darkens |
    | `SCREEN` | `1 - (1 - d) * (1 - s)` | Projected light. Only brightens, softer than `ADD` |

    Results are clamped to `[0, 1]`. The source's alpha (after `opacity`)
    scales how much of the effect shows, so a half-transparent `ADD` adds
    half as much. The framebuffer's own alpha channel always composites
    source-over, whatever the mode.

    Modes apply to render calls, not to `canvas.background`, which always
    paints normally. A shape's fill and its stroke overlap along the edge,
    so under a mode that accumulates (`ADD`, `MULTIPLY`, ...) the overlap
    shows twice; switch the stroke off for a clean glow. A shadow is
    combined by its caster's mode, so under `ADD` it brightens rather than
    darkens.

    ```mojo
    with canvas.style(blend_mode=BlendMode.ADD, stroke_enabled=False):
        for p in self.sparks:
            canvas.circle(p.position, 6)
    ```
    """

    var _value: Int

    comptime NORMAL = BlendMode(0)
    comptime ADD = BlendMode(1)
    comptime MULTIPLY = BlendMode(2)
    comptime SUBTRACT = BlendMode(3)
    comptime SCREEN = BlendMode(4)

    @always_inline
    def __init__(out self, value: Int):
        """The mode numbered `value`, from 0 to 4 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 4):
            _stop(
                "BlendMode",
                String("value must be from 0 to 4, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The mode's number, which `BlendMode(value)` turns back into it."""
        return self._value

    def __eq__(self, other: BlendMode) -> Bool:
        return self._value == other._value

    def __ne__(self, other: BlendMode) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        if self == BlendMode.NORMAL:
            writer.write("BlendMode.NORMAL")
        elif self == BlendMode.ADD:
            writer.write("BlendMode.ADD")
        elif self == BlendMode.MULTIPLY:
            writer.write("BlendMode.MULTIPLY")
        elif self == BlendMode.SUBTRACT:
            writer.write("BlendMode.SUBTRACT")
        else:
            writer.write("BlendMode.SCREEN")


def _blend_lanes[
    w: Int
](
    src: SIMD[DType.uint32, w],
    dst: SIMD[DType.uint32, w],
    a: SIMD[DType.uint32, w],
    mode: BlendMode,
) -> SIMD[DType.uint32, w]:
    """`w // 4` RGBA pixels of `dst` with `src` composited by `mode`.

    Lanes are widened bytes, 0 to 255. `src` carries `255` in its alpha
    lanes rather than the colour's alpha, as in `_raster.fill_span`, and `a`
    holds each pixel's alpha in all four of its lanes. Every mode is the
    lerp from `dst` towards its blend result by `a`, except `ADD` and
    `SUBTRACT`, which add or take away `src * a` outright; the alpha lanes
    composite source-over in every mode. The one formula for all modes but
    `NORMAL`, so `_raster.blend`, `_raster.fill_span`, and `Image.blend`
    cannot disagree about one.

    Those formulas hold over an opaque `dst`. Over a translucent one, the
    mode applies only as far as `dst` is there: as `Color.over` does, the
    source counts by its alpha times what of it `dst` doesn't cover, and the
    mode's result by `dst`'s alpha. So over a transparent pixel every mode
    leaves the source as it is, rather than blending it with black.
    """
    var av = a
    var iav = SIMD[DType.uint32, w](255) - a
    var over = (src * av + dst * iav) // 255
    var blended = over
    if mode == BlendMode.ADD:
        blended = min(dst + src * av // 255, SIMD[DType.uint32, w](255))
    elif mode == BlendMode.SUBTRACT:
        blended = dst - min(dst, src * av // 255)
    elif mode == BlendMode.MULTIPLY:
        blended = ((src * dst // 255) * av + dst * iav) // 255
    elif mode == BlendMode.SCREEN:
        blended = ((src + dst - src * dst // 255) * av + dst * iav) // 255
    var alpha_lane = SIMD[DType.bool, w](fill=False)
    comptime for i in range(3, w, 4):
        alpha_lane[i] = True
    var full = SIMD[DType.uint32, w](255)
    if alpha_lane.select(dst, full).reduce_min() == 255:
        return alpha_lane.select(over, blended)
    # Each pixel's own alpha, in every one of its lanes.
    var b = SIMD[DType.uint32, w](0)
    comptime for i in range(w):
        b[i] = dst[i - i % 4 + 3]
    var top = av * (full - b)
    var under = b * 255
    var total = max(top + under, SIMD[DType.uint32, w](1))
    var mixed = (src * top + blended * under + total // 2) // total
    return alpha_lane.select(over, mixed)
