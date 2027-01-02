from std.testing import (
    TestSuite,
    assert_equal,
    assert_true,
    assert_false,
    assert_almost_equal,
)
from create.geometry import (
    Arc,
    Bezier,
    Capsule,
    Circle,
    Ellipse,
    Line,
    Polygon,
    Path,
    Rectangle,
    Shape,
    Spline,
    Triangle,
)
from create.math import PI, Point, Vector


def _assert_point_near(p: Point, q: Point, tol: Float64 = 1e-9) raises:
    assert_almost_equal(p.x, q.x, atol=tol)
    assert_almost_equal(p.y, q.y, atol=tol)


def _hook() -> Path:
    """A straight piece, then a half turn of an arc, then a Bézier."""
    return (
        Path((0, 0))
        .line_to((100, 0))
        .arc_to((100, 50), PI)
        .bezier_to((80, 100), (20, 100), (0, 100))
    )


def test_a_path_is_built_a_piece_at_a_time() raises -> None:
    var path = Path((0, 0)).line_to((10, 0))
    var longer = path.line_to((10, 10))
    assert_equal(len(path.to_beziers()), 1)  # left as it was
    assert_equal(len(longer.to_beziers()), 2)
    _assert_point_near(longer.at(1.0), Point(10, 10))


def test_a_path_prints_as_the_calls_that_build_it() raises -> None:
    var path = (
        Path((0, 0)).line_to((10, 0)).bezier_to((20, 0), (20, 10), (10, 10))
    )
    assert_equal(
        String(path),
        (
            "Path(Point(0.0, 0.0)).line_to(Point(10.0,"
            " 0.0)).bezier_to(Point(20.0, 0.0), Point(20.0, 10.0), Point(10.0,"
            " 10.0))"
        ),
    )
    var rebuilt = (
        Path(Point(0.0, 0.0))
        .line_to(Point(10.0, 0.0))
        .bezier_to(Point(20.0, 0.0), Point(20.0, 10.0), Point(10.0, 10.0))
    )
    assert_true(rebuilt == path)


def test_lines_to_matches_line_to_one_at_a_time() raises -> None:
    var one_at_a_time = Path((0, 0)).line_to((10, 0)).line_to((10, 10))
    var at_once = Path((0, 0)).lines_to([Point(10, 0), Point(10, 10)])
    assert_true(one_at_a_time == at_once)


def test_beziers_to_joins_a_gap_with_a_line() raises -> None:
    var curve = Bezier((10, 0), (10, 5), (5, 10), (0, 10))
    var curves = Path((0, 0)).beziers_to([curve]).to_beziers()
    assert_equal(len(curves), 2)
    assert_equal(curves[0].end, Point(10, 0))
    assert_true(curves[1] == curve)
    # No gap, no line.
    assert_equal(len(Path((10, 0)).beziers_to([curve]).to_beziers()), 1)


def test_a_quadratic_is_kept_as_its_cubic() raises -> None:
    var path = Path((0, 0)).quadratic_to((3, 3), (6, 0))
    var curve = path.to_beziers()[0]
    _assert_point_near(curve.control1, Point(2, 2))
    _assert_point_near(curve.control2, Point(4, 2))
    assert_equal(
        String(path),
        (
            "Path(Point(0.0, 0.0)).bezier_to(Point(2.0, 2.0), Point(4.0,"
            " 2.0), Point(6.0, 0.0))"
        ),
    )


def test_a_path_with_no_pieces_is_its_one_point() raises -> None:
    var path = Path((3, 4))
    _assert_point_near(path.at(0.5), Point(3, 4))
    _assert_point_near(path.at_distance(10), Point(3, 4))
    assert_equal(path.length(), 0.0)
    assert_equal(path.tangent(0.5), Vector(0, 0))
    assert_equal(len(path.to_points(tolerance=0.1)), 1)
    _assert_point_near(path.center(), Point(3, 4))
    _assert_point_near(path.closest_point((100, 100)), Point(3, 4))
    var b = path.bounds()
    assert_equal(b.position, Point(3, 4))
    assert_equal(b.width, 0.0)


def test_t_gives_each_piece_an_equal_share() raises -> None:
    var path = Path((0, 0)).line_to((10, 0)).line_to((10, 100))
    _assert_point_near(path.at(0.0), Point(0, 0))
    _assert_point_near(path.at(0.25), Point(5, 0))
    _assert_point_near(path.at(0.5), Point(10, 0))  # the joint
    _assert_point_near(path.at(0.75), Point(10, 50))
    _assert_point_near(path.at(1.0), Point(10, 100))
    _assert_point_near(path.at(2.0), Point(10, 100))  # clamped


def test_a_straight_piece_moves_at_an_even_speed() raises -> None:
    var path = Path((0, 0)).line_to((10, 0)).line_to((10, 100))
    # Each piece runs its own 0..1 in half the path's `t`.
    _assert_point_near(Point(path.tangent(0.1)), Point(20, 0))
    # A joint belongs to the piece that starts there.
    _assert_point_near(Point(path.tangent(0.5)), Point(0, 200))


def test_length_and_at_distance_follow_every_piece() raises -> None:
    var path = _hook()
    var arc = 50.0 * PI
    var curve = Bezier((100, 100), (80, 100), (20, 100), (0, 100))
    assert_almost_equal(path.length(), 100.0 + arc + curve.length(), rtol=1e-6)
    _assert_point_near(path.at_distance(50), Point(50, 0))
    _assert_point_near(path.at_distance(100 + arc / 2), Point(150, 50), 1e-3)
    _assert_point_near(path.at_distance(-5), Point(0, 0))
    _assert_point_near(path.at_distance(1e6), Point(0, 100))


def test_flatten_runs_from_end_to_end() raises -> None:
    var points = _hook().to_points(tolerance=0.1)
    assert_equal(points[0], Point(0, 0))
    assert_equal(points[1], Point(100, 0))  # a straight piece adds its end
    _assert_point_near(points[len(points) - 1], Point(0, 100))


def test_bounds_hug_the_curves() raises -> None:
    var b = _hook().bounds()
    # The arc bulges out to x = 150; the Bézier's controls at y = 100 don't
    # reach past its ends.
    _assert_point_near(b.position, Point(75, 50), 1e-6)
    assert_almost_equal(b.width, 150.0, atol=1e-6)
    assert_almost_equal(b.height, 100.0, atol=1e-6)


def test_closest_point_is_on_the_path() raises -> None:
    var path = _hook()
    _assert_point_near(path.closest_point((50, -20)), Point(50, 0))
    _assert_point_near(path.closest_point((200, 50)), Point(150, 50), 1e-6)


def test_the_center_of_a_straight_path_is_its_middle() raises -> None:
    var path = Path((0, 0)).line_to((10, 0)).line_to((20, 0))
    _assert_point_near(path.center(), Point(10, 0))


def test_moving_turning_and_scaling_a_path() raises -> None:
    var path = Path((0, 0)).line_to((10, 0))
    var moved = path.move_by(Vector(5, 5))
    _assert_point_near(moved.at(0.0), Point(5, 5))
    _assert_point_near(moved.at(1.0), Point(15, 5))
    var turned = path.rotate(PI / 2, about=Point(0, 0))
    _assert_point_near(turned.at(1.0), Point(0, 10))
    var scaled = path.scale(2, about=Point(0, 0))
    _assert_point_near(scaled.at(1.0), Point(20, 0))
    _assert_point_near(path.move_to((50, 50)).center(), Point(50, 50))


def test_a_curve_as_a_path() raises -> None:
    var line = Path(Line((0, 0), (10, 0)))
    assert_true(line == Path((0, 0)).line_to((10, 0)))
    var spline = Spline([(0.0, 0.0), (10.0, 10.0), (20.0, 0.0)])
    var path = Path(spline)
    assert_equal(len(path.to_beziers()), len(spline.to_beziers()))
    _assert_point_near(path.at(0.25), spline.at(0.25))
    var arc = Arc((0, 0), 10, 0, PI)
    _assert_point_near(Path(arc).at_distance(5 * PI), arc.at(0.5), 1e-4)
    var empty = Path(Spline(List[Point]()))
    _assert_point_near(empty.at(0.0), Point(0, 0))


def test_closing_a_path_gives_the_shape_it_outlines() raises -> None:
    var path = Path((0, 0)).line_to((10, 0)).line_to((10, 10))
    var shape = path.close()
    assert_true(shape == Shape(path))
    assert_true(shape.contains((8, 2)))
    assert_false(shape.contains((2, 8)))  # beyond the closing edge
    assert_almost_equal(shape.area(), 50.0, atol=1e-9)


def test_a_shape_adds_a_path_closed() raises -> None:
    var square = Path((-10, -10)).lines_to([(10, -10), (10, 10), (-10, 10)])
    var hole = Path((-5, -5)).lines_to([(5, -5), (5, 5), (-5, 5)])
    var ring = square.close().add(hole)
    assert_false(ring.contains((0, 0)))
    assert_true(ring.contains((8, 0)))


def test_a_region_contains_a_path() raises -> None:
    var path = Path((-5, 0)).line_to((5, 0)).arc_to((5, 2), PI)
    assert_true(Circle((0, 0), 20).contains(path))
    assert_false(Circle((0, 0), 5).contains(path))
    assert_true(Rectangle((0, 0), 30, 30).contains(path))


def test_a_region_contains_a_path_of_one_point_only_round_it() raises -> None:
    var far = Path((500, 500))
    assert_false(Circle((0, 0), 10).contains(far))
    assert_false(Rectangle((0, 0), 10, 10).contains(far))
    assert_false(Ellipse((0, 0), 20, 10).contains(far))
    assert_false(Polygon([(-5.0, -5.0), (5.0, -5.0), (0.0, 5.0)]).contains(far))
    assert_false(Shape(Circle((0, 0), 10)).contains(far))
    var near = Path((1, 1))
    assert_true(Circle((0, 0), 10).contains(near))
    assert_true(Shape(Circle((0, 0), 10)).contains(near))


def test_an_arc_of_negative_radius_is_its_centre_as_a_path() raises -> None:
    var arc = Arc((3, 4), -50, 0, PI)
    assert_true(Path(arc) == Path((3, 4)))


def _zigzag() -> Path:
    """Along the x axis from -50 to 0, then up to (0, 50)."""
    return Path((-50, 0)).line_to((0, 0)).line_to((0, 50))


def test_a_path_meets_a_region_it_crosses_or_touches() raises -> None:
    var path = _zigzag()
    assert_true(path.intersects(Circle((0, 25), 5)))  # crossing
    assert_true(path.intersects(Circle((10, 25), 10)))  # touching
    assert_false(path.intersects(Circle((20, 25), 10)))  # missing
    assert_true(path.intersects(Rectangle((-25, 0), 10, 10)))
    assert_false(path.intersects(Rectangle((-25, 20), 10, 10)))
    # Wholly inside a region counts: the inside is part of it.
    assert_true(path.intersects(Rectangle((0, 0), 200, 200)))
    assert_true(path.intersects(Capsule((-30, -10), (-30, 10), 2)))
    assert_true(path.intersects(Ellipse((0, 50), 10, 4)))
    assert_true(path.intersects(Triangle((-10, 40), (10, 40), (0, 60))))
    assert_true(path.intersects(Polygon([(-5, 45), (5, 45), (5, 55)])))
    # The edge a closed outline would have, from (0, 50) back to the
    # start, isn't there to meet.
    assert_false(path.intersects(Circle((-25, 25), 5)))


def test_a_path_inside_a_shape_s_hole_doesnt_meet_it() raises -> None:
    var ring = Shape(Circle((0, 0), 100)).add(Circle((0, 0), 60))
    var inside = Path((-10, 0)).line_to((10, 0))
    assert_false(inside.intersects(ring))
    assert_true(inside.move_by(Vector(80, 0)).intersects(ring))
    assert_true(Path((0, 0)).line_to((80, 0)).intersects(ring))


def test_a_path_and_a_curve_meet_both_ways_round() raises -> None:
    var path = _zigzag()
    var line = Line((-25, -10), (-25, 10))
    assert_true(path.intersects(line))
    assert_true(line.intersects(path))
    var arc = Arc((0, 25), 5, 0, PI)
    assert_true(path.intersects(arc))
    assert_true(arc.intersects(path))
    var curve = Bezier((-10, 30), (0, 40), (10, 30), (20, 40))
    assert_true(path.intersects(curve))
    assert_true(curve.intersects(path))
    var spline = Spline([(-40.0, 10.0), (-30.0, -10.0), (-20.0, 10.0)])
    assert_true(path.intersects(spline))
    assert_true(spline.intersects(path))
    var away = Line((50, 50), (60, 60))
    assert_false(path.intersects(away))
    assert_false(away.intersects(path))


def test_two_paths_meet_where_their_pieces_cross() raises -> None:
    var path = _zigzag()
    assert_true(path.intersects(Path((-10, 10)).line_to((10, 10))))
    assert_false(path.intersects(Path((10, 10)).line_to((20, 10))))


def test_a_path_with_no_pieces_meets_what_its_point_lies_in() raises -> None:
    var dot = Path((3, 4))
    assert_true(dot.intersects(Point(3, 4)))
    assert_false(dot.intersects(Point(4, 4)))
    assert_true(dot.intersects(Circle((0, 0), 10)))
    assert_false(dot.intersects(Circle((20, 0), 10)))
    assert_true(dot.intersects(Path((0, 4)).line_to((10, 4))))


def test_a_region_contains_a_path_only_whole() raises -> None:
    var path = _zigzag()
    assert_true(Circle((-10, 10), 60).contains(path))
    assert_false(Circle((-10, 10), 30).contains(path))
    var ring = Shape(Circle((0, 0), 200)).add(Circle((0, 0), 10))
    assert_false(ring.contains(path))  # it runs through the hole
    assert_true(ring.contains(path.move_by(Vector(-60, -60))))


def test_a_path_through_points_is_straight_lines_through_them() raises -> None:
    var built = Path((0.0, 0.0)).line_to((10.0, 0.0)).line_to((10.0, 5.0))
    assert_equal(Path((0.0, 0.0), (10.0, 0.0), (10.0, 5.0)), built)
    var points: List[Point] = [(0.0, 0.0), (10.0, 0.0), (10.0, 5.0)]
    assert_equal(Path(points), built)
    assert_equal(Path(points).close(), Shape(built))


def test_a_path_of_a_list_of_one_point_or_none_is_a_point() raises -> None:
    assert_equal(Path([Point(3.0, 4.0)]), Path((3.0, 4.0)))
    assert_equal(Path(List[Point]()), Path((0.0, 0.0)))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
