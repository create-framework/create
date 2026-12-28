"""A turned `Ellipse`: its `rotation` field, its bounds, and every test
against it, checked against the upright ellipse it equals or against
answers worked out by hand."""
from std.math import sqrt
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.math import PI
from create.geometry import (
    Capsule,
    Circle,
    Ellipse,
    Line,
    Polygon,
    Rectangle,
    Sector,
    Region,
    Triangle,
)
from create.math.point import Point
from create.math.vector import Vector


def _bar() -> Ellipse:
    # 40 wide and 10 high, turned a quarter: standing 40 tall and 10 wide.
    return Ellipse((0.0, 0.0), 40.0, 10.0, rotation=PI / 2.0)


def _standing() -> Ellipse:
    # The upright ellipse `_bar` equals.
    return Ellipse((0.0, 0.0), 10.0, 40.0)


def test_rotation_defaults_to_upright() raises -> None:
    var e = Ellipse((1.0, 2.0), 3.0, 4.0)
    assert_equal(e.rotation, 0.0)
    assert_equal(e, Ellipse((1.0, 2.0), 3.0, 4.0, rotation=0))


def test_rotation_takes_part_in_equality_and_printing() raises -> None:
    var e = Ellipse((0.0, 0.0), 3.0, 4.0, rotation=0.5)
    assert_true(e != Ellipse((0.0, 0.0), 3.0, 4.0))
    assert_equal(
        String(e),
        (
            "Ellipse(position=Point(0.0, 0.0), width=3.0, height=4.0,"
            " rotation=0.5)"
        ),
    )
    assert_equal(
        String(Ellipse((0.0, 0.0), 3, 4)),
        "Ellipse(position=Point(0.0, 0.0), width=3.0, height=4.0)",
    )


def test_bounds_hold_the_turned_ellipse() raises -> None:
    var b = _bar().bounds()
    assert_almost_equal(b.width, 10.0, atol=1e-9)
    assert_almost_equal(b.height, 40.0, atol=1e-9)
    # Turned an eighth, its bounds are a square, sqrt(a^2/2 + b^2/2) out.
    var d = Ellipse((3.0, 4.0), 40.0, 10.0, rotation=PI / 4.0).bounds()
    var half = sqrt((400.0 + 25.0) / 2.0)
    assert_equal(d.position, Point(3.0, 4.0))
    assert_almost_equal(d.width, 2.0 * half, atol=1e-9)
    assert_almost_equal(d.height, 2.0 * half, atol=1e-9)


def test_contains_a_point_along_its_turned_axes() raises -> None:
    var e = _bar()
    assert_true(e.contains(Point(0.0, 19.0)))
    assert_false(e.contains(Point(0.0, 21.0)))
    assert_true(e.contains(Point(4.0, 0.0)))
    assert_false(e.contains(Point(6.0, 0.0)))


def test_closest_point_lies_on_the_turned_curve() raises -> None:
    var top = _bar().closest_point(Point(0.0, 100.0))
    assert_almost_equal(top.x, 0.0, atol=1e-9)
    assert_almost_equal(top.y, 20.0, atol=1e-9)
    var side = _bar().closest_point(Point(100.0, 0.0))
    assert_almost_equal(side.x, 5.0, atol=1e-9)
    assert_almost_equal(side.y, 0.0, atol=1e-9)
    assert_equal(_bar().closest_point(Point(1.0, 2.0)), Point(1.0, 2.0))


def _assert_overlap_agrees[
    S: Region
](turned: Ellipse, upright: Ellipse, other: S, what: String) raises:
    assert_equal(turned.intersects(other), upright.intersects(other), what)
    assert_equal(other.intersects(turned), upright.intersects(other), what)


def _assert_holds_alike(
    turned_holds: Bool,
    upright_holds: Bool,
    holds_turned: Bool,
    holds_upright: Bool,
    what: String,
) raises:
    assert_equal(turned_holds, upright_holds, what)
    assert_equal(holds_turned, holds_upright, what)


def test_turned_a_quarter_it_agrees_with_the_upright_ellipse() raises -> None:
    # Offsets chosen off every tangency, so rounding in the turn can't flip
    # an answer.
    var t = _bar()
    var u = _standing()
    var offsets: List[Float64] = [-31.3, -17.7, -6.1, 0.3, 4.9, 13.3, 26.9]
    for x in offsets:
        for y in offsets:
            var at = Point(x, y)
            var what = String(at)
            var small = Circle(at, 3.7)
            _assert_overlap_agrees(t, u, small, what)
            _assert_holds_alike(
                t.contains(small),
                u.contains(small),
                small.contains(t),
                small.contains(u),
                what,
            )
            var big = Circle(at, 60.0)
            _assert_overlap_agrees(t, u, big, what)
            _assert_holds_alike(
                t.contains(big),
                u.contains(big),
                big.contains(t),
                big.contains(u),
                what,
            )
            var box = Rectangle(at, 9.1, 5.3)
            _assert_overlap_agrees(t, u, box, what)
            _assert_holds_alike(
                t.contains(box),
                u.contains(box),
                box.contains(t),
                box.contains(u),
                what,
            )
            var turned_box = Rectangle(at, 9.1, 5.3, rotation=0.7)
            _assert_overlap_agrees(t, u, turned_box, what)
            _assert_holds_alike(
                t.contains(turned_box),
                u.contains(turned_box),
                turned_box.contains(t),
                turned_box.contains(u),
                what,
            )
            var tri = Triangle(at, at + Vector(8.3, 1.1), at + Vector(2.2, 7.9))
            _assert_overlap_agrees(t, u, tri, what)
            _assert_holds_alike(
                t.contains(tri),
                u.contains(tri),
                tri.contains(t),
                tri.contains(u),
                what,
            )
            var poly = Polygon(
                [
                    at,
                    at + Vector(6.1, -2.3),
                    at + Vector(9.7, 4.1),
                    at + Vector(1.3, 6.7),
                ]
            )
            _assert_overlap_agrees(t, u, poly, what)
            _assert_holds_alike(
                t.contains(poly),
                u.contains(poly),
                poly.contains(t),
                poly.contains(u),
                what,
            )
            var slice = Sector(at, 7.3, 0.4, 2.1)
            _assert_overlap_agrees(t, u, slice, what)
            _assert_holds_alike(
                t.contains(slice),
                u.contains(slice),
                slice.contains(t),
                slice.contains(u),
                what,
            )
            var pill = Capsule(at, at + Vector(11.3, 3.1), 2.3)
            _assert_overlap_agrees(t, u, pill, what)
            _assert_holds_alike(
                t.contains(pill),
                u.contains(pill),
                pill.contains(t),
                pill.contains(u),
                what,
            )
            var oval = Ellipse(at, 12.1, 4.3)
            _assert_overlap_agrees(t, u, oval, what)
            _assert_holds_alike(
                t.contains(oval),
                u.contains(oval),
                oval.contains(t),
                oval.contains(u),
                what,
            )
            var turned_oval = Ellipse(at, 12.1, 4.3, rotation=0.9)
            _assert_overlap_agrees(t, u, turned_oval, what)
            _assert_holds_alike(
                t.contains(turned_oval),
                u.contains(turned_oval),
                turned_oval.contains(t),
                turned_oval.contains(u),
                what,
            )
            var line = Line(at, at + Vector(13.1, -5.3))
            assert_equal(line.intersects(t), line.intersects(u), what)
            assert_equal(t.contains(line), u.contains(line), what)


def test_maps_another_turned_ellipse_onto_its_unit_circle() raises -> None:
    # Every point of `b`, mapped by `a`'s map, lands on the ellipse that
    # map takes `b` to.
    var a = Ellipse((3.0, -2.0), 30.0, 12.0, rotation=0.4)
    var b = Ellipse((-7.0, 5.0), 22.0, 9.0, rotation=1.9)
    var image = a._to_unit(b)
    for p in b._vertices(32):
        var q = image._to_unit(a._to_unit(p))
        assert_almost_equal(q.x * q.x + q.y * q.y, 1.0, atol=1e-9)


def test_turned_ellipses_touch_where_their_ends_meet() raises -> None:
    # Lying along x, 20 out; standing on end, 5 across: they meet at 25.
    var lying = Ellipse((0.0, 0.0), 40.0, 10.0)
    var near = Ellipse((24.9, 0.0), 40.0, 10.0, rotation=PI / 2.0)
    var far = Ellipse((25.1, 0.0), 40.0, 10.0, rotation=PI / 2.0)
    assert_true(lying.intersects(near))
    assert_false(lying.intersects(far))
    assert_true(far.intersects(Ellipse((25.1, 0.0), 40.0, 10.0, rotation=1.0)))


def test_turned_alike_they_stay_upright_to_each_other() raises -> None:
    # Both turned an eighth, side by side across their short axes, 10 apart
    # at the centres when they touch.
    var across = Vector.from_angle(3.0 * PI / 4.0)
    var a = Ellipse((0.0, 0.0), 40.0, 10.0, rotation=PI / 4.0)
    var near = Ellipse(Point(across * 9.9), 40.0, 10.0, rotation=PI / 4.0)
    var far = Ellipse(Point(across * 10.1), 40.0, 10.0, rotation=PI / 4.0)
    assert_true(a.intersects(near))
    assert_false(a.intersects(far))


def test_holds_a_turned_ellipse() raises -> None:
    var big = Ellipse((0.0, 0.0), 100.0, 80.0, rotation=0.3)
    var small = Ellipse((5.0, 5.0), 20.0, 10.0, rotation=1.2)
    assert_true(big.contains(small))
    assert_false(small.contains(big))
    assert_false(big.contains(small.move_to((48.0, 0.0))))


def test_a_capsule_misses_it_turned_but_hits_it_upright() raises -> None:
    # A post at x = 10: the lying ellipse reaches 20 along x, the standing
    # one only 5.
    var post = Capsule((10.0, -50.0), (10.0, 50.0), 4.0)
    assert_true(post.intersects(Ellipse((0.0, 0.0), 40.0, 10.0)))
    assert_false(post.intersects(_bar()))
    assert_true(Capsule((10.0, -50.0), (10.0, 50.0), 5.1).intersects(_bar()))
    # A slanted post, closest to the turned ellipse along its side.
    var slant = Capsule((7.0, -30.0), (12.0, 30.0), 1.0)
    assert_false(slant.intersects(_bar()))
    assert_true(slant.intersects(Ellipse((0.0, 0.0), 40.0, 10.0)))


def test_a_line_crosses_it_only_within_its_turned_width() raises -> None:
    assert_true(Line((4.0, -30.0), (4.0, 30.0)).intersects(_bar()))
    assert_false(Line((6.0, -30.0), (6.0, 30.0)).intersects(_bar()))


def test_flat_and_turned_it_is_a_sloping_segment() raises -> None:
    var flat = Ellipse((0.0, 0.0), 20.0, 0.0, rotation=PI / 4.0)
    var half = 10.0 / sqrt(2.0)
    var b = flat.bounds()
    assert_almost_equal(b.width, 2.0 * half, atol=1e-9)
    assert_almost_equal(b.height, 2.0 * half, atol=1e-9)
    assert_false(flat.contains(Point(3.0, -3.0)))
    assert_true(flat.intersects(Circle((5.0, 5.0), 1.0)))
    assert_false(flat.intersects(Circle((5.0, -5.0), 1.0)))
    assert_true(Line((-5.0, 5.0), (5.0, -5.0)).intersects(flat))
    assert_false(Line((6.0, -5.0), (10.0, -1.0)).intersects(flat))
    var near = flat.closest_point(Point(0.0, 10.0))
    assert_almost_equal(near.x, 5.0, atol=1e-9)
    assert_almost_equal(near.y, 5.0, atol=1e-9)
    # Standing flat, it lies along its height instead. A point exactly on a
    # sloping segment depends on the last bit of rounding, so it is reached
    # through `closest_point` rather than tested with `contains`.
    var standing = Ellipse((0.0, 0.0), 0.0, 20.0, rotation=PI / 4.0)
    assert_false(standing.contains(Point(3.0, 3.0)))
    var reached = standing.closest_point(Point(-10.0, 0.0))
    assert_almost_equal(reached.x, -5.0, atol=1e-9)
    assert_almost_equal(reached.y, 5.0, atol=1e-9)


def test_a_negative_width_turned_bounds_only_its_segment() raises -> None:
    # A negative width counts as 0, as its segment does, so a turned one
    # is bounded by the segment along its height alone.
    var e = Ellipse((0.0, 0.0), -20.0, 10.0, rotation=PI / 4.0)
    var half = 5.0 / sqrt(2.0)
    var b = e.bounds()
    assert_almost_equal(b.width, 2.0 * half, atol=1e-9)
    assert_almost_equal(b.height, 2.0 * half, atol=1e-9)
    assert_true(Rectangle((0.0, 0.0), 8.0, 8.0).contains(e))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
