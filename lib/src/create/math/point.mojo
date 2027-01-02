from ._not_on_gpu import refuse_on_gpu
from .number import NumberOf, _name
from .vector import VectorOf
from create._stop import _stop
from std.reflection import call_location


comptime Point = PointOf[.float64]
comptime Point32 = PointOf[.float32]
"""A `Point` held in `Float32`, the precision graphics cards calculate in. It
does everything a `Point` does, with `Vector32` in the place of `Vector`.
`Point32(p)` makes one from a `Point`, and `Point(p)` turns it back."""


struct PointOf[dtype: DType](
    Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """A location in world space: `distance`, `lerp`, `move_towards`, `rotate`
    about another point, the affine operators, and an explicit constructor from a `Vector` for crossing between the two.

    Every position in the library is one of these
    (`canvas.circle(position, r)`, `Rectangle.center()`, `app.input.mouse_position`), and no
    signature takes a location as a loose x/y pair instead. The tuple constructors are `@implicit`, so
    `canvas.circle((0, 0), 20)` works without naming the type and a program
    only spells `Point` when it is storing one. It is the only type here
    that converts from a bare tuple, which is what keeps that unambiguous.

    The surface is strictly affine, which is the whole point of the type
    existing beside `Vector`: subtracting two positions gives the
    displacement between them (`Vector`), and adding a displacement to a
    position gives another position. `magnitude`, `normalize`, `dot`, scalar `*`,
    unary `-`, and `Point + Point` are absent on purpose: none of them
    means anything for a location, and `position.normalize()` compiling was the
    mistake this split exists to catch. A program that genuinely wants a
    position's components as a direction says so: `Vector(p)`.

    A displacement is always named: `p + Vector(1, 2)` moves a position.
    Mind `p - (1, 2)`: the tuple can only become a `Point`, so it is the
    displacement from `(1, 2)` to `p`, a `Vector`, not a moved position.
    Moving backwards is `p - Vector(1, 2)`.

    There are no `zero()`/`one()` factories either. `(0, 0)` through the
    implicit constructor is shorter than any name for the origin, and `one()`
    has no meaning for a position at all.

    Crossing to another type is an explicit constructor, never an implicit
    one: `Vector(p)` is the displacement from the origin to `p`,
    and `Point(v)` the origin moved by `v`. Naming
    the target type is what keeps the conversion visible; an `@implicit` one
    would undo the split. `xy` returns the components as a plain tuple, to
    destructure: `var (x, y) = p.xy()`.
    """

    var x: Scalar[Self.dtype]
    var y: Scalar[Self.dtype]

    def __init__(out self, x: NumberOf[Self.dtype], y: NumberOf[Self.dtype]):
        # Every other constructor calls this one.
        comptime if Self.dtype == .float64:
            refuse_on_gpu["Point", "use a Point32"]()
        self.x = x._value
        self.y = y._value

    @implicit
    def __init__(out self, t: Tuple[Float64, Float64]):
        self = Self(t[0].cast[Self.dtype](), t[1].cast[Self.dtype]())

    @implicit
    def __init__(out self, t: Tuple[Int, Int]):
        self = Self(t[0], t[1])

    @implicit
    def __init__(out self, t: Tuple[Int, Float64]):
        self = Self(t[0], t[1].cast[Self.dtype]())

    @implicit
    def __init__(out self, t: Tuple[Float64, Int]):
        self = Self(t[0].cast[Self.dtype](), t[1])

    # A `Float32` in a pair, for a `Point32`. A number written out, such as
    # `0.5`, is a `Float64` once it is in a tuple.
    @implicit
    def __init__(
        out self, t: Tuple[Scalar[Self.dtype], Scalar[Self.dtype]]
    ) where Self.dtype == DType.float32:
        self = Self(t[0], t[1])

    @implicit
    def __init__(
        out self, t: Tuple[Int, Scalar[Self.dtype]]
    ) where Self.dtype == DType.float32:
        self = Self(t[0], t[1])

    @implicit
    def __init__(
        out self, t: Tuple[Scalar[Self.dtype], Int]
    ) where Self.dtype == DType.float32:
        self = Self(t[0], t[1])

    @implicit
    def __init__(
        out self, t: Tuple[Float64, Scalar[Self.dtype]]
    ) where Self.dtype == DType.float32:
        self = Self(t[0].cast[Self.dtype](), t[1])

    @implicit
    def __init__(
        out self, t: Tuple[Scalar[Self.dtype], Float64]
    ) where Self.dtype == DType.float32:
        self = Self(t[0], t[1].cast[Self.dtype]())

    def __init__(out self, v: VectorOf[Self.dtype]):
        """The origin moved by `v`: the position `v` points to."""
        self = Self(v.x, v.y)

    def __init__[other: DType, //](out self, p: PointOf[other]):
        """The same position in this type's precision: `Point32(p)` rounds a
        `Point` to `Float32`, and `Point(p)` turns a `Point32` back."""
        self = Self(p.x.cast[Self.dtype](), p.y.cast[Self.dtype]())

    def __sub__(self, other: Self) -> VectorOf[Self.dtype]:
        """The displacement from `other` to `self`."""
        return VectorOf[Self.dtype](self.x - other.x, self.y - other.y)

    def __add__(self, v: VectorOf[Self.dtype]) -> Self:
        return Self(self.x + v.x, self.y + v.y)

    def __sub__(self, v: VectorOf[Self.dtype]) -> Self:
        return Self(self.x - v.x, self.y - v.y)

    def __iadd__(mut self, v: VectorOf[Self.dtype]):
        self.x += v.x
        self.y += v.y

    def __isub__(mut self, v: VectorOf[Self.dtype]):
        self.x -= v.x
        self.y -= v.y

    def __eq__(self, other: Self) -> Bool:
        return self.x == other.x and self.y == other.y

    def __ne__(self, other: Self) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        writer.write(_name[Self.dtype]("Point"), "(", self.x, ", ", self.y, ")")

    def distance(self, other: Self) -> Scalar[Self.dtype]:
        """How far apart this point and `other` are: the length of the
        vector between them."""
        return (self - other).magnitude()

    def angle_to(self, other: Self) -> Scalar[Self.dtype]:
        """The angle, in radians, of the direction from this point to
        `other`, from `-PI` to `PI`, counter-clockwise from +x: what to turn
        something at this point by to face `other`. `0` when the two points
        are the same."""
        return (other - self).angle()

    def distance_squared(self, other: Self) -> Scalar[Self.dtype]:
        """The square of `distance`, without its square root: a little
        faster, and enough to compare distances, since one distance is
        smaller than another exactly when its square is."""
        return (self - other).magnitude_squared()

    def lerp(self, other: Self, t: NumberOf[Self.dtype]) -> Self:
        """A new point `t` of the way from this one to `other`; this one is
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
        """A new point up to `distance` closer to `target`, and `target` itself
        once that reaches it, so it never goes past:
        `position.move_towards(goal, speed * app.time.delta)` moves at a steady
        speed and stops there. A `distance` below 0 stops the program."""
        var step = distance._value
        if step < 0:
            _stop(
                "Point.move_towards",
                String("distance must be 0 or more, got ", step),
                call_location(),
            )
        return Self(
            VectorOf[Self.dtype](self)._move_towards(
                VectorOf[Self.dtype](target), step
            )
        )

    def rotate(self, angle: NumberOf[Self.dtype], *, about: Self) -> Self:
        """This point turned by `angle` radians, counter-clockwise, about
        `about`; its distance from `about` is unchanged."""
        return about + (self - about).rotate(angle)

    def xy(self) -> Tuple[Scalar[Self.dtype], Scalar[Self.dtype]]:
        """Its two numbers as a pair, to unpack: `var (x, y) = p.xy()`."""
        return (self.x, self.y)
