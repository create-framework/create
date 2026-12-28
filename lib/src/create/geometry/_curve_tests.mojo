from create.math import Point
from .arc import Arc
from .bezier import Bezier
from .capsule import Capsule
from .circle import Circle
from .curve import Curve
from .ellipse import Ellipse
from .geometry import Geometry
from .line import Line
from .path import Path
from .polygon import Polygon
from .rectangle import Rectangle
from .sector import Sector
from .shape import Shape
from .spline import Spline
from .triangle import Triangle


trait _CurveTests(Curve):
    """A curve with a test of its own against each kind of geometry: every
    curve in the package. The `intersects` that takes any geometry picks
    among them, so generic code, and a shape handed a curve, reach the same
    test that a call on the curve does."""

    def intersects(self, l: Line) -> Bool:
        ...

    def intersects(self, a: Arc) -> Bool:
        ...

    def intersects(self, b: Bezier) -> Bool:
        ...

    def intersects(self, s: Spline) -> Bool:
        ...

    def intersects(self, p: Path) -> Bool:
        ...

    def intersects(self, r: Rectangle) -> Bool:
        ...

    def intersects(self, c: Circle) -> Bool:
        ...

    def intersects(self, e: Ellipse) -> Bool:
        ...

    def intersects(self, c: Capsule) -> Bool:
        ...

    def intersects(self, t: Triangle) -> Bool:
        ...

    def intersects(self, s: Sector) -> Bool:
        ...

    def intersects(self, p: Polygon) -> Bool:
        ...

    def intersects(self, p: Shape) -> Bool:
        ...

    def intersects[G: Geometry](self, other: G) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        comptime if G == Line:
            return self.intersects(rebind[Line](other))
        elif G == Arc:
            return self.intersects(rebind[Arc](other))
        elif G == Bezier:
            return self.intersects(rebind[Bezier](other))
        elif G == Spline:
            return self.intersects(rebind[Spline](other))
        elif G == Path:
            return self.intersects(rebind[Path](other))
        elif G == Rectangle:
            return self.intersects(rebind[Rectangle](other))
        elif G == Circle:
            return self.intersects(rebind[Circle](other))
        elif G == Ellipse:
            return self.intersects(rebind[Ellipse](other))
        elif G == Capsule:
            return self.intersects(rebind[Capsule](other))
        elif G == Triangle:
            return self.intersects(rebind[Triangle](other))
        elif G == Sector:
            return self.intersects(rebind[Sector](other))
        elif G == Polygon:
            return self.intersects(rebind[Polygon](other))
        else:
            return self.intersects(rebind[Shape](other))
