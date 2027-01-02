from std.math import cos, min, max, sin
from create.math import PI, Number, Point, Vector
from create.math import OptionalNumber
from ._fillet import _Turn, convex_rounded_corners, rect_corner_radius
from .bezier import _curve_segments
from .curve import Curve
from .align import Align
from .geometry import Geometry
from .region import Region
from ._collider import _Collider, _Core, _contains
from ._shared import (
    _clamped,
    _rounded_closest,
    _rounded_outline,
)
from .capsule import Capsule
from .circle import Circle
from .ellipse import Ellipse
from .line import Line
from .polygon import Polygon
from .shape import Shape
from .sector import Sector
from .triangle import Triangle


struct Rectangle(
    Copyable,
    Equatable,
    ImplicitlyCopyable,
    Movable,
    Region,
    Writable,
    _Collider,
):
    """A rectangle, upright unless turned by `rotation`: `center`, `area`,
    `bounds`, `left`/`right`/`bottom`/`top`, `closest_point`, `contains`,
    `move_to`, `move_by`, `rotate`, `scale`, `with`.

    Locations are `Point` and displacements `Vector`, throughout this
    module; extents are plain scalars, like `Circle`'s radius. Width and
    height are two independent lengths rather than a coordinate pair, so
    they are not grouped: read them as `width`/`height` and pair them however
    the caller needs.

    `position` is the centre, not a corner: consistent with every shape in
    this module and with `canvas.rectangle`. Give `anchor=` to place it by
    another point, such as a corner or an edge's midpoint. `width`/`height`
    are the full width and height, so `left()`/`right()`/`bottom()`/`top()` are
    `+-width/2`/`+-height/2` from the centre. Coordinates follow world space: y
    grows upward, so `top()` is `position.y + height/2` and `bottom()` is
    `position.y - height/2`.

    `contains` and `closest_point` treat the boundary as inside: a point
    exactly on an edge is contained, and `closest_point` returns it
    unchanged. A zero `width`/`height` collapses the rectangle to a segment or a
    point; `contains`/`intersects` remain exact for it rather than reporting
    a false containment or overlap. A `width` or `height` below 0
    counts as 0.

    `corner_radius` rounds all four corners, as `canvas.rectangle` draws
    them, and every test here sees the rounded shape: a point in a sharp
    corner's cut-away is outside. It is clamped to half the shorter side.
    `left()`/`right()`/`bottom()`/`top()` stay the bounding box's.

    `rotation` turns the rectangle about `position`, in radians
    counter-clockwise (y is up), as `canvas.rotate(...)` turns
    what it draws; `width` and `height` stay its own width and height. Every
    test sees the turned shape, exactly, and `left()`/`right()`/`bottom()`/
    `top()` and `bounds()` are its upright bounding box's. Drawn, it is the
    upright rectangle turned, so a gradient fill, the rounding, and the
    stroke turn with it, while a shadow's offset stays screen-fixed unless
    `shadow_follows_transform` is set, as for any turned shape.
    """

    var position: Point
    var width: Float64
    var height: Float64
    var corner_radius: Float64
    """How far each corner is rounded, in the units of `width`/`height`; 0 is
    sharp."""
    var rotation: Float64
    """How far the rectangle is turned about `position`, in radians
    counter-clockwise; 0 is upright."""

    def __init__(
        out self,
        position: Point,
        width: Number,
        height: Number,
        *,
        anchor: Align = Align.CENTER,
        corner_radius: OptionalNumber = 0.0,
        rotation: OptionalNumber = 0.0,
    ):
        """The `width` by `height` rectangle with its `anchor` point at
        `position`: its centre by default, so `Rectangle((0, 0), 80, 20,
        anchor=Align.LEFT)` has its left edge's midpoint at the origin and
        reaches to x = 80. A turned rectangle turns about that point, which
        stays at `position`. The rectangle keeps its centre as `position`,
        whichever point placed it."""
        self.width = Float64(width)
        self.height = Float64(height)
        self.corner_radius = corner_radius.or_else(0.0)
        self.rotation = rotation.or_else(0.0)
        self.position = position
        if anchor != Align.CENTER:
            var to_center = anchor._to_center(self._width(), self._height())
            if self.rotation != 0.0:
                to_center = to_center.rotate(self.rotation)
            self.position = position + to_center

    @staticmethod
    def from_corners(a: Point, b: Point) -> Self:
        """The upright rectangle with `a` and `b` at opposite corners, in
        either order: `Rectangle.from_corners((0, 0), (80, 20))` spans x from
        0 to 80 and y from 0 to 20, as `from_corners((80, 20), (0, 0))`
        does."""
        return Rectangle(
            Point((a.x + b.x) / 2.0, (a.y + b.y) / 2.0),
            abs(b.x - a.x),
            abs(b.y - a.y),
        )

    def __eq__(self, other: Rectangle) -> Bool:
        return (
            self.position == other.position
            and self.width == other.width
            and self.height == other.height
            and self.corner_radius == other.corner_radius
            and self.rotation == other.rotation
        )

    def __ne__(self, other: Rectangle) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Rectangle(position=",
            self.position,
            ", width=",
            self.width,
            ", height=",
            self.height,
        )
        if self.corner_radius != 0.0:
            writer.write(", corner_radius=", self.corner_radius)
        if self.rotation != 0.0:
            writer.write(", rotation=", self.rotation)
        writer.write(")")

    def center(self) -> Point:
        """Its centre: `position`."""
        return self.position

    def area(self) -> Float64:
        """How much room it covers: its width times its height, less what
        its rounded corners cut off."""
        var r = self._radius()
        return self._width() * self._height() - (4.0 - PI) * r * r

    def bounds(self) -> Rectangle:
        """The tightest axis-aligned rectangle around this one: upright,
        itself, sharp, since rounding never pulls in an edge's middle;
        turned, as far as its rounded corners reach along each axis."""
        var half = self._half_extents()
        return Rectangle(self.position, 2.0 * half[0], 2.0 * half[1])

    def closest_point(self, p: Point) -> Point:
        """Its point nearest `p`: `p` itself when inside, otherwise the
        nearest point on its edge."""
        var r = self._radius()
        if r > 0.0:
            return _rounded_closest(self._inner().closest_point(p), p, r)
        if self.rotation != 0.0:
            var q = self._to_local(p)
            var half_w = self._width() / 2.0
            var half_h = self._height() / 2.0
            if abs(q.x) <= half_w and abs(q.y) <= half_h:
                return p
            return self._from_local(
                Vector(
                    max(-half_w, min(q.x, half_w)),
                    max(-half_h, min(q.y, half_h)),
                )
            )
        return Point(
            max(self.left(), min(p.x, self.right())),
            max(self.bottom(), min(p.y, self.top())),
        )

    def left(self) -> Float64:
        """The x of its left edge; for a rotated rectangle, of `bounds()`,
        the upright rectangle round it."""
        return self.position.x - self._half_extents()[0]

    def right(self) -> Float64:
        """The x of its right edge; for a rotated rectangle, of `bounds()`,
        the upright rectangle round it."""
        return self.position.x + self._half_extents()[0]

    def bottom(self) -> Float64:
        """The y of its bottom edge; for a rotated rectangle, of `bounds()`,
        the upright rectangle round it."""
        return self.position.y - self._half_extents()[1]

    def top(self) -> Float64:
        """The y of its top edge; for a rotated rectangle, of `bounds()`,
        the upright rectangle round it."""
        return self.position.y + self._half_extents()[1]

    def anchor(self, align: Align) -> Point:
        """One of its nine points, by the name `anchor=` takes when building
        it: a corner, the midpoint of an edge, or the centre. A turned
        rectangle's points turn with it, so `TOP_LEFT` is the corner that was
        top left before it turned. A rounded corner's is where the sharp corner
        would be.

        ```mojo
        # In `update`, with a `card: Rectangle` field: a badge on its corner.
        canvas.circle(self.card.anchor(Align.TOP_RIGHT), 8)
        ```
        """
        return self._from_local(
            -align._to_center(self._width(), self._height())
        )

    def corners(self) -> List[Point]:
        """Its four corners, counter-clockwise from the bottom left one, as it
        was before it turned: `Polygon(rect.corners())` is the same sharp
        rectangle. A rounded corner's is where the sharp corner would be."""
        return [p for p in self._points()]

    def contains(self, p: Point) -> Bool:
        """Whether `p` is inside, its boundary included."""
        var r = self._radius()
        if r > 0.0:
            return self._inner().closest_point(p).distance_squared(p) <= r * r
        if self.rotation != 0.0:
            var q = self._to_local(p)
            return (
                abs(q.x) <= self._width() / 2.0
                and abs(q.y) <= self._height() / 2.0
            )
        return (
            self.left() <= p.x <= self.right()
            and self.bottom() <= p.y <= self.top()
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
        if not self._is_plain():
            return self._outline().contains(s)
        return self.contains(s.bounds())

    def contains(self, p: Polygon) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._radius() > 0.0:
            return self._outline().contains(p)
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
        if self._radius() > 0.0:
            return self._outline().contains(p)
        # It is convex, so it holds the shape when it holds every point of
        # the shape's outlines, flattened.
        for v in p._flat.points:
            if not self.contains(v):
                return False
        return True

    def contains(self, e: Ellipse) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if not self._is_plain():
            return self._outline().contains(e)
        return self.contains(e.bounds())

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
        one is unchanged. It keeps its kind, adding `angle` to its
        `rotation`."""
        var moved = self.copy()
        moved.position = about + (self.position - about).rotate(angle)
        moved.rotation = self.rotation + Float64(angle)
        return moved^

    def scale(self, factor: Number, *, about: Point) -> Self:
        """It scaled evenly by `factor` about `about`: its width, height, and
        corner radius, and its distance from `about`. A factor below 0 scales as
        0, collapsing it onto `about`; this one is unchanged."""
        var f = max(Float64(factor), 0.0)
        var moved = self.copy()
        moved.position = about + (self.position - about) * f
        moved.width = self.width * f
        moved.height = self.height * f
        moved.corner_radius = self.corner_radius * f
        return moved^

    def `with`(
        self,
        *,
        position: Optional[Point] = None,
        width: OptionalNumber = None,
        height: OptionalNumber = None,
        anchor: Align = Align.CENTER,
        corner_radius: OptionalNumber = None,
        rotation: OptionalNumber = None,
    ) -> Self:
        """A copy with the parts named changed. A part left out keeps its
        value.

        `anchor` says which of its points stays in place as it changes size or
        turns, its centre by default, and which one goes to `position` when
        that is given, as in building a rectangle.

        ```mojo
        # In `update`, with a `bar: Rectangle` and a `health` field, from 0 to 1:
        # a health bar that shrinks towards its left end.
        canvas.draw(
            self.bar.with(
                width=self.bar.width * self.health, anchor=Align.LEFT
            )
        )
        ```
        """
        return Rectangle(
            position.or_else(self.anchor(anchor)),
            width.or_else(self.width),
            height.or_else(self.height),
            anchor=anchor,
            corner_radius=corner_radius.or_else(self.corner_radius),
            rotation=rotation.or_else(self.rotation),
        )

    def inset(self, amount: Number) -> Rectangle:
        """The rectangle with each side moved in by `amount`, about the same
        centre: 10 narrower and 10 lower for an `amount` of 5. A negative
        `amount` moves the sides out instead. The width and height stop at 0,
        and the corner radius and rotation are kept.

        ```mojo
        # In `update`: a frame drawn 8 units inside the screen's edges.
        canvas.draw(canvas.bounds().inset(8))
        ```
        """
        var inset = self.copy()
        inset.width = max(self._width() - 2.0 * Float64(amount), 0.0)
        inset.height = max(self._height() - 2.0 * Float64(amount), 0.0)
        return inset^

    def rows(self, count: Int, *, gap: Number = 0.0) -> List[Rectangle]:
        """The rectangle cut into `count` rows of equal height, the top one
        first, with `gap` between each row and the next.

        ```mojo
        # In `update`: three bars stacked down the middle of the screen.
        for bar in Rectangle((0, 0), 300, 200).rows(3, gap=10):
            canvas.draw(bar)
        ```
        """
        return self.rows(weights=_equal_weights(count), gap=gap)

    def rows(
        self, *, weights: List[Float64], gap: Number = 0.0
    ) -> List[Rectangle]:
        """The rectangle cut into one row for each weight, the top one first,
        with `gap` between each row and the next. The rows share the height
        left after the gaps in proportion to their weights, so `weights=[1, 3]`
        gives the top row a quarter of it and the bottom one three quarters.
        """
        var heights = _shares(self._height(), weights, Float64(gap))
        var pieces = List[Rectangle](capacity=len(heights))
        var top = self._height() / 2.0
        for height in heights:
            var centre = Vector(0.0, top - height / 2.0)
            pieces.append(self._piece(centre, self._width(), height))
            top -= height + Float64(gap)
        return pieces^

    def columns(self, count: Int, *, gap: Number = 0.0) -> List[Rectangle]:
        """The rectangle cut into `count` columns of equal width, the left
        one first, with `gap` between each column and the next.

        ```mojo
        # In `update`: four boxes side by side, 8 units apart.
        for cell in Rectangle((0, 0), 400, 60).columns(4, gap=8):
            canvas.draw(cell)
        ```
        """
        return self.columns(weights=_equal_weights(count), gap=gap)

    def columns(
        self, *, weights: List[Float64], gap: Number = 0.0
    ) -> List[Rectangle]:
        """The rectangle cut into one column for each weight, the left one
        first, with `gap` between each column and the next. The columns share
        the width left after the gaps in proportion to their weights, so
        `weights=[1, 3]` gives the left column a quarter of it and the right one
        three quarters.
        """
        var widths = _shares(self._width(), weights, Float64(gap))
        var pieces = List[Rectangle](capacity=len(widths))
        var left = -self._width() / 2.0
        for width in widths:
            var centre = Vector(left + width / 2.0, 0.0)
            pieces.append(self._piece(centre, width, self._height()))
            left += width + Float64(gap)
        return pieces^

    def _piece(
        self, centre: Vector, width: Float64, height: Float64
    ) -> Rectangle:
        """A piece of the rectangle, `centre` from its centre in its own
        upright frame: turned with it, and sharp."""
        return Rectangle(
            self._from_local(centre),
            width,
            height,
            rotation=self.rotation,
        )

    def _width(self) -> Float64:
        """The width as drawn: below 0, it is 0."""
        return _clamped(self.width)

    def _height(self) -> Float64:
        """The height as drawn: below 0, it is 0."""
        return _clamped(self.height)

    comptime _corner_count = 4

    def _core(self) -> _Core[Self._corner_count]:
        """The inner rectangle, grown by the corner radius."""
        var r = self._radius()
        if r > 0.0:
            return _Core[Self._corner_count](self._inner()._points(), r)
        return _Core[Self._corner_count](self._points(), 0.0)

    def _radius(self) -> Float64:
        """The corner radius as drawn: clamped to half the shorter side."""
        return rect_corner_radius(
            self.corner_radius, self._width(), self._height()
        )

    def _is_plain(self) -> Bool:
        """Whether the rectangle is sharp and upright: its own bounds."""
        return self._radius() <= 0.0 and self.rotation == 0.0

    def _inner(self) -> Rectangle:
        """The sharp rectangle every edge moves in to by the radius: the
        rounded one is the points within the radius of it."""
        var r = self._radius()
        return Rectangle(
            self.position,
            self._width() - 2.0 * r,
            self._height() - 2.0 * r,
            rotation=self.rotation,
        )

    def _turns(self) -> List[_Turn]:
        """Its outline as turns: its corners, sharp or rounded."""
        var r = self._radius()
        if r > 0.0:
            return convex_rounded_corners(
                self._inner()._points(), self._points(), r
            )
        return [_Turn.sharp(p) for p in self._points()]

    def _outline(self) -> Polygon:
        """The rectangle as a polygon: its corners, or rounded, each fillet
        flattened."""
        var r = self._radius()
        if r <= 0.0:
            var corners = List[Point](capacity=4)
            for p in self._points():
                corners.append(p)
            return Polygon(corners^)
        return _rounded_outline(self._inner()._points(), self._points(), r)

    def _half_extents(self) -> Tuple[Float64, Float64]:
        """Half the width and height of the bounding box: the inner
        rectangle's, turned, grown by the corner radius."""
        if self.rotation == 0.0:
            return (self._width() / 2.0, self._height() / 2.0)
        var r = self._radius()
        var c = abs(cos(self.rotation))
        var s = abs(sin(self.rotation))
        var half_w = self._width() / 2.0 - r
        var half_h = self._height() / 2.0 - r
        return (half_w * c + half_h * s + r, half_w * s + half_h * c + r)

    def _to_local(self, p: Point) -> Vector:
        """`p` from the centre, in the rectangle's own upright frame."""
        return (p - self.position).rotate(-self.rotation)

    def _from_local(self, v: Vector) -> Point:
        """Back from the rectangle's own frame: `_to_local` undone."""
        return self.position + v.rotate(self.rotation)

    def _points(self) -> Array[Point, 4]:
        """The corners, counter-clockwise from the upright rectangle's
        bottom left."""
        if self.rotation != 0.0:
            var u = Vector.from_angle(self.rotation, self._width() / 2.0)
            var v = Vector.from_angle(
                self.rotation + PI / 2.0, self._height() / 2.0
            )
            return [
                self.position - u - v,
                self.position + u - v,
                self.position + u + v,
                self.position - u + v,
            ]
        return [
            Point(self.left(), self.bottom()),
            Point(self.right(), self.bottom()),
            Point(self.right(), self.top()),
            Point(self.left(), self.top()),
        ]

    def _holds_strictly(self, p: Point) -> Bool:
        """Whether everything close round `p` is inside: inside, and off the
        boundary."""
        if self.rotation != 0.0:
            var q = self._to_local(p)
            return (
                abs(q.x) < self._width() / 2.0
                and abs(q.y) < self._height() / 2.0
            )
        return (
            self.left() < p.x < self.right()
            and self.bottom() < p.y < self.top()
        )


def _equal_weights(count: Int) -> List[Float64]:
    """`count` weights of 1, for cutting into equal pieces; none for a
    `count` below 1."""
    var weights = List[Float64](capacity=max(count, 0))
    for _ in range(count):
        weights.append(1.0)
    return weights^


def _shares(
    length: Float64, weights: List[Float64], gap: Float64
) -> List[Float64]:
    """`length` shared out by `weights`, after a `gap` between each piece
    and the next: the pieces' lengths, never below 0."""
    var shares = List[Float64](capacity=len(weights))
    if len(weights) == 0:
        return shares^
    var total = 0.0
    for weight in weights:
        total += max(weight, 0.0)
    var free = max(length - gap * Float64(len(weights) - 1), 0.0)
    for weight in weights:
        shares.append(free * max(weight, 0.0) / total if total > 0.0 else 0.0)
    return shares^
