from ._not_on_gpu import refuse_on_gpu
from .number import NumberOf, _name
from std.math import cos, sin, sqrt
from std.reflection import call_location

from create._stop import _stop
from .constants import PI
from .functions import _atan2
from .point import PointOf


comptime Vector = VectorOf[.float64]
comptime Vector32 = VectorOf[.float32]
"""A `Vector` held in `Float32`, the precision graphics cards calculate in. It
does everything a `Vector` does, with `Point32` in the place of `Point`.
`Vector32(v)` makes one from a `Vector`, and `Vector(v)` turns it back."""


struct VectorOf[dtype: DType](
    Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """A 2D displacement or direction: arithmetic operators, `magnitude`, `normalize`,
    `dot`, `cross`, `reflect`, `distance`, `lerp`, `move_towards`, the angle helpers `from_angle`, `angle`, and
    `rotate`, the magnitude helpers `with_magnitude` and `limit`, and an explicit
    constructor from a `Point`.

    Unlike `Point`, a bare tuple does not convert to one implicitly: a
    displacement literal names its type, `rect.move_by(Vector(3, 4))`.
    Only one type taking a bare tuple is what keeps `canvas.circle((0, 0), 20)`
    unambiguous, and locations are the literals a program writes most;
    displacements mostly arrive from arithmetic (`b - a`, `vel * dt`), which
    already yields a `Vector`.

    Crossing to another type is an explicit constructor: `Vector(p)` is
    the displacement from the origin to the position `p`, and `Point(v)`
    the reverse. Naming the target type is what
    keeps the conversion visible. `xy` returns the components as a plain
    tuple, to destructure: `var (x, y) = v.xy()`.

    Angles are radians counter-clockwise from +x, as everywhere in the
    library (y is up): `Vector.from_angle(a) * speed` aims, `v.angle()`
    reads the heading back, `v.rotate(a)` turns. Like `normalize`, every
    helper returns a new vector and leaves `self` alone.

    The direction constants follow the screen's axes, y up: `UP` is
    `Vector(0, 1)` and `DOWN` is `Vector(0, -1)`, so gravity is
    `Vector.DOWN * 9.81`.
    """

    var x: Scalar[Self.dtype]
    var y: Scalar[Self.dtype]

    def __init__(out self, x: NumberOf[Self.dtype], y: NumberOf[Self.dtype]):
        # Every other constructor calls this one.
        comptime if Self.dtype == .float64:
            refuse_on_gpu["Vector", "use a Vector32"]()
        self.x = x._value
        self.y = y._value

    def __init__(out self, t: Tuple[Scalar[Self.dtype], Scalar[Self.dtype]]):
        self = Self(t[0], t[1])

    def __init__(out self, p: PointOf[Self.dtype]):
        """The displacement from the origin to `p`."""
        self = Self(p.x, p.y)

    def __init__[other: DType, //](out self, v: VectorOf[other]):
        """The same displacement in this type's precision: `Vector32(v)`
        rounds a `Vector` to `Float32`, and `Vector(v)` turns a `Vector32`
        back."""
        self = Self(v.x.cast[Self.dtype](), v.y.cast[Self.dtype]())

    def __add__(self, other: Self) -> Self:
        return Self(self.x + other.x, self.y + other.y)

    def __sub__(self, other: Self) -> Self:
        return Self(self.x - other.x, self.y - other.y)

    def __mul__(self, s: NumberOf[Self.dtype]) -> Self:
        var factor = s._value
        return Self(self.x * factor, self.y * factor)

    def __rmul__(self, s: NumberOf[Self.dtype]) -> Self:
        """`s * v`, the same as `v * s`, so a formula reads as written."""
        return self * s

    def __truediv__(self, s: NumberOf[Self.dtype]) -> Self:
        var divisor = s._value
        return Self(self.x / divisor, self.y / divisor)

    def __neg__(self) -> Self:
        return Self(-self.x, -self.y)

    def __iadd__(mut self, other: Self):
        self.x += other.x
        self.y += other.y

    def __isub__(mut self, other: Self):
        self.x -= other.x
        self.y -= other.y

    def __imul__(mut self, s: NumberOf[Self.dtype]):
        self.x *= s._value
        self.y *= s._value

    def __itruediv__(mut self, s: NumberOf[Self.dtype]):
        self.x /= s._value
        self.y /= s._value

    def __eq__(self, other: Self) -> Bool:
        return self.x == other.x and self.y == other.y

    def __ne__(self, other: Self) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            _name[Self.dtype]("Vector"), "(", self.x, ", ", self.y, ")"
        )

    def magnitude(self) -> Scalar[Self.dtype]:
        """How big it is, its length as an arrow: `Vector(3, 4).magnitude()`
        is 5, by Pythagoras' theorem. A velocity's magnitude is its speed."""
        return sqrt(self.x * self.x + self.y * self.y)

    def magnitude_squared(self) -> Scalar[Self.dtype]:
        """The square of `magnitude`, without its square root: a little
        faster, and enough to compare magnitudes."""
        return self.x * self.x + self.y * self.y

    def normalize(self) -> Self:
        """The vector pointing the same way, of magnitude 1: its direction alone.
        The zero vector has no direction, and gives the zero vector."""
        var m = self.magnitude()
        if m == 0:
            return Self.ZERO
        return Self(self.x / m, self.y / m)

    def dot(self, other: Self) -> Scalar[Self.dtype]:
        """The dot product: how much the two point the same way. For two
        vectors of magnitude 1, 1 when they point the same way, 0 at right
        angles, and -1 when opposite."""
        return self.x * other.x + self.y * other.y

    def cross(self, other: Self) -> Scalar[Self.dtype]:
        """The cross product: which way, and how far, `other` turns from
        this vector. Positive when `other` points counter-clockwise of it
        (to its left), negative when clockwise, and 0 when they are
        parallel. Its size is the area of the parallelogram the two span.

        Exactly zero whenever its two products are equal. Written as one
        subtraction, the compiler may fuse it into a multiply-add, which
        leaves the rounding of the second product behind: parallel vectors,
        a vector with itself even, would come out not quite parallel. The
        sign is the subtraction's either way, as rounding keeps the order of
        the two products."""
        var left = self.x * other.y
        var right = self.y * other.x
        if left == right:
            return 0.0
        return left - right

    def distance(self, other: Self) -> Scalar[Self.dtype]:
        """The magnitude of the difference between the two vectors."""
        return (self - other).magnitude()

    def distance_squared(self, other: Self) -> Scalar[Self.dtype]:
        """The square of `distance`, without its square root."""
        return (self - other).magnitude_squared()

    def lerp(self, other: Self, t: NumberOf[Self.dtype]) -> Self:
        """A new vector `t` of the way from this one to `other`; this one is
        unchanged. Not clamped: `t` outside 0..1 carries on past either end.
        """
        var u = t._value
        return Self(
            self.x + (other.x - self.x) * u, self.y + (other.y - self.y) * u
        )

    @always_inline
    def move_towards(
        self, target: Self, distance: NumberOf[Self.dtype]
    ) -> Self:
        """A new vector up to `distance` closer to `target`, and `target`
        itself once that reaches it, so it never goes past: a velocity
        changing at a steady rate. A `distance` below 0 stops the program."""
        var step = distance._value
        if step < 0:
            _stop(
                "Vector.move_towards",
                String("distance must be 0 or more, got ", step),
                call_location(),
            )
        return self._move_towards(target, step)

    def _move_towards(self, target: Self, step: Scalar[Self.dtype]) -> Self:
        """`move_towards`, by a `step` already checked."""
        var gap = target - self
        var length = gap.magnitude()
        if length <= step:
            return target
        return self + gap * (step / length)

    def reflect(self, normal: Self) -> Self:
        """This vector bounced off a surface, as a ball off a wall: `normal`
        points straight out of the surface, and its magnitude doesn't matter.
        This vector's magnitude is unchanged. The zero vector as `normal` is
        no surface, and leaves the vector as it is."""
        var outward = normal.normalize()
        return self - outward * (2 * self.dot(outward))

    @staticmethod
    def from_angle(
        angle: NumberOf[Self.dtype], magnitude: NumberOf[Self.dtype] = 1.0
    ) -> Self:
        """The vector of `magnitude` pointing at `angle` radians,
        counter-clockwise from +x: `from_angle(0)` is `RIGHT`. A `magnitude`
        below 0 points the opposite way, as a ship in reverse moves."""
        comptime assert Self.dtype.is_floating_point(), "a vector holds floats"
        var turn = angle._value
        var size = magnitude._value
        return Self(cos(turn) * size, sin(turn) * size)

    def angle(self) -> Scalar[Self.dtype]:
        """The heading in radians, counter-clockwise from +x, in
        `[-PI, PI]`. `0` for the zero vector."""
        comptime assert Self.dtype.is_floating_point(), "a vector holds floats"
        return _atan2(self.y, self.x)

    def rotate(self, angle: NumberOf[Self.dtype]) -> Self:
        """This vector turned by `angle` radians, counter-clockwise; its
        magnitude is unchanged."""
        comptime assert Self.dtype.is_floating_point(), "a vector holds floats"
        var turn = angle._value
        var c = cos(turn)
        var s = sin(turn)
        return Self(self.x * c - self.y * s, self.x * s + self.y * c)

    @always_inline
    def with_magnitude(self, magnitude: NumberOf[Self.dtype]) -> Self:
        """This direction at `magnitude`. The zero vector has no direction,
        and gives the zero vector, as with `normalize`. A `magnitude` below 0
        stops the program."""
        var size = magnitude._value
        if size < 0:
            _stop(
                "Vector.with_magnitude",
                String("magnitude must be 0 or more, got ", size),
                call_location(),
            )
        return self._with_magnitude(size)

    def _with_magnitude(self, size: Scalar[Self.dtype]) -> Self:
        """`with_magnitude`, of a `size` already checked."""
        var m = self.magnitude()
        if m == 0:
            return Self.ZERO
        return self * (size / m)

    @always_inline
    def limit(self, max_magnitude: NumberOf[Self.dtype]) -> Self:
        """This vector, shortened to `max_magnitude` if its magnitude is more:
        a speed cap. Smaller vectors, the zero vector among them, are
        unchanged. A `max_magnitude` below 0 stops the program."""
        var cap = max_magnitude._value
        if cap < 0:
            _stop(
                "Vector.limit",
                String("max_magnitude must be 0 or more, got ", cap),
                call_location(),
            )
        return self._limit(cap)

    def _limit(self, cap: Scalar[Self.dtype]) -> Self:
        """`limit`, to a `cap` already checked."""
        var magnitude_squared = self.magnitude_squared()
        if magnitude_squared <= cap * cap:
            return self
        return self * (cap / sqrt(magnitude_squared))

    def xy(self) -> Tuple[Scalar[Self.dtype], Scalar[Self.dtype]]:
        """Its two numbers as a pair, to unpack: `var (x, y) = v.xy()`."""
        return (self.x, self.y)

    comptime ZERO = Self(0.0, 0.0)
    comptime ONE = Self(1.0, 1.0)

    comptime UP = Self(0.0, 1.0)
    comptime DOWN = Self(0.0, -1.0)
    comptime LEFT = Self(-1.0, 0.0)
    comptime RIGHT = Self(1.0, 0.0)
