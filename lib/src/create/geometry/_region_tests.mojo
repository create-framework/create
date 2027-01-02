from .bezier import _curve_segments
from .capsule import Capsule
from .circle import Circle
from .curve import Curve
from .ellipse import Ellipse
from .geometry import Geometry
from .line import Line
from .polygon import Polygon
from .rectangle import Rectangle
from .region import Region
from .sector import Sector
from .shape import Shape
from .triangle import Triangle


trait _RegionTests(Region):
    """A region with a `contains` of its own for a `Line` and for each other
    region: the ones that aren't a `_Collider`, which takes any other in one
    test. The `contains` that takes any geometry picks among them, and
    follows a curve by its segments."""

    def contains(self, l: Line) -> Bool:
        ...

    def contains(self, r: Rectangle) -> Bool:
        ...

    def contains(self, c: Circle) -> Bool:
        ...

    def contains(self, e: Ellipse) -> Bool:
        ...

    def contains(self, c: Capsule) -> Bool:
        ...

    def contains(self, t: Triangle) -> Bool:
        ...

    def contains(self, s: Sector) -> Bool:
        ...

    def contains(self, p: Polygon) -> Bool:
        ...

    def contains(self, p: Shape) -> Bool:
        ...

    def contains[G: Geometry](self, other: G) -> Bool:
        """Whether the whole of `other`, any shape or curve, lies inside, its
        boundary included. Rounded corners count, on both. A curve (an `Arc`,
        `Bezier`, `Spline`, or `Path`) is followed as `intersects` follows it,
        every segment of it flattened to within 1e-4 of its size, so a curve
        grazing the edge from inside is decided only that closely."""
        comptime if G == Line:
            return self.contains(rebind[Line](other))
        elif conforms_to(G, Curve):
            for segment in _curve_segments(other):
                if not self.contains(segment):
                    return False
            return True
        elif G == Rectangle:
            return self.contains(rebind[Rectangle](other))
        elif G == Circle:
            return self.contains(rebind[Circle](other))
        elif G == Ellipse:
            return self.contains(rebind[Ellipse](other))
        elif G == Capsule:
            return self.contains(rebind[Capsule](other))
        elif G == Triangle:
            return self.contains(rebind[Triangle](other))
        elif G == Sector:
            return self.contains(rebind[Sector](other))
        elif G == Polygon:
            return self.contains(rebind[Polygon](other))
        else:
            return self.contains(rebind[Shape](other))
