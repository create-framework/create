from std.math import acos, sqrt
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.geometry import (
    Capsule,
    Circle,
    Ellipse,
    FillRule,
    Path,
    Polygon,
    Rectangle,
    Region,
    Sector,
    Shape,
    Triangle,
)
from create.geometry._combine import _Flat, _Pieces, _find_cuts, _split
from create.math import PI, Point, Random, Vector


def _square(x: Float64, y: Float64, size: Float64 = 100) -> Rectangle:
    """A `size`-wide square centred on `(x, y)`."""
    return Rectangle((x, y), size, size)


def _signed_areas(shape: Shape) -> List[Float64]:
    """Each outline's area, positive counter-clockwise."""
    var areas = List[Float64]()
    for outline in shape._outlines:
        var points: List[Point] = [outline.start]
        for segment in outline.segments:
            points.append(segment.curve.end)
        var twice = 0.0
        for i in range(len(points)):
            var a = points[i]
            var b = points[(i + 1) % len(points)]
            twice += a.x * b.y - b.x * a.y
        areas.append(twice / 2.0)
    return areas^


def _corner_count(shape: Shape) -> Int:
    var count = 0
    for outline in shape._outlines:
        count += len(outline.segments) + 1
    return count


def _lens(radius: Float64, distance: Float64) -> Float64:
    """The area two circles of `radius`, `distance` apart, share."""
    var r = radius
    var d = distance
    return 2 * r * r * acos(d / (2 * r)) - d / 2 * sqrt(4 * r * r - d * d)


def _pentagram() -> Polygon:
    var points = List[Point]()
    for i in range(5):
        points.append(
            Point(0, 0)
            + Vector.from_angle(PI / 2 + Float64(i) * 4 * PI / 5, 100)
        )
    return Polygon(points^)


# merge


def test_merge_covers_two_overlapping_squares() raises -> None:
    var merged = _square(0, 0).merge(_square(50, 50))
    assert_equal(merged.area(), 17500.0)
    assert_equal(len(merged._outlines), 1)
    assert_equal(_corner_count(merged), 8)
    assert_true(merged.contains(Point(25, 25)))
    assert_true(merged.contains(Point(-40, -40)))
    assert_true(merged.contains(Point(90, 90)))
    assert_false(merged.contains(Point(-40, 90)))


def test_merge_keeps_shapes_apart_as_separate_outlines() raises -> None:
    var merged = _square(0, 0).merge(_square(300, 0))
    assert_equal(merged.area(), 20000.0)
    assert_equal(len(merged._outlines), 2)
    assert_false(merged.contains(Point(150, 0)))


def test_merge_of_a_shape_inside_another_is_the_outer_one() raises -> None:
    var merged = _square(0, 0).merge(_square(0, 0, 40))
    assert_equal(merged.area(), 10000.0)
    assert_equal(len(merged._outlines), 1)
    assert_equal(_corner_count(merged), 4)


def test_merge_joins_squares_sharing_an_edge_without_a_seam() raises -> None:
    var merged = _square(0, 0).merge(_square(100, 0))
    assert_equal(merged.area(), 20000.0)
    assert_equal(len(merged._outlines), 1)
    assert_equal(_corner_count(merged), 4)
    assert_equal(merged.bounds(), Rectangle((50, 0), 200, 100))


def test_merge_of_squares_touching_at_a_corner_keeps_two_loops() raises -> None:
    var merged = _square(0, 0).merge(_square(100, 100))
    assert_equal(merged.area(), 20000.0)
    assert_equal(len(merged._outlines), 2)


def test_merge_of_a_shape_with_itself_is_the_shape() raises -> None:
    var square = _square(10, 20)
    var merged = square.merge(square)
    assert_equal(merged.area(), 10000.0)
    assert_equal(_corner_count(merged), 4)
    var circle = Circle((0, 0), 50)
    assert_almost_equal(
        circle.merge(circle).area(), Shape(circle).area(), rtol=1e-9
    )


def test_merge_of_two_circles_covers_both_less_their_lens() raises -> None:
    var merged = Circle((0, 0), 100).merge(Circle((100, 0), 100))
    var expected = 2 * PI * 100 * 100 - _lens(100, 100)
    assert_almost_equal(merged.area(), expected, rtol=1e-3)
    assert_equal(len(merged._outlines), 1)
    assert_true(merged.contains(Point(50, 0)))
    assert_true(merged.contains(Point(-90, 0)))
    assert_true(merged.contains(Point(190, 0)))


def test_merge_of_small_circles_far_from_the_origin_keeps_their_shape() raises -> (
    None
):
    var far = 1e9
    var merged = Circle((far, far), 1).merge(Circle((far + 1, far), 1))
    var expected = 2 * PI - _lens(1, 1)
    # Moved back to the origin, where its area can be measured exactly.
    var near = merged.move_by(Vector(-far, -far))
    assert_almost_equal(near.area(), expected, rtol=1e-3)
    assert_equal(len(merged._outlines), 1)


def test_merge_fills_part_of_a_hole() raises -> None:
    var ring = Shape(_square(0, 0, 200)).add(_square(0, 0, 100))
    var merged = ring.merge(_square(50, 0, 100))
    assert_equal(merged.area(), 40000.0 - 10000.0 + 5000.0)
    assert_true(merged.contains(Point(25, 0)))
    assert_false(merged.contains(Point(-25, 0)))
    assert_true(merged.contains(Point(-75, 0)))


def test_merge_follows_each_shapes_fill_rule() raises -> None:
    var star = Shape(_pentagram(), fill_rule=FillRule.NONZERO)
    assert_true(star.merge(Shape()).contains(Point(0, 0)))
    var hollow = star.with(fill_rule=FillRule.EVEN_ODD)
    assert_false(hollow.merge(Shape()).contains(Point(0, 0)))
    assert_true(hollow.merge(Shape()).contains(Point(0, 80)))
    # A `Polygon` is filled by the nonzero rule, so its middle is kept.
    assert_true(_pentagram().merge(Shape()).contains(Point(0, 0)))


def test_merge_with_an_empty_shape_is_the_other() raises -> None:
    assert_equal(Shape().merge(_square(0, 0)).area(), 10000.0)
    assert_equal(_square(0, 0).merge(Shape()).area(), 10000.0)
    assert_equal(len(Shape().merge(Shape())._outlines), 0)


def test_merge_takes_every_region_on_either_side() raises -> None:
    var circle = Circle((0, 0), 50)
    var expected = Shape(circle).area()
    # Each is inside the circle, so the merge is the circle.
    assert_almost_equal(
        _square(0, 0, 40).merge(circle).area(), expected, rtol=1e-6
    )
    assert_almost_equal(
        circle.merge(Triangle((0, 20), (-20, -10), (20, -10))).area(),
        expected,
        rtol=1e-6,
    )
    assert_almost_equal(
        Ellipse((0, 0), 60, 40).merge(circle).area(), expected, rtol=1e-6
    )
    assert_almost_equal(
        Capsule((-20, 0), (20, 0), 10).merge(circle).area(),
        expected,
        rtol=1e-6,
    )
    assert_almost_equal(
        Sector((0, 0), 40, 0, PI).merge(circle).area(), expected, rtol=1e-6
    )
    assert_almost_equal(
        Polygon((0, 0), (30, 0), (0, 30)).merge(circle).area(),
        expected,
        rtol=1e-6,
    )


def _merged[R: Region, S: Region](r: R, s: S) -> Shape:
    return r.merge(s)


def test_merge_is_a_region_method() raises -> None:
    assert_equal(_merged(_square(0, 0), _square(50, 50)).area(), 17500.0)


def test_merge_gives_an_even_odd_shape_with_outer_loops_counter_clockwise() raises -> (
    None
):
    var merged = _square(0, 0).merge(_square(50, 50))
    assert_equal(merged.fill_rule(), FillRule.EVEN_ODD)
    assert_true(_signed_areas(merged)[0] > 0.0)
    var ring = Shape(_square(0, 0, 200)).add(_square(0, 0, 100)).merge(Shape())
    var areas = _signed_areas(ring)
    assert_equal(len(areas), 2)
    assert_equal(areas[0] * areas[1] < 0.0, True)
    assert_equal(ring.with(fill_rule=FillRule.NONZERO).area(), ring.area())


def test_merges_chain() raises -> None:
    var merged = _square(0, 0).merge(_square(100, 0)).merge(_square(200, 0))
    assert_equal(merged.area(), 30000.0)
    assert_equal(_corner_count(merged), 4)


def test_merge_keeps_the_curves() raises -> None:
    var merged = Circle((0, 0), 100).merge(Circle((100, 0), 100))
    var curves = 0
    for outline in merged._outlines:
        for segment in outline.segments:
            if not segment.straight:
                curves += 1
    # Each circle is four quarter arcs, two of them cut where they cross.
    assert_true(curves >= 8 and curves <= 12)
    # The corners lie where the circles cross, within the flattening.
    var corner = merged._outlines[0].start
    for outline in merged._outlines:
        for segment in outline.segments:
            var p = segment.curve.end
            if abs(p.x - 50) < 1:
                corner = p
    assert_almost_equal(corner.x, 50, atol=0.02)
    assert_almost_equal(abs(corner.y), sqrt(100.0 * 100 - 50 * 50), atol=0.02)


def test_merge_keeps_a_straight_edge_straight() raises -> None:
    var merged = _square(0, 0).merge(Circle((50, 0), 30))
    var straight = 0
    for outline in merged._outlines:
        for segment in outline.segments:
            if segment.straight:
                straight += 1
    # The sides of the square away from the circle stay straight lines.
    assert_true(straight >= 3)


# xor


def test_xor_cuts_out_what_two_squares_share() raises -> None:
    var merged = _square(0, 0).xor(_square(50, 50))
    assert_equal(merged.area(), 15000.0)
    assert_false(merged.contains(Point(25, 25)))
    assert_true(merged.contains(Point(-40, -40)))
    assert_true(merged.contains(Point(90, 90)))


def test_xor_of_a_shape_inside_another_is_a_ring() raises -> None:
    var merged = _square(0, 0).xor(_square(0, 0, 40))
    assert_equal(merged.area(), 10000.0 - 1600.0)
    assert_equal(len(merged._outlines), 2)
    assert_false(merged.contains(Point(0, 0)))
    assert_true(merged.contains(Point(40, 0)))


def test_xor_of_a_shape_with_itself_is_empty() raises -> None:
    var square = _square(0, 0)
    var merged = square.xor(square)
    assert_equal(len(merged._outlines), 0)
    assert_equal(merged.area(), 0.0)


def test_xor_keeps_shapes_that_share_nothing() raises -> None:
    var apart = _square(0, 0).xor(_square(300, 0))
    assert_equal(apart.area(), 20000.0)
    var side_by_side = _square(0, 0).xor(_square(100, 0))
    assert_equal(side_by_side.area(), 20000.0)
    assert_equal(_corner_count(side_by_side), 4)


def test_xor_of_two_circles_leaves_out_their_lens() raises -> None:
    var merged = Circle((0, 0), 100).xor(Circle((100, 0), 100))
    var expected = 2 * PI * 100 * 100 - 2 * _lens(100, 100)
    assert_almost_equal(merged.area(), expected, rtol=1e-3)
    assert_false(merged.contains(Point(50, 0)))


# subtract


def test_subtract_cuts_a_corner_off_a_square() raises -> None:
    var cut = _square(0, 0).subtract(_square(50, 50))
    assert_equal(cut.area(), 7500.0)
    assert_equal(_corner_count(cut), 6)
    assert_false(cut.contains(Point(25, 25)))
    assert_true(cut.contains(Point(-40, -40)))
    assert_false(cut.contains(Point(90, 90)))


def test_subtract_of_a_shape_inside_leaves_a_hole() raises -> None:
    var cut = _square(0, 0).subtract(_square(0, 0, 40))
    assert_equal(cut.area(), 10000.0 - 1600.0)
    assert_equal(len(cut._outlines), 2)
    assert_false(cut.contains(Point(0, 0)))
    assert_true(cut.contains(Point(40, 0)))


def test_subtract_of_a_covering_shape_leaves_nothing() raises -> None:
    assert_equal(len(_square(0, 0, 40).subtract(_square(0, 0))._outlines), 0)
    var square = _square(0, 0)
    assert_equal(len(square.subtract(square)._outlines), 0)


def test_subtract_of_a_shape_apart_or_beside_changes_nothing() raises -> None:
    var apart = _square(0, 0).subtract(_square(300, 0))
    assert_equal(apart.area(), 10000.0)
    var beside = _square(0, 0).subtract(_square(100, 0))
    assert_equal(beside.area(), 10000.0)
    assert_equal(_corner_count(beside), 4)


def test_subtract_makes_a_crescent_from_two_circles() raises -> None:
    var moon = Circle((0, 0), 100).subtract(Circle((100, 0), 100))
    var expected = PI * 100 * 100 - _lens(100, 100)
    assert_almost_equal(moon.area(), expected, rtol=1e-3)
    assert_false(moon.contains(Point(50, 0)))
    assert_true(moon.contains(Point(-90, 0)))


def test_subtract_depends_on_the_order() raises -> None:
    var a = _square(0, 0)
    var b = _square(50, 0, 50)
    assert_equal(a.subtract(b).area(), 8750.0)
    assert_equal(b.subtract(a).area(), 1250.0)


# clip


def test_clip_keeps_what_two_squares_share() raises -> None:
    var clipped = _square(0, 0).clip(_square(50, 50))
    assert_equal(clipped.area(), 2500.0)
    assert_equal(_corner_count(clipped), 4)
    assert_equal(clipped.bounds(), Rectangle((25, 25), 50, 50))


def test_clip_of_shapes_apart_or_beside_is_empty() raises -> None:
    assert_equal(len(_square(0, 0).clip(_square(300, 0))._outlines), 0)
    assert_equal(len(_square(0, 0).clip(_square(100, 0))._outlines), 0)
    assert_equal(len(_square(0, 0).clip(_square(100, 100))._outlines), 0)


def test_clip_to_a_shape_inside_is_that_shape() raises -> None:
    var clipped = _square(0, 0).clip(_square(10, 0, 40))
    assert_equal(clipped.area(), 1600.0)
    assert_equal(clipped.bounds(), Rectangle((10, 0), 40, 40))
    var square = _square(0, 0)
    assert_equal(square.clip(square).area(), 10000.0)


def test_clip_of_two_circles_is_their_lens() raises -> None:
    var a = Circle((0, 0), 100)
    var b = Circle((100, 0), 100)
    assert_almost_equal(a.clip(b).area(), _lens(100, 100), rtol=1e-3)
    assert_almost_equal(a.clip(b).area(), b.clip(a).area(), rtol=1e-9)


def test_clip_keeps_a_hole() raises -> None:
    var ring = Shape(_square(0, 0, 200)).add(_square(0, 0, 100))
    var clipped = ring.clip(_square(0, 0, 160))
    assert_equal(clipped.area(), 160.0 * 160.0 - 10000.0)
    assert_false(clipped.contains(Point(0, 0)))
    assert_true(clipped.contains(Point(70, 0)))
    assert_false(clipped.contains(Point(90, 0)))


# The operations together


def test_the_operations_agree_on_random_shapes() raises -> None:
    # For any two shapes: merge = a + b - clip, xor = merge - clip,
    # and a = subtract + clip, each in area.
    var random = Random(246)
    for _ in range(40):
        var a = Polygon.regular(
            (random.float(-50, 50), random.float(-50, 50)),
            random.float(20, 150),
            random.int(3, 9),
            random.float(0, 6),
        )
        var b = Shape(
            Rectangle(
                (random.float(-80, 80), random.float(-80, 80)),
                random.float(10, 200),
                random.float(10, 200),
                rotation=random.float(0, 3),
            )
        ).add(Circle((random.float(-80, 80), random.float(-80, 80)), 30))
        var area_a = Shape(a).area()
        var area_b = b.area()
        var both = a.clip(b).area()
        var tolerance = 1e-6 * (area_a + area_b)
        assert_almost_equal(
            a.merge(b).area(), area_a + area_b - both, atol=tolerance
        )
        assert_almost_equal(
            a.xor(b).area(),
            area_a + area_b - 2 * both,
            atol=tolerance,
        )
        assert_almost_equal(a.subtract(b).area() + both, area_a, atol=tolerance)


def _assert_areas_agree(a: Polygon, b: Polygon) raises:
    """Every operation on `a` and `b` accounts for the whole of both."""
    var both = a.clip(b).area()
    assert_almost_equal(
        a.merge(b).area(), a.area() + b.area() - both, atol=1e-4
    )
    assert_almost_equal(a.subtract(b).area(), a.area() - both, atol=1e-4)
    assert_almost_equal(b.subtract(a).area(), b.area() - both, atol=1e-4)
    assert_almost_equal(
        a.xor(b).area(), a.area() + b.area() - 2 * both, atol=1e-4
    )


def test_an_edge_passing_almost_through_a_vertex_loses_no_area() raises -> None:
    # The second one's first edge passes within 1e-8 of the first's first
    # vertex.
    _assert_areas_agree(
        Polygon(
            (71.67562450741924, 3.6015912680483764),
            (-35.34397751973482, 7.634644872719288),
            (-32.356904777865275, -88.81173549340909),
            (74.5282936003554, -25.132934200519227),
        ),
        Polygon(
            (47.88994079220213, 1.6038806091638902),
            (206.63489612525552, 14.936542975318092),
            (203.05153789035978, 57.60169321454475),
            (43.37751164282705, 55.33098657560252),
        ),
    )
    var random = Random(7)
    for _ in range(300):
        var corners = List[Point]()
        for k in range(4):
            var angle = random.float(0, 1.4) + Float64(k) * PI / 2
            corners.append(Point(0, 0) + Vector.from_angle(angle, 60))
        var way = Vector.from_angle(random.float(0, 2 * PI))
        var across = Vector(-way.y, way.x)
        var near = corners[0] + across * random.float(-1e-8, 1e-8)
        var start = near - way * random.float(5, 150)
        var end = near + way * random.float(5, 150)
        _assert_areas_agree(
            Polygon(corners^),
            Polygon(start, end, end + across * 80, start + across * 30),
        )


def _sliver(mut random: Random, corners: Int) -> Polygon:
    """A polygon with every corner within 4e-8 of one sloped line."""
    var points = List[Point]()
    for _ in range(corners):
        var x = random.float(-100, 100)
        points.append(Point(x, x * 0.37 + random.float(-4e-8, 4e-8)))
    return Polygon(points^)


def test_edges_almost_on_one_line_are_not_split_twice_over() raises -> None:
    # Pieces lying on each other are merged after every split. Left apart,
    # each is cut again on its own, and there are soon thousands.
    var random = Random(1)
    var flat = _Flat.of(_sliver(random, 10))
    var grid = 1.0 / Float64(1 << 26)
    var edges = _Pieces(flat, len(flat.rings.points))
    var reach = grid
    var passes = 0
    while True:
        for i in range(1, len(edges.pieces)):
            assert_false(edges.pieces[i].same_place(edges.pieces[i - 1]))
        var cuts = _find_cuts(edges, grid, reach)
        if not cuts:
            break
        edges = _split(edges, cuts.value())
        reach = grid / 2.0
        passes += 1
    assert_true(passes > 1)


def test_slivers_almost_on_one_line_combine() raises -> None:
    var random = Random(1)
    for _ in range(5):
        _assert_areas_agree(_sliver(random, 8), _sliver(random, 8))


def test_pieces_lying_on_each_other_add_their_windings() raises -> None:
    # Twice round the first square and once back round the second: one
    # piece for each side, wound 2 by the first and -1 by the second.
    var flat = _Flat(even_odd=False)
    for turn in range(3):
        var corners: List[Point] = [(0, 0), (10, 0), (10, 10), (0, 10)]
        if turn == 2:
            corners.reverse()
        flat.begin_loop(corners[0])
        for k in range(1, 4):
            flat.append_point(corners[k], -1, 0.0, 1.0)
    var edges = _Pieces(flat, 8)
    assert_equal(len(edges.pieces), 4)
    for piece in edges.pieces:
        assert_equal(abs(piece.winding_a), 2)
        assert_equal(piece.winding_a, -2 * piece.winding_b)


def test_a_shape_with_a_point_out_of_reach_encloses_nothing() raises -> None:
    var good = _square(0, 0, 2)
    # The last two are finite, but the products of their distances are not.
    for far in [
        FloatLiteral.infinity,
        -FloatLiteral.infinity,
        FloatLiteral.nan,
        1e308,
        1e160,
    ]:
        var bad = Shape(Path((0, 0)).lines_to([(far, 0), (1, 1)]))
        assert_almost_equal(good.merge(bad).area(), 4.0)
        assert_almost_equal(bad.merge(good).area(), 4.0)
        assert_almost_equal(good.xor(bad).area(), 4.0)
        assert_almost_equal(good.subtract(bad).area(), 4.0)
        assert_equal(bad.subtract(good).area(), 0.0)
        assert_equal(good.clip(bad).area(), 0.0)
        assert_equal(bad.merge(bad).area(), 0.0)
        assert_almost_equal(good.merge(Circle((0, 0), far)).area(), 4.0)


def test_shapes_too_small_to_measure_combine_into_nothing() raises -> None:
    for size in [0.0, 5e-324, 1e-310, 1e-160]:
        var a = Shape(Path((0, 0)).lines_to([(size, 0), (size, size)]))
        var b = Shape(Path((0, 0)).lines_to([(size, 0), (0, size)]))
        assert_equal(a.xor(b).area(), 0.0)
        assert_almost_equal(a.merge(_square(0, 0, 2)).area(), 4.0)
    # A little larger, they combine as any others do.
    var tiny = Circle((1e-130, 0), 1e-130).merge(Circle((0, 0), 1e-130))
    assert_equal(len(tiny._outlines), 1)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
