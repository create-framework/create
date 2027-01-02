"""`Geometry`, the trait every shape and curve shares.

It describes the values and the tests between them, never how they are
drawn: `render` decides that, so collision code never sees a canvas.
"""

from ._crossings import _crossings
from ._separation import _separation
from .rectangle import Rectangle
from create.math import Number, Point
from create.math import Vector


trait Geometry(Copyable, Deinitable):
    """A piece of geometry: a `Region` or a `Curve`. What every one of them
    answers, whichever it is, and a plain value generic code can keep, copy,
    and drop. `contains`, which only a shape answers, is `Region`'s for a
    point, and a method of each shape for the rest."""

    def bounds(self) -> Rectangle:
        """The tightest axis-aligned rectangle around it."""
        ...

    def closest_point(self, p: Point) -> Point:
        """Its point nearest `p`: `p` itself inside a `Region`."""
        ...

    def distance(self, p: Point) -> Float64:
        """How far `p` is from it: from its `closest_point`, so 0 inside a
        `Region`. Infinite from one with no points, such as an empty `Shape`.

        ```mojo
        # In `update`, with a `door: Rectangle` and a `player: Point` field:
        var is_near = self.door.distance(self.player) < 200
        ```
        """
        return p.distance(self.closest_point(p))

    def intersects[G: Geometry](self, other: G) -> Bool:
        """Whether this and `other`, any shape or curve, share any point: a
        shape's inside and its boundary both count, so touching is enough,
        but a `Shape`'s hole is outside it. Symmetric:
        `other.intersects(self)` gives the same answer."""
        ...

    def intersects(self, p: Point) -> Bool:
        """Whether `p` is one of its points: on a curve, or inside a
        `Region`, its boundary included."""
        ...

    def intersection_points[G: Geometry](self, other: G) -> List[Point]:
        """Where its outline meets the outline of `other`, any shape or curve:
        each point where the two cross or touch, in order along this one. A
        curve is its own outline, so on a `Line` the first point is the one
        nearest its `start`.

        ```mojo
        # In `update`, with a `wall: Rectangle` field: a laser stopped by it.
        var beam = Line((-400, 0), app.input.mouse_position)
        var hits = beam.intersection_points(self.wall)
        canvas.line(beam.start, hits[0] if hits else beam.end)
        ```

        Empty where the outlines don't meet, even where one shape lies wholly
        inside the other, which `intersects` counts. Where the two run along
        each other, sharing part of an edge, the points are the two ends of what
        they share.

        The points are exact, to rounding, for lines, arcs, and the shapes made
        of them. A `Bezier`, `Spline`, `Path`, `Ellipse`, or `Shape` is followed
        as `intersects` follows it, so a point on one lies within a
        ten-thousandth of its size of the crossing."""
        return _crossings(self, other)

    def separation[G: Geometry](self, other: G) -> Vector:
        """The shortest move that takes this out of `other`, any shape or
        curve: moved by it, the two no longer overlap, only touch. Zero where
        they don't overlap.

        ```mojo
        # In `update`, with a `player: Circle` and a `wall: Rectangle` field: the
        # wall pushes the player out, and the player slides along it.
        self.player = self.player.move_by(self.player.separation(self.wall))
        ```

        It points straight out of the surface it pushes against, so
        `separation(...).normalize()` is the direction that surface faces. Where
        two ways out are as short, it is one of them. `other.separation(self)`
        is as long, and for one shortest way out, the opposite way. A hole counts
        as outside, so a shape may be moved into one it fits in.

        It is exact, to rounding, between any two of a `Circle`, `Capsule`,
        `Rectangle`, `Triangle`, and `Line`. Every other shape is followed as
        a `Shape`'s tests follow it, within a ten-thousandth of its size, so the
        two may be left overlapping by that much, and costs more the more corners
        it has."""
        return _separation(self, other)

    def center(self) -> Point:
        """Its anchor: the point `move_to` places, `position` for a value
        that has one. It turns and scales with the value, so the value turns
        in place about it. Each type says which point it is."""
        ...

    def move_by(self, delta: Vector) -> Self:
        """It moved by `delta`; this one is unchanged."""
        ...

    def move_to(self, position: Point) -> Self:
        """It moved so its `center()` is at `position`; this one is
        unchanged."""
        return self.move_by(position - self.center())

    def rotate(self, angle: Number, *, about: Point) -> Self:
        """It turned by `angle` radians, counter-clockwise, about the
        point `about`; this one is unchanged. Every shape and curve keeps its
        kind: a `Rectangle` or `Ellipse` adds to its `rotation`, a `Sector`
        or `Arc` to its `start_angle`, and the others turn their points."""
        ...

    def rotate(self, angle: Number) -> Self:
        """It turned by `angle` radians, counter-clockwise, about its
        own `center()`, so it turns in place; this one is unchanged."""
        return self.rotate(angle, about=self.center())

    def scale(self, factor: Number, *, about: Point) -> Self:
        """It scaled evenly by `factor` about the point `about`: its
        sizes, corner radius included, and its distance from `about`. A
        factor below 0 scales as 0, collapsing it onto `about`; this
        one is unchanged."""
        ...

    def scale(self, factor: Number) -> Self:
        """It scaled evenly by `factor` about its own `center()`, so
        it grows or shrinks in place; this one is unchanged."""
        return self.scale(factor, about=self.center())
