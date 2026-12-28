from .point import Point32
from .transform import Transform


struct _Transform32(Copyable, ImplicitlyCopyable, Movable):
    """A finished `Transform` rounded to `Float32`, to place the pixels a
    `Shader` shades: a graphics card may have no `Float64` at all.

    It only moves points. Transforms are combined and inverted as `Transform`s
    and rounded once, at the end, so the rounding doesn't build up."""

    var _xx: Float32
    var _xy: Float32
    var _x0: Float32
    var _yx: Float32
    var _yy: Float32
    var _y0: Float32

    def __init__(out self):
        """One that changes nothing."""
        self._xx = 1
        self._xy = 0
        self._x0 = 0
        self._yx = 0
        self._yy = 1
        self._y0 = 0

    def __init__(out self, transform: Transform):
        """`transform`, rounded."""
        self._xx = Float32(transform._xx)
        self._xy = Float32(transform._xy)
        self._x0 = Float32(transform._x0)
        self._yx = Float32(transform._yx)
        self._yy = Float32(transform._yy)
        self._y0 = Float32(transform._y0)

    @always_inline
    def apply(self, point: Point32) -> Point32:
        """Where `point` ends up."""
        return Point32(
            self._xx * point.x + self._xy * point.y + self._x0,
            self._yx * point.x + self._yy * point.y + self._y0,
        )
