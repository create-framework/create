"""`Region`, the kind of `Geometry` with an inside."""

from .curve import Curve
from .geometry import Geometry
from .shape import Shape
from ._combine import _Op, _combine
from ._cut import _cut
from ._overlap import _shapes_overlap
from create.math import Point


trait Region(Geometry):
    """Geometry with an inside: `Rectangle`, `Circle`, `Ellipse`, `Capsule`,
    `Triangle`, `Sector`, `Polygon`, and `Shape`: what can `contains` a point
    or another piece of geometry, and what `canvas.clip` takes. A curve has
    no inside, so it is not one.

    Any two combine into a new `Shape` with `merge`, `xor`, `subtract`,
    and `clip`, and any one is cut in two along a curve with `cut`."""

    def area(self) -> Float64:
        """How much room it covers, in square units, its rounded corners
        taken into account."""
        ...

    def contains(self, p: Point) -> Bool:
        """Whether `p` is inside, its boundary included."""
        ...

    def contains[G: Geometry](self, other: G) -> Bool:
        """Whether the whole of `other`, any shape or curve, lies inside, its
        boundary included. Rounded corners count, on both."""
        ...

    def intersects[G: Geometry](self, other: G) -> Bool:
        """Whether this and `other`, any shape or curve, share any point: a
        shape's inside and its boundary both count, so touching is enough,
        but a `Shape`'s hole is outside it. Symmetric:
        `other.intersects(self)` gives the same answer."""
        comptime if conforms_to(G, Region):
            return _shapes_overlap(self, other)
        else:
            return other.intersects(self)

    def intersects(self, p: Point) -> Bool:
        """Whether `p` is inside, its boundary included, as `contains`
        tells."""
        return self.contains(p)

    def merge[S: Region](self, other: S) -> Shape:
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

        The result keeps the curves: each curved edge is the part of the
        curve it came from. A corner where two edges cross is found on the
        curves flattened, as a `Shape`'s tests follow them, so it lies
        within a ten-thousandth of the curve's own size of the crossing."""
        return _combine(self, other, _Op.MERGE)

    def xor[S: Region](self, other: S) -> Shape:
        """A new shape of the parts that only one of this and `other`, any
        shape, covers: a point is inside when it is inside one of them but
        not both. The name is short for "exclusive or". Two overlapping
        circles become two crescents, and where one shape lies inside the
        other, the result is a ring with a hole the shape of the inner one.
        Neither shape is changed.

        ```mojo
        var crescents = Circle((-30, 0), 60).xor(Circle((30, 0), 60))
        ```

        The result keeps the curves: each curved edge is the part of the
        curve it came from. A corner where two edges cross is found on the
        curves flattened, as a `Shape`'s tests follow them, so it lies
        within a ten-thousandth of the curve's own size of the crossing."""
        return _combine(self, other, _Op.XOR)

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

    def cut[C: Curve](self, curve: C) -> Tuple[Shape, Shape]:
        """Two new shapes, this one cut in two along `curve`, any curve, a
        `Path` included: the part on the curve's left and the part on its
        right, as you travel from its start to its end. The cut edges
        follow the curve, so a cut along an arc leaves arcs. Neither the
        shape nor the curve is changed.

        ```mojo
        var halves = Circle((0, 0), 50).cut(Line((-80, -20), (80, 20)))
        var top = halves[0].move_by(Vector(0, 4))
        var bottom = halves[1].move_by(Vector(0, -4))
        ```

        Where the curve crosses the shape more than once, each side may
        come apart into several pieces, which stay outlines of the one
        shape: a wave across a rectangle leaves pieces on both sides. The
        curve cuts only as far as it reaches: a piece it doesn't cut off,
        because the curve misses it or ends inside it, goes whole to the
        side of the curve its centre is on, leaving the other shape empty
        if nothing else is cut. A hole the curve misses stays in its piece.

        The result keeps the curves: each curved edge is the part of the
        curve it came from. A corner where the curve crosses an edge is
        found on both flattened, as a `Shape`'s tests follow them, so it
        lies within a ten-thousandth of the curve's own size of the
        crossing."""
        return _cut(self, curve)
