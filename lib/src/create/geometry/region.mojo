"""`Region`, the kind of `Geometry` with an inside."""

from .geometry import Geometry
from .shape import Shape
from ._combine import _Op, _combine
from create.math import Point


trait Region(Geometry):
    """Geometry with an inside: `Rectangle`, `Circle`, `Ellipse`, `Capsule`,
    `Triangle`, `Sector`, `Polygon`, and `Shape`: what `overlaps` and `contains`
    take, and what `canvas.clip` takes. A curve has no inside, so it is
    not one.

    Any two combine into a new `Shape` with `merge`, `subtract`, and
    `clip`."""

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

    def merge[S: Region](self, other: S, *, keep_overlap: Bool = True) -> Shape:
        """A new shape covering both this and `other`, any shape: every
        point inside either is inside it, and where they overlap they
        become one, with no seam between them. Shapes that don't touch
        stay apart, as separate outlines of the one shape. Neither shape
        is changed.

        ```mojo
        var keyhole = Circle((0, 40), 40).merge(
            Triangle((0, 40), (-40, -60), (40, -60))
        )
        ```

        With `keep_overlap=False`, the part they share is cut out: a point
        is inside only when it is inside one of them but not both. Where
        one lies inside the other, that leaves a hole the shape of the
        inner one.

        The result keeps the curves: each curved edge is the part of the
        curve it came from. A corner where two edges cross is found on the
        curves flattened, as a `Shape`'s tests follow them, so it lies
        within a ten-thousandth of the curve's own size of the crossing."""
        if keep_overlap:
            return _combine(self, other, _Op.MERGE)
        return _combine(self, other, _Op.MERGE_WITHOUT_OVERLAP)

    def subtract[S: Region](self, other: S) -> Shape:
        """A new shape of the part of this one outside `other`, any shape:
        `other` cut out of it. Where `other` lies wholly inside, it leaves
        a hole; where it covers this one, nothing is left. Neither shape is
        changed.

        ```mojo
        var moon = Circle((0, 0), 100).subtract(Circle((40, 20), 90))
        ```

        The result keeps the curves: each curved edge is the part of the
        curve it came from. A corner where two edges cross is found on the
        curves flattened, as a `Shape`'s tests follow them, so it lies
        within a ten-thousandth of the curve's own size of the crossing."""
        return _combine(self, other, _Op.SUBTRACT)

    def clip[S: Region](self, other: S) -> Shape:
        """A new shape of the part of this one inside `other`, any shape:
        what they share, which is what `canvas.clip(other)` would let
        through of this one when drawn. Shapes that don't overlap leave
        nothing. Neither shape is changed.

        ```mojo
        var seen = Circle((-60, 0), 100).clip(Circle((60, 0), 100))
        ```

        To keep the part outside `other` instead, as `canvas.clip` does
        with `invert`, use `subtract`.

        The result keeps the curves: each curved edge is the part of the
        curve it came from. A corner where two edges cross is found on the
        curves flattened, as a `Shape`'s tests follow them, so it lies
        within a ten-thousandth of the curve's own size of the crossing."""
        return _combine(self, other, _Op.CLIP)
