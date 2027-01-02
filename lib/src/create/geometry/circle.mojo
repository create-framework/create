from std.math import sqrt
from create.math import PI, Number, OptionalNumber, Point, Vector
from .bezier import _curve_segments
from .curve import Curve
from .geometry import Geometry
from .region import Region
from ._collider import _Collider, _Core, _contains
from ._shared import _RADIUS_EPSILON, _clamped
from .capsule import Capsule
from .ellipse import Ellipse
from .line import Line
from .polygon import Polygon
from .shape import Shape
from .rectangle import Rectangle
from .sector import Sector
from .triangle import Triangle


struct Circle(
    Copyable,
    Equatable,
    ImplicitlyCopyable,
    Movable,
    Region,
    Writable,
    _Collider,
):
    """A circle: `center`, `area`, `diameter`, `closest_point`, `contains`,
    `move_to`, `move_by`, `rotate`, `scale`, `with`.

    `position` is the centre: there is no orientation, so unlike
    `Rectangle`/`Triangle` there is nothing y-up affects beyond the centre's
    own coordinates.

    `contains` treats the boundary as inside (`distance <= r`), and
    `closest_point` returns the query point itself when it is already
    inside or exactly at the centre, rather than an arbitrary point on the
    circumference. A zero `radius` collapses the circle to a point; `contains`
    then holds only for that exact point, and `intersects` remains exact
    rather than always-false. A `radius` below 0 counts as 0, as it draws.
    """

    var position: Point
    var radius: Float64

    def __init__(out self, position: Point, radius: Number):
        self.position = position
        self.radius = Float64(radius)

    def __eq__(self, other: Circle) -> Bool:
        return self.position == other.position and self.radius == other.radius

    def __ne__(self, other: Circle) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Circle(position=", self.position, ", radius=", self.radius, ")"
        )

    def center(self) -> Point:
        """Its centre: `position`."""
        return self.position

    def area(self) -> Float64:
        """How much room it covers: π times its radius squared."""
        return PI * self._radius() * self._radius()

    def diameter(self) -> Float64:
        """How wide it is across: twice its radius."""
        return self._radius() * 2.0

    def bounds(self) -> Rectangle:
        """The tightest axis-aligned rectangle around the circle."""
        return Rectangle(self.position, self.diameter(), self.diameter())

    def closest_point(self, p: Point) -> Point:
        """Its point nearest `p`: `p` itself when inside, otherwise the
        nearest point on its edge."""
        var d = p - self.position
        var distance_squared = d.magnitude_squared()
        if (
            distance_squared == 0.0
            or distance_squared <= self._radius() * self._radius()
        ):
            return p
        return self.position + d * (self._radius() / sqrt(distance_squared))

    def contains(self, p: Point) -> Bool:
        """Whether `p` is inside, its boundary included."""
        return (
            p.distance_squared(self.position) <= self._radius() * self._radius()
        )

    # A `Circle`, `Capsule`, `Rectangle`, or `Triangle`, rounded or not, or
    # a `Line`, is a convex core grown by a radius, and is held exactly when
    # a disc of its radius round every corner of its core is (`_contains`).
    def contains[G: Geometry](self, other: G) -> Bool:
        """Whether the whole of `other`, any shape or curve, lies inside, its
        boundary included. Rounded corners count, on both. A curve (an `Arc`,
        `Bezier`, or `Spline`) is followed as `intersects` follows it, every
        segment of it flattened to within 1e-4 of its size, so a curve
        grazing the edge from inside is decided only that closely."""
        comptime if conforms_to(G, _Collider):
            return _contains(self, other)
        elif conforms_to(G, Curve):
            for segment in _curve_segments(other):
                if not self.contains(segment):
                    return False
            return True
        elif G == Sector:
            return self.contains(rebind[Sector](other))
        elif G == Polygon:
            return self.contains(rebind[Polygon](other))
        elif G == Shape:
            return self.contains(rebind[Shape](other))
        else:
            return self.contains(rebind[Ellipse](other))

    def contains(self, s: Sector) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        # A sector is its tip fanned out to its arc, and a disc is convex,
        # so it holds the sector when it holds the tip and the arc's point
        # furthest from its centre. That point comes through `cos` and
        # `sin`, so it gets an arc's slack, as in `Sector.contains`.
        if s._is_rounded():
            return self.contains(s._outline())
        if not self.contains(s.position):
            return False
        var far = s.arc()._furthest_along(s.position - self.position)
        var reach = self._radius() * (1.0 + _RADIUS_EPSILON)
        return far.distance_squared(self.position) <= reach * reach

    def contains(self, p: Polygon) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if p._is_rounded():
            return self.contains(p._outline())
        for v in p.vertices:
            if not self.contains(v):
                return False
        return True

    def contains(self, p: Shape) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both. A `Shape` is decided
        within the flattening of its curves."""
        # It is convex, so it holds the shape when it holds every point of
        # the shape's outlines, flattened.
        for v in p._flat.points:
            if not self.contains(v):
                return False
        return True

    def contains(self, e: Ellipse) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        # A circle is the ellipse of its diameter, which takes it exactly.
        return Ellipse(
            self.position, self.diameter(), self.diameter()
        ).contains(e)

    def `with`(
        self,
        *,
        position: Optional[Point] = None,
        radius: OptionalNumber = None,
    ) -> Self:
        """A copy with its `position` or `radius` changed. A part left out keeps
        its value: `circle.with(radius=20)`."""
        var changed = self
        changed.position = position.or_else(self.position)
        changed.radius = radius.or_else(self.radius)
        return changed

    def move_to(self, position: Point) -> Self:
        """It moved so its `position` is at `position`; this one is
        unchanged."""
        var moved = self.copy()
        moved.position = position
        return moved^

    def move_by(self, delta: Vector) -> Self:
        """It moved by `delta`; this one is unchanged."""
        var moved = self.copy()
        moved.position = moved.position + delta
        return moved^

    def rotate(self, angle: Number, *, about: Point) -> Self:
        """It turned by `angle` radians, counter-clockwise, about `about`; this
        one is unchanged. Turned about its centre, a circle stays as it is."""
        var moved = self.copy()
        moved.position = about + (self.position - about).rotate(angle)
        return moved^

    def scale(self, factor: Number, *, about: Point) -> Self:
        """It scaled evenly by `factor` about `about`: its radius, and its
        distance from `about`. A factor below 0 scales as 0, collapsing it onto
        `about`; this one is unchanged."""
        var f = max(Float64(factor), 0.0)
        var moved = self.copy()
        moved.position = about + (self.position - about) * f
        moved.radius = self.radius * f
        return moved^

    def _radius(self) -> Float64:
        """The radius as drawn: below 0, it is 0."""
        return _clamped(self.radius)

    comptime _corner_count = 1

    def _core(self) -> _Core[Self._corner_count]:
        """The centre, grown by the radius."""
        return _Core[1]([self.position], self._radius())
