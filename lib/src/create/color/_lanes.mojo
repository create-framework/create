"""Four RGBA pixels held in 16 SIMD lanes, red, green, blue, and alpha for each
in turn: the helpers the CPU's four-pixel loops share (`_raster.mojo`,
`_image_fill.mojo`)."""

from create.color.color import Color


comptime _ALPHA_LANE = SIMD[DType.bool, 4](False, False, False, True)
"""True in one pixel's alpha lane."""

comptime ALPHA_LANES = _ALPHA_LANE.join(_ALPHA_LANE).join(
    _ALPHA_LANE.join(_ALPHA_LANE)
)
"""True in each pixel's alpha lane."""


@always_inline
def _spread[dtype: DType](four: SIMD[dtype, 4]) -> SIMD[dtype, 16]:
    """Each of four pixels' values in all four of that pixel's lanes."""
    return (
        four.join(four)
        .join(four.join(four))
        .shuffle[0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3]()
    )


@always_inline
def _alpha_of[dtype: DType](lanes: SIMD[dtype, 16]) -> SIMD[dtype, 16]:
    """Each of four pixels' alpha in all four of that pixel's lanes."""
    return lanes.shuffle[
        3, 3, 3, 3, 7, 7, 7, 7, 11, 11, 11, 11, 15, 15, 15, 15
    ]()


@always_inline
def _alphas(bytes: SIMD[DType.uint8, 16]) -> SIMD[DType.uint16, 16]:
    """Each of four RGBA pixels' alpha in all four of that pixel's lanes,
    widened."""
    return _alpha_of(bytes).cast[DType.uint16]()


@always_inline
def _pixel(lanes: SIMD[DType.uint16, 16], k: Int) -> Color:
    """Pixel `k` of four, as a `Color`."""
    return Color(
        UInt8(lanes[4 * k]),
        UInt8(lanes[4 * k + 1]),
        UInt8(lanes[4 * k + 2]),
        UInt8(lanes[4 * k + 3]),
    )


@always_inline
def _lanes_of_colors(
    a: Color, b: Color, c: Color, d: Color
) -> SIMD[DType.uint16, 16]:
    """Four colours as lanes, widened."""
    var one = SIMD[DType.uint8, 4](a.red, a.green, a.blue, a.alpha).join(
        SIMD[DType.uint8, 4](b.red, b.green, b.blue, b.alpha)
    )
    var two = SIMD[DType.uint8, 4](c.red, c.green, c.blue, c.alpha).join(
        SIMD[DType.uint8, 4](d.red, d.green, d.blue, d.alpha)
    )
    return one.join(two).cast[DType.uint16]()
