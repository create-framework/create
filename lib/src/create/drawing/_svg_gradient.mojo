"""Internal: an SVG gradient, and fitting it to a shape as a `Gradient`.

SVG places a gradient by points: a linear one runs from one point to
another, a radial one out from a centre to a radius. Create's `Gradient`
is placed by the shape's bounding box instead (see its docstring), so a
part keeps the SVG's description, and `_fitted` works out the `Gradient`
that paints the same colours over the part's box, again whenever the part
moves.

- **Linear: exact.** The SVG's parameter changes fastest along one
  direction, which becomes the `Gradient`'s `direction`. The box's two
  farthest corners along it are where Create puts 0 and 1, so the SVG's
  colours there become the end stops, and its stops between them are
  placed where they fall.
- **Radial: exact when the rings fit the box's proportions**, as they do
  for a gradient in the default `objectBoundingBox` units. Otherwise the
  rings take the box's proportions, sized to match the SVG's on average.
  Rings past the box's edge (beyond Create's last stop at 1) keep the
  colour at the edge.
- The focal point (`fx`, `fy`) and `spreadMethod` other than `pad` are not
  read.
"""

from std.math import sqrt
from create.color import Color
from create.geometry import Rectangle
from create.math import Point, Transform, Vector
from .gradient import Gradient, _color_at
from .gradient_stop import GradientStop


struct _SVGGradient(Copyable, Movable):
    """An SVG gradient as a part uses it: its stops, opacity folded in, and
    its geometry in its own space, with `to_world` taking that space to the
    drawing's coordinates."""

    var radial: Bool
    var stops: List[Tuple[Float64, Color]]
    var start: Point
    """Linear: where offset 0 lies. Radial: the centre."""
    var end: Point
    """Linear: where offset 1 lies."""
    var radius: Float64
    """Radial: the radius offset 1 lies at."""
    var to_world: Transform

    def __init__(
        out self,
        *,
        radial: Bool,
        var stops: List[Tuple[Float64, Color]],
        start: Point,
        end: Point,
        radius: Float64,
        to_world: Transform,
    ):
        self.radial = radial
        self.stops = stops^
        self.start = start
        self.end = end
        self.radius = radius
        self.to_world = to_world

    def color_at(self, s: Float64) -> Color:
        """The colour at offset `s`, the end colours carrying on past 0
        and 1, as SVG's `pad` does."""
        return _color_at(self.stops, min(max(s, 0.0), 1.0))

    def solid(self) -> Color:
        """The colour that stands in for it where a gradient can't go, such
        as a stroke: its middle."""
        return self.color_at(0.5)


def _single(color: Color) -> Gradient:
    return Gradient.linear([GradientStop(0, color), GradientStop(1, color)])


def _fitted(g: _SVGGradient, box: Rectangle) -> Gradient:
    """`g` as a `Gradient` over a shape whose bounding box is `box`, in
    the drawing's coordinates."""
    if g.radial:
        return _fitted_radial(g, box)
    return _fitted_linear(g, box)


def _fitted_linear(g: _SVGGradient, box: Rectangle) -> Gradient:
    var along = g.end - g.start
    var length_squared = along.x * along.x + along.y * along.y
    var t = g.to_world
    if length_squared == 0.0 or not t.is_invertible():
        # SVG paints a gradient of no length in its last colour.
        return _single(g.color_at(1.0))
    var inverse = t.inverse()
    # The offset's slope in the drawing's coordinates: the inverse's linear
    # part, transposed, applied to `along`.
    var slope = Vector(
        inverse._xx * along.x + inverse._yx * along.y,
        inverse._xy * along.x + inverse._yy * along.y,
    )
    var magnitude = slope.magnitude()
    var half = Vector(box.width / 2.0, box.height / 2.0)
    var center = box.center()
    if magnitude == 0.0:
        return _single(g.color_at(_offset(inverse, g.start, along, center)))
    var d = slope / magnitude
    var reach = half.x * abs(d.x) + half.y * abs(d.y)
    if reach == 0.0:
        return _single(g.color_at(_offset(inverse, g.start, along, center)))
    # Create's 0 and 1 lie at the box's farthest corners along `d`.
    var s0 = _offset(inverse, g.start, along, center - d * reach)
    var s1 = _offset(inverse, g.start, along, center + d * reach)
    var stops: List[GradientStop] = [GradientStop(0, g.color_at(s0))]
    for stop in g.stops:
        var position = (stop[0] - s0) / (s1 - s0)
        if position > 0.0 and position < 1.0:
            stops.append(GradientStop(position, stop[1]))
    stops.append(GradientStop(1, g.color_at(s1)))
    return Gradient.linear(stops, direction=d)


def _offset(
    inverse: Transform, start: Point, along: Vector, q: Point
) -> Float64:
    """A linear gradient's offset at `q`, in the drawing's coordinates:
    how far along `along` from `start` it lies, once mapped back by
    `inverse`."""
    var p = inverse.apply(q) - start
    return (p.x * along.x + p.y * along.y) / (
        along.x * along.x + along.y * along.y
    )


def _fitted_radial(g: _SVGGradient, box: Rectangle) -> Gradient:
    var t = g.to_world
    var center = t.apply(g.start)
    # The half extents of the circle of radius `radius` once mapped.
    var ex = g.radius * sqrt(t._xx * t._xx + t._xy * t._xy)
    var ey = g.radius * sqrt(t._yx * t._yx + t._yy * t._yy)
    var hx = box.width / 2.0
    var hy = box.height / 2.0
    if ex == 0.0 or ey == 0.0:
        return _single(g.color_at(1.0))
    if hx == 0.0 or hy == 0.0:
        return _single(g.color_at(0.0))
    var c = box.center()
    var at = Point((center.x - c.x) / hx, (center.y - c.y) / hy)
    # Create's parameter is `k` times the SVG's offset.
    var k = sqrt((ex / hx) * (ey / hy))
    var stops = List[GradientStop]()
    for stop in g.stops:
        var position = stop[0] * k
        if position >= 1.0:
            break
        stops.append(GradientStop(position, stop[1]))
    stops.append(GradientStop(1, g.color_at(1.0 / k)))
    return Gradient.radial(stops, center=at)
