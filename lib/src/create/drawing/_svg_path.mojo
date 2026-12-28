"""Internal: SVG path data (a `<path>`'s `d`) and point lists (a
`<polyline>`'s or `<polygon>`'s `points`), read into `Path`s.

Everything here stays in the SVG's own coordinates, y pointing down: the
caller maps the result through the element's transform and into Create's.
"""

from std.math import acos, cos, sin, sqrt
from create.geometry import Arc, Bezier, Path, Shape
from create.geometry.fill_rule import FillRule
from create.geometry._outline import _Segment
from create.math import PI, TAU, Point, Transform, Vector
from ._svg_scan import _Scanner, _is_letter


struct _Subpath(Copyable, Movable):
    """One subpath of path data: the outline from a move to the next, and
    whether a `Z` closed it. Its fill always closes it; its stroke follows
    it open unless `closed`."""

    var path: Path
    var closed: Bool

    def __init__(out self, var path: Path, closed: Bool):
        self.path = path^
        self.closed = closed


def _filled(subpaths: List[_Subpath], fill_rule: FillRule) -> Shape:
    """Every subpath closed, as one shape filled by `fill_rule`."""
    var shape = Shape(fill_rule=fill_rule)
    for subpath in subpaths:
        # A move alone encloses nothing.
        if len(subpath.path._outline.segments) > 0:
            shape._add_geometry(subpath.path)
    return shape^


def _parse_points(text: String) raises -> List[Point]:
    """A `points` attribute's coordinates, as points. An odd number of
    coordinates raises."""
    var scanner = _Scanner(text, "points")
    scanner.skip_spaces()
    var points = List[Point]()
    while not scanner.at_end():
        var x = scanner.number()
        if scanner.at_end():
            raise scanner.fail("an x without its y")
        points.append(Point(x, scanner.number()))
    return points^


struct _PathBuilder(Movable):
    """The subpaths read so far, and the one being read."""

    var subpaths: List[_Subpath]
    var current: Optional[Path]
    var start: Point
    """Where the current subpath began, which a `Z` returns to."""
    var last_control: Optional[Point]
    """The last cubic's second control point, which `S` reflects."""
    var last_quadratic: Optional[Point]
    """The last quadratic's control point, which `T` reflects."""

    def __init__(out self):
        self.subpaths = []
        self.current = None
        self.start = Point(0.0, 0.0)
        self.last_control = None
        self.last_quadratic = None

    def at(self) -> Point:
        """The current point."""
        if self.current:
            return self.current.value()._outline.end()
        return self.start

    def finish(mut self, closed: Bool):
        """End the current subpath, if any."""
        if self.current:
            self.subpaths.append(_Subpath(self.current.take(), closed))
            self.current = None

    def move_to(mut self, p: Point):
        self.finish(False)
        self.start = p
        self.current = Path(p)

    def ensure(mut self):
        """A drawing command after a `Z` starts a new subpath where the last
        one began."""
        if not self.current:
            self.current = Path(self.start)

    def line_to(mut self, p: Point):
        self.ensure()
        self.current.value()._line_to(p)

    def curve_to(mut self, c1: Point, c2: Point, end: Point):
        self.ensure()
        var start = self.at()
        self.current.value()._outline.segments.append(
            _Segment(Bezier(start, c1, c2, end), False)
        )

    def close(mut self):
        if self.current:
            self.finish(True)

    def take(deinit self) -> List[_Subpath]:
        """The subpaths, once the last is finished."""
        return self.subpaths^


def _parse_path_data(d: String) raises -> List[_Subpath]:
    """Path data's subpaths, in order. Data that doesn't parse raises,
    naming where: SVG's rule of drawing up to the error isn't followed, so a
    broken file is found at once."""
    var scanner = _Scanner(d, "path data")
    var b = _PathBuilder()
    scanner.skip_spaces()
    var command = UInt8(0)
    var started = False
    while not scanner.at_end():
        var c = scanner.peek()
        if _is_letter(c):
            command = c
            scanner.position += 1
            scanner.skip_spaces()
        elif (command | 0x20) == UInt8(ord("z")):
            raise scanner.fail("expected a command after Z")
        if not started and (command | 0x20) != UInt8(ord("m")):
            raise scanner.fail("path data starts with a move, M or m")
        started = True
        var relative = command >= UInt8(ord("a"))
        var kind = command | 0x20
        var origin = b.at() if relative else Point(0.0, 0.0)
        var was_control = b.last_control
        var was_quadratic = b.last_quadratic
        b.last_control = None
        b.last_quadratic = None
        if kind == UInt8(ord("z")):
            b.close()
            continue
        if kind == UInt8(ord("m")):
            var p = _point(scanner, origin)
            b.move_to(p)
            # Numbers after a move's first pair are lines.
            command = UInt8(ord("l")) if relative else UInt8(ord("L"))
        elif kind == UInt8(ord("l")):
            b.line_to(_point(scanner, origin))
        elif kind == UInt8(ord("h")):
            var x = scanner.number()
            b.line_to(Point(x + origin.x, b.at().y))
        elif kind == UInt8(ord("v")):
            var y = scanner.number()
            b.line_to(Point(b.at().x, y + origin.y))
        elif kind == UInt8(ord("c")):
            var c1 = _point(scanner, origin)
            var c2 = _point(scanner, origin)
            var end = _point(scanner, origin)
            b.curve_to(c1, c2, end)
            b.last_control = c2
        elif kind == UInt8(ord("s")):
            var at = b.at()
            var c1 = at
            if was_control:
                c1 = at + (at - was_control.value())
            var c2 = _point(scanner, origin)
            var end = _point(scanner, origin)
            b.curve_to(c1, c2, end)
            b.last_control = c2
        elif kind == UInt8(ord("q")):
            var control = _point(scanner, origin)
            var end = _point(scanner, origin)
            _quadratic_to(b, control, end)
            b.last_quadratic = control
        elif kind == UInt8(ord("t")):
            var at = b.at()
            var control = at
            if was_quadratic:
                control = at + (at - was_quadratic.value())
            var end = _point(scanner, origin)
            _quadratic_to(b, control, end)
            b.last_quadratic = control
        elif kind == UInt8(ord("a")):
            var rx = scanner.number()
            var ry = scanner.number()
            var rotation = scanner.number()
            var large = scanner.flag()
            var sweep = scanner.flag()
            var end = _point(scanner, origin)
            _arc_to(b, rx, ry, rotation, large, sweep, end)
        else:
            raise scanner.fail(
                String("unknown command '", chr(Int(command)), "'")
            )
        if not scanner.at_end() and _is_letter(scanner.peek()):
            continue
        if not scanner.at_end() and not scanner.at_number():
            raise scanner.fail("expected a number or a command")
    b.finish(False)
    return b^.take()


def _point(mut scanner: _Scanner, origin: Point) raises -> Point:
    var x = scanner.number()
    var y = scanner.number()
    return Point(origin.x + x, origin.y + y)


def _quadratic_to(mut b: _PathBuilder, control: Point, end: Point):
    var start = b.at()
    b.curve_to(
        start + (control - start) * (2.0 / 3.0),
        end + (control - end) * (2.0 / 3.0),
        end,
    )


def _arc_to(
    mut b: _PathBuilder,
    rx_given: Float64,
    ry_given: Float64,
    rotation_degrees: Float64,
    large: Bool,
    sweep: Bool,
    end: Point,
):
    """An elliptical arc from the current point to `end`, as cubic
    Béziers: the endpoint form converted to the centre form, as SVG 1.1's
    implementation notes (F.6.5) describe, with radii too small to reach
    scaled up until they do (F.6.6)."""
    var start = b.at()
    if start == end:
        return  # an arc to where it starts is left out
    var rx = abs(rx_given)
    var ry = abs(ry_given)
    if rx == 0.0 or ry == 0.0:
        b.line_to(end)
        return
    var phi = rotation_degrees * PI / 180.0
    var cos_phi = cos(phi)
    var sin_phi = sin(phi)
    # Step 1: the start in the frame where the ellipse is upright, with the
    # chord's midpoint at the origin.
    var dx = (start.x - end.x) / 2.0
    var dy = (start.y - end.y) / 2.0
    var x1 = cos_phi * dx + sin_phi * dy
    var y1 = -sin_phi * dx + cos_phi * dy
    # Radii too small to reach `end` are scaled up evenly until they do.
    var reach = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
    if reach > 1.0:
        var s = sqrt(reach)
        rx *= s
        ry *= s
    # Step 2: the centre in that frame.
    var num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
    var den = rx * rx * y1 * y1 + ry * ry * x1 * x1
    var k = sqrt(max(num / den, 0.0))
    if large == sweep:
        k = -k
    var cx1 = k * rx * y1 / ry
    var cy1 = -k * ry * x1 / rx
    # Step 3: the centre in the SVG's frame.
    var center = Point(
        cos_phi * cx1 - sin_phi * cy1 + (start.x + end.x) / 2.0,
        sin_phi * cx1 + cos_phi * cy1 + (start.y + end.y) / 2.0,
    )
    # Step 4: the start angle and the sweep, on the unit circle the ellipse
    # is stretched from.
    var u = Vector((x1 - cx1) / rx, (y1 - cy1) / ry)
    var v = Vector((-x1 - cx1) / rx, (-y1 - cy1) / ry)
    var theta = _angle_between(Vector(1.0, 0.0), u)
    var delta = _angle_between(u, v)
    if not sweep and delta > 0.0:
        delta -= TAU
    elif sweep and delta < 0.0:
        delta += TAU
    # The unit arc, stretched by the radii, turned by `phi`, and moved to
    # the centre.
    var t = Transform(
        _xx=cos_phi * rx,
        _xy=-sin_phi * ry,
        _x0=center.x,
        _yx=sin_phi * rx,
        _yy=cos_phi * ry,
        _y0=center.y,
    )
    var curves = Arc(Point(0.0, 0.0), 1.0, theta, delta).to_beziers()
    for i in range(len(curves)):
        ref c = curves[i]
        # The ends exactly where they belong, which the trigonometry would
        # miss by a rounding error.
        var last = i == len(curves) - 1
        b.curve_to(
            t.apply(c.control1),
            t.apply(c.control2),
            end if last else t.apply(c.end),
        )


def _angle_between(u: Vector, v: Vector) -> Float64:
    """The angle that turns `u` onto `v`, from -π to π."""
    var dot = u.x * v.x + u.y * v.y
    var cross = u.x * v.y - u.y * v.x
    var length = sqrt((u.x * u.x + u.y * u.y) * (v.x * v.x + v.y * v.y))
    var angle = acos(min(max(dot / length, -1.0), 1.0))
    return -angle if cross < 0.0 else angle
