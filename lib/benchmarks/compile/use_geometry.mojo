"""Compile benchmark: the `geometry` package, used as programs use it.

Every shape and curve is built, moved, turned, and scaled, and tested against
the others: `intersects` and `contains` are generic, so a few
pairs of each are instantiated, as a game's collisions would. See
lib/scripts/benchmark_compile.py. Calls only need to compile, so the values make
no sense.
"""

from create import *


def exercise() raises:
    var origin = Point(0, 0)
    var rectangle = Rectangle((0, 0), 100, 50, corner_radius=8, rotation=0.2)
    var circle = Circle((10, 10), 20)
    var ellipse = Ellipse((5, 5), 40, 20, rotation=0.5)
    var capsule = Capsule((0, 0), (50, 0), 10)
    var triangle = Triangle((0, 0), (40, 0), (20, 30), corner_radius=2)
    var sector = Sector((0, 0), 30, 0, PI / 2, corner_radius=3)
    var polygon = Polygon((0, 0), (30, 0), (30, 30), (0, 30), corner_radius=4)
    var regular = Polygon.regular((0, 0), 20, 6)
    var star = Polygon.star((0, 0), 30, 12, 5)
    var line = Line((-40, 10), (40, -10))
    var arc = Arc((0, 0), 25, 0, PI)
    var bezier = Bezier((0, 0), (10, 30), (30, 30), (40, 0))
    var points: List[Point] = [(0, 0), (20, 20), (40, 0), (60, 20)]
    var spline = Spline(points.copy(), alpha=0.5, closed=False)
    var path = (
        Path((0, 0))
        .line_to((50, 0))
        .bezier_to((60, 10), (60, 40), (50, 50))
        .arc_to((25, 50), PI / 2)
        .lines_to(points)
        .close()
        .add(Circle((20, 20), 5))
    )
    var outline = Shape(star)

    # Moving, turning, and scaling.
    print(
        rectangle.move_by(Vector(1, 2)).move_to(origin).rotate(1, about=origin)
    )
    print(
        circle.scale(2, about=origin),
        ellipse.move_to((3, 3)),
        capsule.rotate(0.3, about=origin),
    )
    print(
        triangle.scale(0.5, about=origin),
        sector.move_by(Vector.UP),
        polygon.rotate(1, about=origin),
    )
    print(
        line.move_by(Vector.DOWN),
        arc.scale(2, about=origin),
        bezier.rotate(2, about=origin),
    )
    print(
        spline.move_by(Vector.ONE),
        path.move_by(Vector.RIGHT),
        outline.scale(2, about=origin),
    )

    # Measuring.
    print(
        rectangle.area(), rectangle.left(), rectangle.top(), rectangle.inset(4)
    )
    print(
        len(rectangle.rows(3, gap=2)),
        len(rectangle.columns(2)),
        circle.diameter(),
    )
    print(triangle.area(), sector.arc(), sector.end_angle(), path.area())
    print(regular.bounds(), star.center(), ellipse.closest_point(origin))
    print(
        line.length(),
        line.midpoint(),
        line.at(0.5),
        line.tangent(0.5),
        line.split(0.5)[0],
    )
    print(
        arc.at_distance(3),
        len(arc.to_points(tolerance=0.5)),
        len(bezier.to_beziers()),
        spline.length(),
    )

    # Collisions: shapes and curves meeting either way round, and contains.
    print(
        circle.intersects(rectangle),
        circle.intersects(circle),
        rectangle.intersects(polygon),
    )
    print(
        capsule.intersects(triangle),
        ellipse.intersects(sector),
        path.intersects(circle),
    )
    print(
        polygon.intersects(path),
        star.intersects(regular),
        triangle.intersects(ellipse),
    )
    print(
        rectangle.contains(origin),
        rectangle.contains(circle),
        circle.contains(rectangle),
    )
    print(
        polygon.contains(line), path.contains(triangle), sector.contains(bezier)
    )
    print(
        ellipse.contains(polygon), capsule.contains(path), outline.contains(arc)
    )
    print(
        line.intersects(circle),
        circle.intersects(line),
        line.intersects(path),
        arc.intersects(rectangle),
    )
    print(
        bezier.intersects(polygon),
        spline.intersects(line),
        arc.intersects(spline),
        polygon.intersects(bezier),
    )


def main() raises:
    exercise()
