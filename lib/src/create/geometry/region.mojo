"""`Region`, the kind of `Geometry` with an inside."""

from .geometry import Geometry
from create.math import Point


trait Region(Geometry):
    """Geometry with an inside: `Rectangle`, `Circle`, `Ellipse`, `Capsule`,
    `Triangle`, `Sector`, `Polygon`, and `Shape`: what `overlaps` and `contains`
    take, and what `canvas.clip` takes. A curve has no inside, so it is
    not one."""

    def area(self) -> Float64:
        """How much room it covers, in square units, its rounded corners
        taken into account."""
        ...

    def contains(self, p: Point) -> Bool:
        """Whether `p` is inside, its boundary included."""
        ...

    def overlaps[S: Region](self, other: S) -> Bool:
        """Whether this and `other`, any shape, share any point, their
        boundaries included."""
        ...
