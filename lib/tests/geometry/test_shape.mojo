from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.geometry import (
    Path,
    Arc,
    Bezier,
    Capsule,
    Circle,
    Ellipse,
    FillRule,
    Line,
    Shape,
    Polygon,
    Rectangle,
    Sector,
    Region,
    Spline,
    Triangle,
)
from create.math import PI, TAU, Point, Vector, is_nan


def _assert_point_near(p: Point, q: Point, tol: Float64 = 1e-9) raises:
    assert_almost_equal(p.x, q.x, atol=tol)
    assert_almost_equal(p.y, q.y, atol=tol)


def _tab() -> Shape:
    """A 100 by 40 rectangle whose top bulges up into a curve, to y = 77.5
    in the middle."""
    return (
        Path((-50, 0))
        .line_to((50, 0))
        .line_to((50, 40))
        .bezier_to((50, 90), (-50, 90), (-50, 40))
        .close()
    )


def _ring(
    sweep: Float64 = TAU, fill_rule: FillRule = FillRule.EVEN_ODD
) -> Shape:
    """A 200-unit square, counter-clockwise, with a circle of radius 30 in
    its middle, running counter-clockwise for a positive `sweep`."""
    var square = Path((-100, -100)).lines_to(
        [(100, -100), (100, 100), (-100, 100)]
    )
    var circle = Path((30, 0)).arc_to((0, 0), sweep)
    return Shape(square, fill_rule=fill_rule).add(circle)


def _square(position: Point, half: Float64) -> Shape:
    return (
        Path(position + Vector(-half, -half))
        .lines_to(
            [
                position + Vector(half, -half),
                position + Vector(half, half),
                position + Vector(-half, half),
            ]
        )
        .close()
    )


def test_outlines_are_begun_and_added_to() raises -> None:
    var tab = _tab()
    assert_equal(len(tab._outlines), 1)
    assert_equal(len(tab._outlines[0].segments), 3)
    assert_true(tab._outlines[0].segments[0].straight)
    assert_false(tab._outlines[0].segments[2].straight)
    var ring = _ring()
    assert_equal(len(ring._outlines), 2)
    assert_equal(len(Shape()._outlines), 0)
    assert_equal(len(Path((1, 2)).close()._outlines), 1)


def test_prints_as_the_calls_that_build_it() raises -> None:
    assert_equal(String(Shape()), "Shape()")
    assert_equal(
        String(Shape(fill_rule=FillRule.NONZERO)),
        "Shape(fill_rule=FillRule.NONZERO)",
    )
    var shape = Shape(
        Path((0, 0)).line_to((1, 0)), fill_rule=FillRule.NONZERO
    ).add(Path((5, 5)).bezier_to((6, 5), (6, 6), (5, 6)))
    var printed = String(shape)
    assert_equal(
        printed,
        (
            "Shape(Path(Point(0.0, 0.0)).line_to(Point(1.0, 0.0)),"
            " fill_rule=FillRule.NONZERO).add(Path(Point(5.0,"
            " 5.0)).bezier_to(Point(6.0, 5.0), Point(6.0, 6.0), Point(5.0,"
            " 6.0)))"
        ),
    )
    # The printed calls build an equal shape.
    var rebuilt = Shape(
        Path(Point(0.0, 0.0)).line_to(Point(1.0, 0.0)),
        fill_rule=FillRule.NONZERO,
    ).add(
        Path(Point(5.0, 5.0)).bezier_to(
            Point(6.0, 5.0), Point(6.0, 6.0), Point(5.0, 6.0)
        )
    )
    assert_true(rebuilt == shape)


def test_equality_compares_outlines_and_rule() raises -> None:
    assert_true(_tab() == _tab())
    assert_true(_tab() != _tab().add(Path((0, 0)).line_to((1, 0))))
    assert_true(_ring() != _ring(fill_rule=FillRule.NONZERO))
    assert_true(
        _ring().with(fill_rule=FillRule.NONZERO)
        == _ring(fill_rule=FillRule.NONZERO)
    )


def test_with_a_fill_rule_changes_what_the_tests_read() raises -> None:
    var ring = _ring()
    assert_true(ring.fill_rule() == FillRule.EVEN_ODD)
    assert_false(ring.contains((0, 0)))
    var solid = ring.with(fill_rule=FillRule.NONZERO)
    assert_true(solid.fill_rule() == FillRule.NONZERO)
    assert_true(solid.contains((0, 0)))
    assert_true(ring.with(fill_rule=None).fill_rule() == FillRule.EVEN_ODD)


def test_an_arc_of_negative_radius_is_its_centre_as_a_shape() raises -> None:
    var shape = Shape(Arc((3, 4), -50, 0, PI))
    assert_equal(len(shape._outlines), 1)
    assert_true(shape._outlines[0].start == Point(3, 4))
    assert_equal(len(shape._outlines[0].segments), 0)


def test_contains_follows_the_curve() raises -> None:
    var tab = _tab()
    assert_true(tab.contains((0, 20)))
    assert_true(tab.contains((0, 70)))  # under the bulge
    assert_false(tab.contains((0, 80)))  # above it
    assert_false(tab.contains((45, 70)))  # beside it, where it curves down
    assert_true(tab.contains((50, 20)))  # on an edge
    assert_true(tab.contains((-50, 40)))  # closed back to the start


def test_even_odd_makes_a_hole_whichever_way_it_runs() raises -> None:
    for sweep in [TAU, -TAU]:
        var ring = _ring(sweep)
        assert_false(ring.contains((0, 0)))
        assert_true(ring.contains((60, 0)))
        assert_true(ring.contains((30, 0)))  # on the hole's edge
        assert_false(ring.contains((150, 0)))


def test_nonzero_makes_a_hole_only_when_it_runs_the_other_way() raises -> None:
    assert_true(_ring(TAU, FillRule.NONZERO).contains((0, 0)))
    assert_false(_ring(-TAU, FillRule.NONZERO).contains((0, 0)))
    assert_true(_ring(TAU).with(fill_rule=FillRule.NONZERO).contains((0, 0)))


def test_area_takes_out_the_hole() raises -> None:
    var expected = 200.0 * 200.0 - PI * 30.0 * 30.0
    assert_almost_equal(_ring().area(), expected, rtol=1e-4)
    assert_almost_equal(_ring(-TAU).area(), expected, rtol=1e-4)
    assert_almost_equal(
        _ring(TAU, FillRule.NONZERO).area(), 200.0 * 200.0, rtol=1e-9
    )
    assert_equal(Shape().area(), 0.0)
    assert_equal(Path((1, 1)).line_to((2, 2)).close().area(), 0.0)


def test_center_is_the_centroid_of_what_it_encloses() raises -> None:
    _assert_point_near(_ring().center(), Point(0, 0), 1e-6)
    _assert_point_near(
        _ring().move_by(Vector(10, 5)).center(), Point(10, 5), 1e-6
    )
    # A square with a square hole in its right half: the centroid moves left.
    var holed = _square(Point(0, 0), 10).add(_square(Point(5, 0), 2))
    var area = 400.0 - 16.0
    _assert_point_near(holed.center(), Point(-16.0 * 5.0 / area, 0), 1e-9)
    assert_equal(Shape().center(), Point(0, 0))


def _box(x: Float64, y: Float64, width: Float64, height: Float64) -> Path:
    """The outline of a rectangle, its lower left corner at `(x, y)`."""
    return Path((x, y)).lines_to(
        [(x + width, y), (x + width, y + height), (x, y + height)]
    )


def _assert_measures(shape: Shape, area: Float64, center: Point) raises:
    """Check the area and centre of `shape` as it is, and turned: turning
    leaves edges that lay on each other apart by a rounding error."""
    assert_almost_equal(shape.area(), area, atol=1e-7)
    _assert_point_near(shape.center(), center, 1e-7)
    var about = Point(3.3, -1.7)
    for i in range(1, 60):
        var angle = Float64(i) * 0.107
        var turned = shape.rotate(angle, about=about)
        assert_almost_equal(turned.area(), area, atol=1e-7)
        _assert_point_near(
            turned.center(), about + (center - about).rotate(angle), 1e-7
        )


def test_edges_lying_on_each_other_are_measured_once() raises -> None:
    var nonzero = Shape(_box(0, 0, 4, 2), fill_rule=FillRule.NONZERO)
    # Two rectangles overlapping side by side, sharing part of two edges.
    var overlapping = nonzero.add(_box(2, 0, 4, 2))
    _assert_measures(overlapping, 12.0, Point(3, 1))
    var moved = overlapping.move_to((10, 20)).bounds()
    _assert_point_near(moved.position, Point(10, 20))
    # The same outline twice, and three times under the even-odd rule.
    _assert_measures(nonzero.add(_box(0, 0, 4, 2)), 8.0, Point(2, 1))
    var thrice = Shape(_box(0, 0, 4, 2)).add(_box(0, 0, 4, 2))
    _assert_measures(thrice.add(_box(0, 0, 4, 2)), 8.0, Point(2, 1))
    # One inside the other, against its edge.
    _assert_measures(nonzero.add(_box(0, 0.5, 2, 1)), 8.0, Point(2, 1))
    # A third outline crossing the edges the first two share.
    var crossed = nonzero.add(_box(1, -1, 1, 4)).add(_box(0, 0, 4, 2))
    _assert_measures(crossed, 10.0, Point(1.9, 1))


def test_points_in_a_line_have_no_area_whichever_way_it_runs() raises -> None:
    # Doubled back on itself, so turning it leaves slivers between its edges.
    var line = Shape(
        Path((0, 0)).lines_to([(100, 0), (20, 0), (50, 0), (90, 0)])
    )
    for degree in range(360):
        var angle = Float64(degree) * PI / 180.0
        var turned = line.rotate(angle, about=(0, 0))
        assert_almost_equal(turned.area(), 0.0, atol=1e-9)
        _assert_point_near(
            turned.center(), Point(0, 0) + Vector(52, 0).rotate(angle)
        )


def test_a_long_thin_shape_keeps_its_area() raises -> None:
    var flat = Shape(_box(0, 0, 1e6, 2e-5))
    assert_almost_equal(flat.area(), 20.0, rtol=1e-9)
    _assert_point_near(flat.center(), Point(5e5, 1e-5))
    var upright = Shape(_box(0, 0, 2e-5, 1e6))
    assert_almost_equal(upright.area(), 20.0, rtol=1e-9)
    _assert_point_near(upright.center(), Point(1e-5, 5e5))


def test_a_point_that_is_not_finite_leaves_no_measure() raises -> None:
    for bad in [
        FloatLiteral.infinity,
        -FloatLiteral.infinity,
        FloatLiteral.nan,
    ]:
        var shape = Shape(Path((0, 0)).lines_to([(bad, 0), (1, 1)]))
        assert_true(is_nan(shape.area()))
        assert_true(is_nan(shape.center().x))
        assert_true(is_nan(shape.move_to((3, 4)).area()))


def test_a_row_of_outlines_is_measured_whichever_way_it_runs() raises -> None:
    var row = Shape()
    for i in range(400):
        row = row.add(_box(3.0 * Float64(i), 0, 2, 1))
    for angle in [0.0, 0.01, PI / 4.0, PI / 2.0]:
        var turned = row.rotate(angle, about=(0, 0))
        assert_almost_equal(turned.area(), 800.0, atol=1e-7)
        _assert_point_near(
            turned.center(),
            Point(0, 0) + Vector(599.5, 0.5).rotate(angle),
            1e-7,
        )


def test_outlines_crossing_between_their_corners_are_measured() raises -> None:
    # A plus of two bars, and the same with the middle left out.
    var plus = Shape(_box(-3, -1, 6, 2), fill_rule=FillRule.NONZERO).add(
        _box(-1, -3, 2, 6)
    )
    _assert_measures(plus, 20.0, Point(0, 0))
    _assert_measures(plus.with(fill_rule=FillRule.EVEN_ODD), 16.0, Point(0, 0))
    # A bow tie: two triangles, one twice as wide and as tall as the other.
    var bow = Shape(Path((-2, -2)).lines_to([(4, 4), (4, -4), (-2, 2)]))
    _assert_measures(
        bow, 20.0, Point((16.0 * 8.0 / 3.0 - 4.0 * 4.0 / 3.0) / 20.0, 0)
    )


def test_bounds_are_exact_round_the_curves() raises -> None:
    var b = _tab().bounds()
    assert_almost_equal(b.left(), -50.0)
    assert_almost_equal(b.right(), 50.0)
    assert_almost_equal(b.bottom(), 0.0)
    assert_almost_equal(b.top(), 77.5)
    assert_equal(Shape().bounds().width, 0.0)


def test_closest_point_is_on_the_nearest_outline() raises -> None:
    var ring = _ring()
    assert_equal(ring.closest_point((60, 0)), Point(60, 0))
    # On the flattened circle, a chord's width from the true one.
    var in_hole = ring.closest_point((5, 0))
    assert_almost_equal(in_hole.distance(Point(0, 0)), 30.0, rtol=1e-3)
    assert_true(in_hole.x > 29.0)
    assert_equal(Shape().closest_point((3, 4)), Point(3, 4))


def test_moving_turning_and_scaling() raises -> None:
    var tab = _tab()
    var moved = tab.move_by(Vector(100, 0))
    assert_true(moved.contains((100, 70)))
    assert_false(moved.contains((0, 70)))
    var turned = tab.rotate(PI / 2, about=Point(0, 0))
    assert_true(turned.contains((-70, 0)))
    assert_false(turned.contains((0, 70)))
    var scaled = tab.scale(2, about=Point(0, 0))
    assert_almost_equal(scaled.area(), 4.0 * tab.area(), rtol=1e-9)
    assert_almost_equal(scaled.bounds().top(), 155.0)
    var collapsed = tab.scale(-1, about=Point(3, 4))
    assert_equal(collapsed.area(), 0.0)
    assert_equal(collapsed.bounds().position, Point(3, 4))


def test_moving_keeps_the_flattening_with_the_curves() raises -> None:
    var delta = Vector(12.5, -3.0)
    var moved = _tab().move_by(delta)
    var built = (
        Path(Point(-50, 0) + delta)
        .line_to(Point(50, 0) + delta)
        .line_to(Point(50, 40) + delta)
        .bezier_to(
            Point(50, 90) + delta,
            Point(-50, 90) + delta,
            Point(-50, 40) + delta,
        )
        .close()
    )
    assert_equal(len(moved._flat.points), len(built._flat.points))
    for i in range(len(moved._flat.points)):
        _assert_point_near(moved._flat.points[i], built._flat.points[i], 1e-9)


def test_shapes_overlap_unless_one_sits_in_a_hole() raises -> None:
    var ring = _ring()
    var in_band = _square(Point(60, 0), 5)
    var in_hole = _square(Point(0, 0), 5)
    var touching = _square(Point(105, 0), 5)
    var far = _square(Point(500, 0), 5)
    assert_true(ring.intersects(in_band) and in_band.intersects(ring))
    assert_false(ring.intersects(in_hole) or in_hole.intersects(ring))
    assert_true(ring.intersects(touching) and touching.intersects(ring))
    assert_false(ring.intersects(far) or far.intersects(ring))
    # A path round the whole ring overlaps it, though no edges meet.
    var around = _square(Point(0, 0), 300)
    assert_true(ring.intersects(around) and around.intersects(ring))
    # Only a second outline of a path reaches the ring.
    var two = _square(Point(500, 0), 5).add(in_band)
    assert_true(ring.intersects(two) and two.intersects(ring))


def test_a_shape_overlaps_no_empty_polygon() raises -> None:
    var square = _square(Point(0, 0), 100)
    var empty = Polygon(List[Point]())
    assert_false(square.intersects(empty))
    assert_false(empty.intersects(square))


def _assert_converts[S: Region](shape: S, rtol: Float64 = 1e-3) raises:
    """`Shape(shape)` covers what `shape` does: the same area and bounds,
    within the flattening, and the same points on a grid across it."""
    var path = Shape(shape)
    assert_almost_equal(path.area(), shape.area(), rtol=rtol)
    var a = path.bounds()
    var b = shape.bounds()
    # A rounded shape's own bounds may come from its flattened outline,
    # just inside its curves.
    var size = max(b.width, b.height)
    assert_almost_equal(a.left(), b.left(), atol=2e-4 * size)
    assert_almost_equal(a.right(), b.right(), atol=2e-4 * size)
    assert_almost_equal(a.bottom(), b.bottom(), atol=2e-4 * size)
    assert_almost_equal(a.top(), b.top(), atol=2e-4 * size)
    # Off the boundary by more than the flattening, the two agree.
    for i in range(11):
        for j in range(11):
            var p = Point(
                b.left() - 5 + (b.width + 10) * Float64(i) / 10.0,
                b.bottom() - 5 + (b.height + 10) * Float64(j) / 10.0,
            )
            var near = shape.closest_point(p).distance(p) < 1e-2 * size
            if shape.contains(p) and not near:
                assert_true(path.contains(p))
            elif not shape.contains(p):
                var gap = shape.closest_point(p).distance(p)
                if gap > 1e-2 * size:
                    assert_false(path.contains(p))


def test_every_shape_converts_to_the_same_region() raises -> None:
    _assert_converts(Rectangle((10, 5), 80, 40))
    _assert_converts(Rectangle((10, 5), 80, 40, corner_radius=12))
    _assert_converts(Rectangle((10, 5), 80, 40, corner_radius=12, rotation=0.4))
    _assert_converts(Circle((3, -2), 25))
    _assert_converts(Ellipse((3, -2), 80, 30, rotation=0.7))
    _assert_converts(Capsule((-20, 0), (30, 10), 12))
    _assert_converts(Triangle((0, 0), (60, 5), (10, 50)))
    _assert_converts(Triangle((0, 0), (60, 5), (10, 50), corner_radius=6))
    _assert_converts(Sector((0, 0), 50, 0.3, 2.0))
    # A rounded sector's own area is its outline polygon's, its arc cut
    # into chords 64 to a turn, which miss 0.14% of it here; the path
    # follows the arc far more closely.
    _assert_converts(Sector((0, 0), 50, 0.3, -4.5, corner_radius=8), rtol=2e-3)
    _assert_converts(
        Polygon((0, 0), (40, 0), (40, 20), (20, 20), (20, 40), (0, 40))
    )
    _assert_converts(Polygon.star((0, 0), 50, 20, 5, corner_radius=5))


def test_a_rounded_corner_is_an_arc() raises -> None:
    var path = Shape(Rectangle((0, 0), 80, 40, corner_radius=10))
    var straight = 0
    for segment in path._outlines[0].segments:
        if segment.straight:
            straight += 1
    # Four sides between quarter circles of two Béziers each, the last side
    # the edge closing the outline, which is no segment.
    assert_equal(straight, 3)
    assert_equal(len(path._outlines[0].segments), 3 + 4 * 2)


def test_a_curve_closes_back_to_its_start() raises -> None:
    var arc = Shape(Arc((0, 0), 10, 0, PI))
    # A half disc: the arc, closed by its diameter.
    assert_almost_equal(arc.area(), PI * 50.0, rtol=1e-4)
    assert_equal(Shape(Line((0, 0), (10, 0))).area(), 0.0)
    var bezier = Bezier((0, 0), (0, 10), (10, 10), (10, 0))
    assert_true(Shape(bezier).contains((5, 5)))
    var spline = Spline([Point(0, 0), Point(10, 10), Point(20, 0)])
    assert_true(Shape(spline).contains((10, 5)))


def test_a_shape_added_inside_makes_a_hole() raises -> None:
    var ring = Shape(Circle((0, 0), 100)).add(Rectangle((0, 0), 60, 60))
    assert_false(ring.contains((0, 0)))
    assert_true(ring.contains((70, 0)))
    assert_almost_equal(ring.area(), PI * 100.0 * 100.0 - 3600.0, rtol=1e-4)
    # Under nonzero, both running counter-clockwise, the hole fills.
    var solid = ring.with(fill_rule=FillRule.NONZERO)
    assert_true(solid.contains((0, 0)))


def test_a_crossing_polygon_has_a_hole_unless_nonzero() raises -> None:
    var star = Polygon(
        Point(0, 50),
        Point(29.39, -40.45),
        Point(-47.55, 15.45),
        Point(47.55, 15.45),
        Point(-29.39, -40.45),
    )
    assert_true(star.contains((0, 0)))
    assert_false(Shape(star).contains((0, 0)))
    assert_true(Shape(star, fill_rule=FillRule.NONZERO).contains((0, 0)))


def test_a_line_meets_a_shape_unless_in_its_hole() raises -> None:
    var ring = _ring()
    assert_true(Line((50, 50), (70, 60)).intersects(ring))  # in the band
    assert_false(Line((-10, 0), (10, 5)).intersects(ring))  # in the hole
    assert_true(Line((10, 0), (50, 0)).intersects(ring))  # across its edge
    assert_true(Line((-150, 0), (150, 0)).intersects(ring))  # ends outside
    assert_false(Line((200, 200), (220, 200)).intersects(ring))


def test_an_arc_meets_a_shape_unless_in_its_hole() raises -> None:
    var ring = _ring()
    assert_true(Arc((0, 0), 60, 0, PI).intersects(ring))
    assert_false(Arc((0, 0), 15, 0, PI).intersects(ring))
    assert_true(Arc((30, 0), 10, 0, TAU).intersects(ring))
    assert_false(Arc((300, 0), 10, 0, TAU).intersects(ring))


def test_a_bezier_meets_a_shape_unless_in_its_hole() raises -> None:
    var ring = _ring()
    assert_true(Bezier((50, 0), (60, 20), (70, -20), (80, 0)).intersects(ring))
    assert_false(Bezier((-10, 0), (-5, 10), (5, -10), (10, 0)).intersects(ring))
    assert_true(Bezier((0, 0), (20, 20), (40, 20), (60, 0)).intersects(ring))
    assert_false(
        Bezier((200, 0), (210, 20), (220, 20), (230, 0)).intersects(ring)
    )


def test_a_spline_meets_a_shape_unless_in_its_hole() raises -> None:
    var ring = _ring()
    var inside: List[Point] = [(50, 0), (60, 10), (70, 0)]
    var in_hole: List[Point] = [(-10, 0), (0, 10), (10, 0)]
    var across: List[Point] = [(0, 0), (20, 10), (60, 0)]
    var far: List[Point] = [(200, 0), (210, 10), (220, 0)]
    assert_true(Spline(inside^).intersects(ring))
    assert_false(Spline(in_hole^).intersects(ring))
    assert_true(Spline(across^).intersects(ring))
    assert_false(Spline(far^).intersects(ring))


def test_a_shape_holds_a_circle_in_its_band_only() raises -> None:
    var ring = _ring()
    assert_true(ring.contains(Circle((60, 60), 10)))
    assert_false(ring.contains(Circle((0, 0), 10)))  # in the hole
    assert_false(ring.contains(Circle((0, 0), 50)))  # round the hole
    assert_false(ring.contains(Circle((95, 0), 10)))  # out past the side
    assert_true(ring.contains(Circle((65, 0), 35)))  # touching both edges


def test_a_union_holds_a_shape_across_an_outline_s_start() raises -> None:
    # Two overlapping discs, the first circle starting at (100, 0) inside
    # the second: that point is a seam, not the rim.
    var joined = Shape(Circle((0, 0), 100), fill_rule=FillRule.NONZERO).add(
        Circle((50, 0), 100)
    )
    assert_true(joined.contains(Circle((90, 0), 20)))
    assert_true(joined.contains(_square(Point(100, 0), 10)))
    assert_false(joined.contains(Circle((150, 0), 20)))


def test_a_shape_holds_every_shape_in_its_band() raises -> None:
    # Each shape, about the origin, is held moved into the band, and not
    # where it bridges the hole.
    var ring = _ring()
    var band = Vector(60, 60)
    assert_true(
        ring.contains(
            Rectangle((0, 0), 30, 20, corner_radius=4, rotation=0.5).move_by(
                band
            )
        )
    )
    assert_false(
        ring.contains(Rectangle((0, 0), 30, 20, corner_radius=4, rotation=0.5))
    )
    assert_true(
        ring.contains(Rectangle((0, 0), 30, 20, rotation=0.5).move_by(band))
    )
    assert_false(ring.contains(Rectangle((0, 0), 30, 20, rotation=0.5)))
    assert_true(
        ring.contains(
            Triangle((-15, -10), (15, -10), (0, 15), corner_radius=3).move_by(
                band
            )
        )
    )
    assert_false(
        ring.contains(Triangle((-15, -10), (15, -10), (0, 15), corner_radius=3))
    )
    assert_true(
        ring.contains(Triangle((-15, -10), (15, -10), (0, 15)).move_by(band))
    )
    assert_false(ring.contains(Triangle((-15, -10), (15, -10), (0, 15))))
    assert_true(
        ring.contains(Ellipse((0, 0), 30, 16, rotation=0.7).move_by(band))
    )
    assert_false(ring.contains(Ellipse((0, 0), 30, 16, rotation=0.7)))
    assert_true(ring.contains(Capsule((-12, 0), (12, 0), 6).move_by(band)))
    assert_false(ring.contains(Capsule((-12, 0), (12, 0), 6)))
    assert_true(ring.contains(Sector((0, 0), 18, 0.3, 4.0).move_by(band)))
    assert_false(ring.contains(Sector((0, 0), 18, 0.3, 4.0)))
    assert_true(
        ring.contains(
            Sector((0, 0), 18, 0.3, 4.0, corner_radius=3).move_by(band)
        )
    )
    assert_false(ring.contains(Sector((0, 0), 18, 0.3, 4.0, corner_radius=3)))
    assert_true(ring.contains(Polygon.star((0, 0), 18, 8, 5).move_by(band)))
    assert_false(ring.contains(Polygon.star((0, 0), 18, 8, 5)))
    assert_true(
        ring.contains(
            Polygon.star((0, 0), 18, 8, 5, corner_radius=2).move_by(band)
        )
    )
    assert_false(ring.contains(Polygon.star((0, 0), 18, 8, 5, corner_radius=2)))
    assert_true(ring.contains(_square(Point(0, 0), 12).move_by(band)))
    assert_false(ring.contains(_square(Point(0, 0), 12)))


def test_a_shape_holds_a_curve_in_its_band_only() raises -> None:
    var ring = _ring()
    assert_true(ring.contains(Line((50, 50), (70, 60))))
    assert_false(ring.contains(Line((50, 0), (-50, 0))))  # across the hole
    assert_true(ring.contains(Arc((60, 60), 10, 0, PI)))
    assert_true(ring.contains(Arc((0, 0), 40, 0, TAU)))  # round the hole
    assert_false(ring.contains(Arc((40, 0), 20, PI / 2, PI)))  # into it
    assert_true(ring.contains(Bezier((40, 60), (50, 80), (70, 40), (80, 60))))
    assert_false(ring.contains(Bezier((-50, 0), (-20, 40), (20, 40), (50, 0))))


def test_a_shape_holds_a_ring_nested_in_it() raises -> None:
    var ring = _ring()
    assert_true(
        ring.contains(_ring().scale(0.2, about=(0, 0)).move_by(Vector(65, 65)))
    )
    assert_false(ring.contains(_ring().scale(0.4, about=(0, 0))))
    # A ring round the hole, its own hole round that one: held, since the
    # path's hole lies in the other's.
    var around = (
        Path((-50, -50))
        .lines_to([(50, -50), (50, 50), (-50, 50)])
        .close()
        .add(Circle((0, 0), 40))
    )
    assert_true(ring.contains(around))
    assert_false(around.contains(ring))


def test_round_shapes_hold_a_shape_reaching_its_corners() raises -> None:
    # The ring's square reaches 141.4 from the centre, at its corners.
    var ring = _ring()
    assert_true(Circle((0, 0), 150).contains(ring))
    assert_false(Circle((0, 0), 140).contains(ring))
    assert_true(Ellipse((0, 0), 300, 300, rotation=0.4).contains(ring))
    assert_false(Ellipse((0, 0), 300, 200).contains(ring))
    assert_true(Capsule((-10, 0), (10, 0), 150).contains(ring))
    # The spine's end is 134.5 from the corners.
    assert_false(Capsule((-10, 0), (10, 0), 130).contains(ring))


def test_a_rectangle_holds_a_shape_unless_it_pokes_out() raises -> None:
    var ring = _ring()
    assert_true(Rectangle((0, 0), 210, 210).contains(ring))
    assert_false(Rectangle((0, 0), 190, 250).contains(ring))
    # Rounded, its corners cut across the square's.
    assert_false(Rectangle((0, 0), 210, 210, corner_radius=20).contains(ring))
    assert_true(Rectangle((0, 0), 210, 210, rotation=PI / 2).contains(ring))


def test_a_triangle_holds_a_shape_inside_it() raises -> None:
    var tab = _tab()
    assert_true(Triangle((-200, -10), (200, -10), (0, 300)).contains(tab))
    assert_false(Triangle((-200, 10), (200, 10), (0, 300)).contains(tab))


def test_a_polygon_holds_a_shape_unless_across_its_notch() raises -> None:
    var tab = _tab()
    assert_true(Polygon.regular((0, 40), 120, 6).contains(tab))
    # A U whose notch, x from -20 to 20 above y = 20, the tab bridges.
    var u = Polygon(
        (-60, -10),
        (60, -10),
        (60, 100),
        (20, 100),
        (20, 20),
        (-20, 20),
        (-20, 100),
        (-60, 100),
    )
    assert_false(u.contains(tab))
    assert_true(u.contains(_square(Point(40, 60), 10)))
    assert_true(
        Polygon((-100, -100), (100, -100), (100, 100), (-100, 100)).contains(
            _ring()
        )
    )


def test_a_sector_holds_a_shape_in_its_wedge_only() raises -> None:
    var wedge = Sector((0, 0), 100, 0, PI / 2)
    assert_true(wedge.contains(_square(Point(40, 40), 10)))
    assert_false(wedge.contains(_square(Point(0, 0), 10)))  # across its tip
    assert_false(wedge.contains(_square(Point(70, 70), 10)))  # past its arc
    var rounded = Sector((0, 0), 100, 0, PI / 2, corner_radius=10)
    assert_true(rounded.contains(_square(Point(40, 40), 10)))
    # A wide sector, more than half a disc, holds a path across its tip.
    var wide = Sector((0, 0), 100, -PI / 4, 3 * PI / 2)
    assert_true(wide.contains(_square(Point(-10, 10), 10)))


def test_area_and_center_hold_with_nearly_level_edges() raises -> None:
    # A rounded corner found through `cos` and `sin` ends a rounding error
    # off its edge's height, so the edge is nearly level but not quite.
    var rectangles: List[Rectangle] = [
        Rectangle((-51.9, 45), 27, 14, corner_radius=4),
        Rectangle((-48.4, -52), 32, 14, corner_radius=2),
        Rectangle((5.8, 10.5), 76, 62, corner_radius=5),
        Rectangle((2.2, -42.6), 26, 48, corner_radius=5),
    ]
    for r in rectangles:
        var shape = Shape(r)
        assert_almost_equal(shape.area(), r.area(), rtol=1e-3)
        _assert_point_near(shape.center(), r.position, 1e-2)


def test_center_of_points_in_a_line_is_their_mean() raises -> None:
    var line = Shape(Polygon((4.9, 8.82), (-4.5, -8.1), (-0.9, -1.62)))
    _assert_point_near(line.center(), Point(-0.5 / 3, -0.9 / 3))


def test_shapes_sharing_an_edge_intersect() raises -> None:
    # The left one's bounds round to end just short of 92.8.
    var left = Shape(Polygon((71.9, 0), (92.8, 0), (92.8, 9), (71.9, 9)))
    var right = Polygon((92.8, 0), (165.8, 0), (165.8, 9), (92.8, 9))
    assert_true(left.intersects(Shape(right)))
    assert_true(Shape(right).intersects(left))
    assert_true(left.intersects(right))
    assert_false(left.intersects(right.move_by(Vector(0.001, 0))))


def test_a_rounded_polygon_with_a_vertex_partway_along_an_edge() raises -> None:
    var plain = Polygon(
        (0, 0), (100, 0), (100, 100), (0, 100), corner_radius=10
    )
    var extra = Polygon(
        (0, 0), (50, 0), (100, 0), (100, 100), (0, 100), corner_radius=10
    )
    assert_almost_equal(Shape(extra).area(), Shape(plain).area(), atol=1e-6)


def _tile(x: Float64, y: Float64, size: Float64) -> Rectangle:
    return Rectangle((x, y), size, size)


def test_a_shape_with_no_outlines_is_empty() raises -> None:
    assert_true(Shape().is_empty())
    assert_true(Shape(_tile(0, 0, 2)).clip(_tile(9, 0, 2)).is_empty())
    assert_false(Shape(_tile(0, 0, 2)).is_empty())
    # It covers no room, but it has a point.
    assert_false(Path((0, 0)).close().is_empty())


def test_a_shapes_outlines_are_the_paths_it_was_built_of() raises -> None:
    var tab = (
        Path((-50, 0))
        .line_to((50, 0))
        .bezier_to((50, 90), (-50, 90), (-50, 40))
    )
    var hole = Path((-10, 5), (10, 5), (0, 20))
    var shape = Shape(tab, fill_rule=FillRule.NONZERO).add(hole)
    var outlines = shape.outlines()
    assert_equal(len(outlines), 2)
    assert_equal(outlines[0], tab)
    assert_equal(outlines[1], hole)
    assert_equal(len(Shape().outlines()), 0)


def test_a_shapes_outlines_build_it_again() raises -> None:
    var ring = Shape(Circle((0, 0), 80)).add(
        Rectangle((0, 0), 40, 40, corner_radius=5)
    )
    var again = Shape(fill_rule=ring.fill_rule())
    for outline in ring.outlines():
        again = again.add(outline)
    assert_equal(again, ring)


def test_a_shapes_pieces_are_apart_each_with_its_holes() raises -> None:
    # A frame with an island in its hole, the island with a hole of its own,
    # and a tile beside them all.
    var shape = (
        Shape(_tile(0, 0, 10))
        .add(_tile(0, 0, 8))
        .add(_tile(0, 0, 6))
        .add(_tile(0, 0, 2))
        .add(_tile(20, 0, 3))
    )
    var pieces = shape.pieces()
    assert_equal(len(pieces), 3)
    var areas = [piece.area() for piece in pieces]
    sort(areas)
    assert_almost_equal(areas[0], 9.0, atol=1e-6)
    assert_almost_equal(areas[1], 32.0, atol=1e-6)
    assert_almost_equal(areas[2], 36.0, atol=1e-6)
    for p in [Point(0, 4.5), Point(0, 2), Point(20, 0)]:
        var holding = 0
        for piece in pieces:
            holding += 1 if piece.contains(p) else 0
        assert_equal(holding, 1)
    for piece in pieces:
        assert_false(piece.contains((0, 0)))
        assert_false(piece.contains((0, 3.5)))


def test_a_shapes_pieces_join_where_it_overlaps_itself() raises -> None:
    var both = Shape(_tile(0, 0, 4), fill_rule=FillRule.NONZERO).add(
        _tile(2, 0, 4)
    )
    assert_equal(len(both.pieces()), 1)
    assert_almost_equal(both.pieces()[0].area(), 24.0, atol=1e-6)
    # Under the even-odd rule their overlap is a gap between two pieces.
    assert_equal(len(both.with(fill_rule=FillRule.EVEN_ODD).pieces()), 2)


def test_shapes_touching_at_a_corner_are_separate_pieces() raises -> None:
    var shape = Shape(_tile(0, 0, 2)).add(_tile(2, 2, 2))
    assert_equal(len(shape.pieces()), 2)


def test_a_shape_covering_no_room_has_no_pieces() raises -> None:
    assert_equal(len(Shape().pieces()), 0)
    assert_equal(len(Path((0, 0), (5, 5)).close().pieces()), 0)


def test_a_shapes_pieces_keep_its_curves() raises -> None:
    var piece = Shape(Circle((0, 0), 50)).pieces()[0].copy()
    # Eight curves, rather than the many lines its tests follow.
    assert_equal(len(piece.outlines()[0].to_beziers()), 8)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
