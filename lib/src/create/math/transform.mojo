from .number import Number
from std.math import sin, cos

from .matrix import Matrix
from .point import Point
from .vector import Vector
from create._stop import _stop
from std.reflection import call_location


struct Transform(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """A change of position applied to points: moving, turning, scaling,
    mirroring, and shearing, or any combination of them.

    Build one from its parts, which apply in a fixed order: scaled first,
    then turned, then moved.

    ```mojo
    var placed = Transform(translation=Vector(100, 0), rotation=PI / 4, scale=2)
    var stretched = Transform(scale_x=2, scale_y=0.5)
    var mirrored = Transform(scale_x=-1)
    var turned = Transform(rotation=PI / 4, about=(50, 50))
    ```

    `Transform()` changes nothing. It turns and scales about the origin, or
    about the point given as `about`. `translation` is how far it moves, and
    `position`, in its place, the point it moves to. `a @ b` combines two transforms into one
    that does both, and the one on the right happens first.
    `t.apply(point)` moves a point, and `t.apply(vector)` turns and scales a
    vector without moving it, since a vector is a movement rather than a
    place. `t.inverse()` undoes `t`, when
    `t.is_invertible()`. `t.translation()`, `t.rotation()`, `t.scale_x()`, and
    `t.scale_y()` read its parts back.

    A transform is the top two rows of a 3 by 3 matrix whose bottom row is
    always `0 0 1`, which is what makes it affine: straight lines stay
    straight, and parallel lines stay parallel. `Matrix[3, 3](t)` gives the
    full matrix, and `Transform(matrix)` converts one back.
    """

    var _xx: Float64
    var _xy: Float64
    var _x0: Float64
    var _yx: Float64
    var _yy: Float64
    var _y0: Float64

    def __init__(
        out self,
        *,
        translation: Vector = Vector.ZERO,
        rotation: Number = 0.0,
        scale: Number = 1.0,
        scale_x: Number = 1.0,
        scale_y: Number = 1.0,
        about: Point = (0, 0),
    ):
        """Scaled by `scale`, then turned counter-clockwise by `rotation`
        radians, both about the point `about`, then moved by `translation`.

        `scale_x` and `scale_y` stretch it further, across and up and down:
        each multiplies `scale`. A negative one mirrors it, so `scale_x=-1`
        swaps left and right."""
        var c = cos(Float64(rotation))
        var s = sin(Float64(rotation))
        var across = Float64(scale) * Float64(scale_x)
        var up = Float64(scale) * Float64(scale_y)
        self._xx = c * across
        self._xy = 0.0 - s * up  # not -s * up, which prints -0.0
        self._yx = s * across
        self._yy = c * up
        # What puts `about` back where it was, and then the translation.
        self._x0 = translation.x + (
            about.x - (self._xx * about.x + self._xy * about.y)
        )
        self._y0 = translation.y + (
            about.y - (self._yx * about.x + self._yy * about.y)
        )

    def __init__(
        out self,
        *,
        position: Point,
        rotation: Number = 0.0,
        scale: Number = 1.0,
        scale_x: Number = 1.0,
        scale_y: Number = 1.0,
        about: Point = (0, 0),
    ):
        """Scaled and turned about the point `about`, as by the other
        constructor, then moved so that `about` ends up at `position`. Leave
        `about` out to place what is drawn round the origin:
        `Transform(position=ship.position, rotation=ship.heading)`."""
        self = Self(
            translation=position - about,
            rotation=rotation,
            scale=scale,
            scale_x=scale_x,
            scale_y=scale_y,
            about=about,
        )

    def __init__(
        out self,
        *,
        _xx: Float64,
        _xy: Float64,
        _x0: Float64,
        _yx: Float64,
        _yy: Float64,
        _y0: Float64,
    ):
        """The six numbers, for the library's own use."""
        self._xx = _xx
        self._xy = _xy
        self._x0 = _x0
        self._yx = _yx
        self._yy = _yy
        self._y0 = _y0

    @always_inline
    def __init__(out self, matrix: Matrix[3, 3]):
        """The transform `matrix` describes. A `matrix` whose bottom row
        isn't `0 0 1` stops the program: such a matrix is a perspective
        transform, which a `Transform` can't hold."""
        if (
            matrix._entry(2, 0) != 0.0
            or matrix._entry(2, 1) != 0.0
            or matrix._entry(2, 2) != 1.0
        ):
            _stop(
                "Transform",
                String(
                    "the matrix's bottom row must be 0 0 1, got ",
                    matrix._entry(2, 0),
                    " ",
                    matrix._entry(2, 1),
                    " ",
                    matrix._entry(2, 2),
                ),
                call_location(),
            )
        self._xx = matrix._entry(0, 0)
        self._xy = matrix._entry(0, 1)
        self._x0 = matrix._entry(0, 2)
        self._yx = matrix._entry(1, 0)
        self._yy = matrix._entry(1, 1)
        self._y0 = matrix._entry(1, 2)

    def __matmul__(self, rhs: Self) -> Self:
        """The transform that does `rhs` first, then `self`."""
        return Self(
            _xx=self._xx * rhs._xx + self._xy * rhs._yx,
            _xy=self._xx * rhs._xy + self._xy * rhs._yy,
            _x0=self._xx * rhs._x0 + self._xy * rhs._y0 + self._x0,
            _yx=self._yx * rhs._xx + self._yy * rhs._yx,
            _yy=self._yx * rhs._xy + self._yy * rhs._yy,
            _y0=self._yx * rhs._x0 + self._yy * rhs._y0 + self._y0,
        )

    def apply(self, point: Point) -> Point:
        """Where `point` ends up: turned, scaled, and moved."""
        var p = self._apply_xy(point.x, point.y)
        return Point(p[0], p[1])

    def apply(self, vector: Vector) -> Vector:
        """`vector` turned, scaled, and sheared, but not moved: a movement is
        the same wherever it starts, so the translation doesn't change it."""
        return Vector(
            self._xx * vector.x + self._xy * vector.y,
            self._yx * vector.x + self._yy * vector.y,
        )

    def _apply_xy[
        w: SIMDLength, //
    ](self, x: SIMD[DType.float64, w], y: SIMD[DType.float64, w]) -> Tuple[
        SIMD[DType.float64, w], SIMD[DType.float64, w]
    ]:
        """The point `(x, y)` moved, as plain numbers, for the renderer's
        per-vertex loops; `w` points at once, a lane each, for its per-pixel
        ones."""
        return (
            self._xx * x + self._xy * y + self._x0,
            self._yx * x + self._yy * y + self._y0,
        )

    def translation(self) -> Vector:
        """How far it moves the origin. For a transform that turns or scales
        about another point, this includes the movement that causes."""
        return Vector(self._x0, self._y0)

    def rotation(self) -> Float64:
        """How far it turns, in radians counter-clockwise, from `-PI` to `PI`.
        One that mirrors is read as mirrored up and down, then turned, so
        `Transform(scale_x=-1)` has a rotation of `PI` and a `scale_y` of
        -1, which move every point to the same place."""
        if self._xx == 0.0 and self._yx == 0.0:
            # Nothing is left of the x axis, so the y axis tells.
            return Vector(self._yy, -self._xy).angle()
        return Vector(self._xx, self._yx).angle()

    def scale_x(self) -> Float64:
        """How many times as wide it makes what it is applied to, before
        turning it: 0 or more, since a transform that mirrors has a negative
        `scale_y`."""
        return Vector(self._xx, self._yx).magnitude()

    def scale_y(self) -> Float64:
        """How many times as tall it makes what it is applied to, before
        turning it: below 0 for a transform that mirrors."""
        var across = self.scale_x()
        if across == 0.0:
            return Vector(self._xy, self._yy).magnitude()
        return (self._xx * self._yy - self._xy * self._yx) / across

    def is_invertible(self) -> Bool:
        """Whether `inverse` can undo this transform. `False` for one that
        squashes everything onto a line or a point, such as `scale=0`, and
        for one holding NaN."""
        # A flat transform's two rows are parallel, which makes this 0. In one
        # combined from several, rounding can leave the rows a little apart,
        # by an amount that goes with their lengths, and an inverse would blow
        # that up into huge numbers that mean nothing.
        var across = Vector(self._xx, self._xy)
        var up = Vector(self._yx, self._yy)
        return (
            abs(across.cross(up)) > 1e-13 * across.magnitude() * up.magnitude()
        )

    def inverse(self) -> Self:
        """The transform that undoes this one: it moves every point back to
        where it started.

        A transform that squashes everything onto a line or a point, such as
        `scale=0`, can't be undone, and its inverse holds meaningless numbers
        rather than raising an error. `is_invertible` tells the two apart."""
        var det = self._xx * self._yy - self._xy * self._yx
        var xx = self._yy / det
        var xy = -self._xy / det
        var yx = -self._yx / det
        var yy = self._xx / det
        return Self(
            _xx=xx,
            _xy=xy,
            _x0=-(xx * self._x0 + xy * self._y0),
            _yx=yx,
            _yy=yy,
            _y0=-(yx * self._x0 + yy * self._y0),
        )

    def __eq__(self, other: Self) -> Bool:
        return (
            self._xx == other._xx
            and self._xy == other._xy
            and self._x0 == other._x0
            and self._yx == other._yx
            and self._yy == other._yy
            and self._y0 == other._y0
        )

    def __ne__(self, other: Self) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        # The full matrix is the only source form that holds every transform,
        # shears included.
        writer.write("Transform(", Matrix[3, 3](self), ")")
