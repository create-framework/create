"""`Shape`, the kind of `Geometry` with an inside."""

from .geometry import Geometry
from create.math import Number, Point


trait Shape(Geometry):
    """Geometry with an inside: `Rectangle`, `Circle`, `Ellipse`, `Capsule`,
    `Triangle`, `Sector` and `Polygon`: what `overlaps` and `contains`
    take, and what `canvas.clip` takes. A curve has no inside, so it is
    not one."""

    def center(self) -> Point:
        """Its centre: where `move_to` puts `position` for a shape without
        a `position` of its own."""
        ...

    def area(self) -> Float64:
        """How much room it covers, in square units, its rounded corners
        taken into account."""
        ...

    def contains(self, p: Point) -> Bool:
        """Whether `p` is inside, its boundary included."""
        ...

    def overlaps[S: Shape](self, other: S) -> Bool:
        """Whether this and `other`, any shape, share any point, their
        boundaries included."""
        ...

    def move_to(self, position: Point) -> Self:
        """The shape moved so its `position` (or, without one, its
        `center()`) is at `position`; this one is unchanged."""
        return self.move_by(position - self.center())

    def rotate(self, angle: Number, *, about: Point) -> Self:
        """The shape turned by `angle` radians, counter-clockwise, about the
        point `about`; this one is unchanged. Every shape keeps its kind: a
        `Rectangle` or `Ellipse` adds to its `rotation`, a `Sector` to its
        `start_angle`, and the others turn their points."""
        ...

    def rotate(self, angle: Number) -> Self:
        """The shape turned by `angle` radians, counter-clockwise, about its
        own `center()`, so it turns in place; this one is unchanged."""
        return self.rotate(angle, about=self.center())

    def scale(self, factor: Number, *, about: Point) -> Self:
        """The shape scaled evenly by `factor` about the point `about`: its
        sizes, corner radius included, and its distance from `about`. A
        factor below 0 scales as 0, collapsing the shape onto `about`; this
        one is unchanged."""
        ...

    def scale(self, factor: Number) -> Self:
        """The shape scaled evenly by `factor` about its own `center()`, so
        it grows or shrinks in place; this one is unchanged."""
        return self.scale(factor, about=self.center())
