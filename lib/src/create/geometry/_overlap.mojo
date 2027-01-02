from create.math import Point
from ._collider import _Collider, _overlaps
from .region import Region
from .capsule import Capsule, _spine_distance
from .circle import Circle
from .ellipse import Ellipse, _UNIT_CIRCLE
from .line import Line
from .shape import Shape
from ._rings import _regions_meet
from .polygon import Polygon
from .rectangle import Rectangle
from .sector import Sector
from .triangle import Triangle


comptime _BOUNDS_SLACK = 1e-9
"""How far apart, as a fraction of their coordinates and sizes, two shapes'
bounds may be and still count as meeting: far more than they round by, and
at least the slack a sector's own test allows."""


# The tests between two shapes, behind `Region.intersects`, which calls
# `_shapes_overlap`. A `Circle`, `Capsule`, `Rectangle`, or `Triangle`,
# rounded or not, is a convex core grown by a radius, so any two of them
# overlap exactly when their cores come within the two radii: those sixteen
# pairs call `_overlaps` from `_collider.mojo` and need nothing here. Every
# other pair has one `_regions_overlap` overload, taking the pair in one
# order, the shape that ranks higher first (`_overlap_rank`); the other
# order swaps its arguments, so `a.intersects(b)` and `b.intersects(a)` always
# agree. A shape against a curve is the curve's own test, described above
# `Line.intersects`, and needs nothing here.
#
# A `Sector` is curved, and past a half turn not even convex, so against a
# polygon or another sector it takes the test any two regions share: one
# holds a point of the other (the tip, a vertex), or their boundaries cross
# (`_polygon_overlaps_sector`). The arc's boundary is found through `cos`
# and `sin`, so a sector touches within the slack `Arc.intersects` allows
# rather than exactly. A `Polygon` may be concave or cross itself, so it
# takes the same shared test, save that one vertex stands for a whole
# polygon: while no edges cross, the other shape's inside/outside cannot
# change along the polygon's boundary. Against these, a rounded rectangle
# or triangle stands in as its outline polygon; against a circle,
# `closest_point` sees its rounding already.
#
# Every test is boundary-inclusive: shapes that only touch (shared edge,
# shared corner, tangent circles) count as overlapping. Degenerate inputs
# (a zero-size rectangle, a zero-radius circle, a collinear or fully
# degenerate triangle) remain exact rather than reporting a false
# overlap.
def _polygon_overlaps_sector[N: Int](pts: Array[Point, N], s: Sector) -> Bool:
    """Whether the sector holds a vertex of the polygon, or an edge of the
    polygon crosses the sector's boundary. With the polygon holding the
    sector's tip, which the caller tests, that is every way to overlap."""
    for p in pts:
        if s.contains(p):
            return True
    for i in range(N):
        if s._boundary_meets(Line(pts[i], pts[(i + 1) % N])):
            return True
    return False


def _regions_overlap(a: Sector, b: Circle) -> Bool:
    # `closest_point` already sees a rounded sector's rounding.
    return b.contains(a.closest_point(b.position))


def _regions_overlap(a: Sector, b: Rectangle) -> Bool:
    if a._is_rounded():
        return a._outline().intersects(b)
    if b._radius() > 0.0:
        return a.intersects(b._outline())
    return b.contains(a.position) or _polygon_overlaps_sector(b._points(), a)


def _regions_overlap(a: Sector, b: Triangle) -> Bool:
    if a._is_rounded():
        return a._outline().intersects(b)
    if b._radius() > 0.0:
        return a.intersects(b._outline())
    return b.contains(a.position) or _polygon_overlaps_sector(b._points(), a)


def _regions_overlap(a: Sector, b: Sector) -> Bool:
    if a._is_rounded():
        return a._outline().intersects(b)
    if b._is_rounded():
        return a.intersects(b._outline())
    if a.contains(b.position) or b.contains(a.position):
        return True
    for radius in a._radii():
        if b._boundary_meets(radius):
            return True
    return b._boundary_meets(a.arc())


def _edges_meet_polygon[N: Int](pts: Array[Point, N], p: Polygon) -> Bool:
    """Whether an edge of the straight-edged region with corners `pts`
    meets `p`: reaches into it, or crosses one of its edges."""
    for i in range(N):
        if Line(pts[i], pts[(i + 1) % N]).intersects(p):
            return True
    return False


def _regions_overlap(a: Polygon, b: Circle) -> Bool:
    # `closest_point` already sees a rounded polygon's rounding.
    return b.contains(a.closest_point(b.position))


def _regions_overlap(a: Polygon, b: Rectangle) -> Bool:
    if a._is_rounded():
        return a._outline().intersects(b)
    if b._radius() > 0.0:
        return a.intersects(b._outline())
    if _edges_meet_polygon(b._points(), a):
        return True
    return len(a.vertices) > 0 and b.contains(a.vertices[0])


def _regions_overlap(a: Polygon, b: Triangle) -> Bool:
    if a._is_rounded():
        return a._outline().intersects(b)
    if b._radius() > 0.0:
        return a.intersects(b._outline())
    if _edges_meet_polygon(b._points(), a):
        return True
    return len(a.vertices) > 0 and b.contains(a.vertices[0])


def _regions_overlap(a: Polygon, b: Sector) -> Bool:
    if a._is_rounded():
        return a._outline().intersects(b)
    if b._is_rounded():
        return a.intersects(b._outline())
    if a.contains(b.position):
        return True
    for v in a.vertices:
        if b.contains(v):
            return True
    for i in range(len(a.vertices)):
        if b._boundary_meets(a._edge(i)):
            return True
    return False


def _regions_overlap(a: Polygon, b: Polygon) -> Bool:
    if a._is_rounded():
        return a._outline().intersects(b)
    if b._is_rounded():
        return a.intersects(b._outline())
    for i in range(len(a.vertices)):
        if a._edge(i).intersects(b):
            return True
    return len(b.vertices) > 0 and a.contains(b.vertices[0])


# An ellipse against a straight-edged shape is the unit circle against that
# shape mapped onto it (`Ellipse._to_unit`), which stays straight-edged, so
# those pairs are the circle's exact tests. Against a circle or another
# ellipse, it is the closest point on an ellipse (accurate to rounding), and
# against a sector, whose arc that map would bend, its outline polygon. A
# flat ellipse is its segment (`Ellipse._segment`) throughout.
def _regions_overlap(a: Ellipse, b: Circle) -> Bool:
    if a._is_flat():
        return a._segment().intersects(b)
    return b.contains(a.closest_point(b.position))


def _regions_overlap(a: Ellipse, b: Rectangle) -> Bool:
    if a._is_flat():
        return a._segment().intersects(b)
    if b._radius() > 0.0:
        return a.intersects(b._outline())
    if b.rotation == a.rotation:
        return a._to_unit_upright(b).intersects(_UNIT_CIRCLE)
    return a._to_unit(b).intersects(_UNIT_CIRCLE)


def _regions_overlap(a: Ellipse, b: Triangle) -> Bool:
    if a._is_flat():
        return a._segment().intersects(b)
    if b._radius() > 0.0:
        return a.intersects(b._outline())
    return a._to_unit(b).intersects(_UNIT_CIRCLE)


def _regions_overlap(a: Ellipse, b: Sector) -> Bool:
    if a._is_flat():
        return a._segment().intersects(b)
    return a._outline().intersects(b)


def _regions_overlap(a: Ellipse, b: Polygon) -> Bool:
    if a._is_flat():
        return a._segment().intersects(b)
    if b._is_rounded():
        return a.intersects(b._outline())
    return a._to_unit(b).intersects(_UNIT_CIRCLE)


def _regions_overlap(a: Ellipse, b: Ellipse) -> Bool:
    # Mapped onto `a`'s unit circle, `b` is still an ellipse, turned unless
    # the two are turned alike.
    if a._is_flat():
        return b.intersects(a._segment())
    if b._is_flat():
        return a.intersects(b._segment())
    return a._to_unit(b).intersects(_UNIT_CIRCLE)


# A capsule against a curved or concave region: its spine comes within its
# radius of it (`_spine_distance`).
def _regions_overlap(a: Capsule, b: Ellipse) -> Bool:
    return _spine_distance(a._spine(), b) <= a._radius()


def _regions_overlap(a: Capsule, b: Sector) -> Bool:
    return _spine_distance(a._spine(), b) <= a._radius()


def _regions_overlap(a: Capsule, b: Polygon) -> Bool:
    return _spine_distance(a._spine(), b) <= a._radius()


# A `Shape` is any number of loops under either fill rule, which may be
# disjoint and may have holes, so it takes the test any two regions share:
# their boundaries meet, or one holds the other. While no edge of the shape
# meets the other shape, each of its loops lies wholly inside that shape
# or wholly outside it; and the other shape is in one piece, so if none of
# the shape's loops lies in it, one of its points stands for all of it.
# Against another `Shape`, `_regions_meet` does the same for each region.
def _regions_overlap(a: Shape, b: Shape) -> Bool:
    return _bounds_meet(a.bounds(), b.bounds()) and _regions_meet(
        a._flat, b._flat
    )


def _regions_overlap[B: Region](a: Shape, b: B) -> Bool:
    if not _bounds_meet(a.bounds(), b.bounds()):
        return False
    ref region = a._flat
    if region._edge_count() == 0:
        return False
    # A polygon with no vertices has no points to meet.
    comptime if B == Polygon:
        if len(rebind[Polygon](b).vertices) == 0:
            return False
    # A loop of one point is one edge of no length, so this finds a loop
    # that lies in `b` as well as an edge crossing into it.
    for i in range(region._edge_count()):
        if region._edge(i).intersects(b):
            return True
    return a.contains(b.closest_point(region.points[0]))


def _bounds_meet(a: Rectangle, b: Rectangle) -> Bool:
    """Whether two shapes' bounds share any point, or come within
    `_BOUNDS_SLACK` of it. Only a quick way to tell that two shapes are
    apart: a rectangle keeps its centre and size, so its sides round, and
    those of two shapes that touch may fall just short of each other."""
    var slack = _BOUNDS_SLACK * (
        abs(a.position.x)
        + abs(a.position.y)
        + abs(b.position.x)
        + abs(b.position.y)
        + a.width
        + a.height
        + b.width
        + b.height
    )
    return (
        a.left() <= b.right() + slack
        and b.left() <= a.right() + slack
        and a.bottom() <= b.top() + slack
        and b.bottom() <= a.top() + slack
    )


def _overlap_rank[S: Region]() -> Int:
    """Which of a pair `_regions_overlap` takes first: the higher rank."""
    comptime if S == Shape:
        return 5
    elif S == Capsule:
        return 4
    elif S == Ellipse:
        return 3
    elif S == Polygon:
        return 2
    elif S == Sector:
        return 1
    else:
        return 0


def _shapes_overlap[A: Region, B: Region](a: A, b: B) -> Bool:
    """Whether `a` and `b` share any point, boundaries included: the pair's
    test, picked when the program is compiled."""
    comptime if A == Rectangle and B == Rectangle:
        return _rectangles_overlap(rebind[Rectangle](a), rebind[Rectangle](b))
    elif conforms_to(A, _Collider) and conforms_to(B, _Collider):
        return _overlaps(a, b)
    elif _overlap_rank[A]() < _overlap_rank[B]():
        return _shapes_overlap(b, a)
    elif A == Shape:
        return _path_overlaps(rebind[Shape](a), b)
    elif A == Capsule:
        return _capsule_overlaps(rebind[Capsule](a), b)
    elif A == Ellipse:
        return _ellipse_overlaps(rebind[Ellipse](a), b)
    elif A == Polygon:
        return _polygon_overlaps(rebind[Polygon](a), b)
    else:
        return _sector_overlaps(rebind[Sector](a), b)


def _rectangles_overlap(a: Rectangle, b: Rectangle) -> Bool:
    # The commonest test in a game: two sharp, upright rectangles overlap
    # when their spans do along both axes, four comparisons and no polygon
    # test.
    if a._is_plain() and b._is_plain():
        return (
            a.left() <= b.right()
            and b.left() <= a.right()
            and a.bottom() <= b.top()
            and b.bottom() <= a.top()
        )
    return _overlaps(a, b)


def _path_overlaps[B: Region](a: Shape, b: B) -> Bool:
    comptime if B == Shape:
        return _regions_overlap(a, rebind[Shape](b))
    else:
        return _regions_overlap(a, b)


def _capsule_overlaps[B: Region](a: Capsule, b: B) -> Bool:
    comptime if B == Ellipse:
        return _regions_overlap(a, rebind[Ellipse](b))
    elif B == Polygon:
        return _regions_overlap(a, rebind[Polygon](b))
    else:
        return _regions_overlap(a, rebind[Sector](b))


def _ellipse_overlaps[B: Region](a: Ellipse, b: B) -> Bool:
    comptime if B == Ellipse:
        return _regions_overlap(a, rebind[Ellipse](b))
    elif B == Polygon:
        return _regions_overlap(a, rebind[Polygon](b))
    elif B == Sector:
        return _regions_overlap(a, rebind[Sector](b))
    elif B == Circle:
        return _regions_overlap(a, rebind[Circle](b))
    elif B == Rectangle:
        return _regions_overlap(a, rebind[Rectangle](b))
    else:
        return _regions_overlap(a, rebind[Triangle](b))


def _polygon_overlaps[B: Region](a: Polygon, b: B) -> Bool:
    comptime if B == Polygon:
        return _regions_overlap(a, rebind[Polygon](b))
    elif B == Sector:
        return _regions_overlap(a, rebind[Sector](b))
    elif B == Circle:
        return _regions_overlap(a, rebind[Circle](b))
    elif B == Rectangle:
        return _regions_overlap(a, rebind[Rectangle](b))
    else:
        return _regions_overlap(a, rebind[Triangle](b))


def _sector_overlaps[B: Region](a: Sector, b: B) -> Bool:
    comptime if B == Sector:
        return _regions_overlap(a, rebind[Sector](b))
    elif B == Circle:
        return _regions_overlap(a, rebind[Circle](b))
    elif B == Rectangle:
        return _regions_overlap(a, rebind[Rectangle](b))
    else:
        return _regions_overlap(a, rebind[Triangle](b))
