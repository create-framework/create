"""Shapes and curves, the traits they share, and the collision tests: `intersects`,
between any two of them, and each shape's `contains`. Also `Anchor`, which
point of a box a position names. How they are drawn is `drawing`'s.
"""
from .rectangle import Rectangle
from .circle import Circle
from .ellipse import Ellipse
from .capsule import Capsule
from .line import Line
from .triangle import Triangle
from .arc import Arc
from .sector import Sector
from .polygon import Polygon
from .path import Path
from .shape import Shape
from .fill_rule import FillRule
from .bezier import Bezier
from .spline import Spline
from .curve import Curve
from .geometry import Geometry
from .region import Region
from .anchor import Anchor
