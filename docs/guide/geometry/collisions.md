# Collisions

A game needs to know when things touch: when the player reaches a coin, when a ball hits a wall,
when a laser crosses an enemy. Create's shapes answer this with tests that say yes or no. This page
explains the two tests and how exact they are, and then how to find where two outlines meet, push
overlapping shapes apart, and measure a distance.

## The two tests

Two tests answer whether shapes touch. A circle following the mouse turns red against the wall and
orange on the laser:

```mojo
from create import *


struct Collisions(Program):
    var wall: Rectangle
    var laser: Line

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.wall = Rectangle((200, 0), 40, 300)
        self.laser = Line((-400, 100), (400, 100))

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.background(Color.WHITE)
        canvas.fill(Color.GRAY)
        canvas.draw(self.wall)
        canvas.stroke(Color.BLUE, 4)
        canvas.draw(self.laser)

        var player = Circle(app.input.mouse_position, 30)
        canvas.stroke(Color.BLACK, 1)
        if player.intersects(self.wall):  # two shapes touch
            canvas.fill(Color.RED)
        elif player.intersects(self.laser):  # a shape touches a curve
            canvas.fill(Color.ORANGE)
        else:
            canvas.fill(Color.GREEN)
        canvas.draw(player)

        if self.wall.contains(app.input.mouse_position):  # a point is inside a shape
            app.window.set_cursor(Cursor.HAND)
        else:
            app.window.set_cursor(Cursor.ARROW)


def main() raises:
    run[Collisions]("Collisions")
```

- **`a.intersects(b)`** asks whether `a` and `b` share any point. Each can be any shape
  (`Rectangle`, `Circle`, `Ellipse`, `Capsule`, `Triangle`, `Sector`, `Polygon`, `Shape`) or any
  curve (`Line`, `Arc`, `Bezier`, `Spline`, `Path`), and `b` can be a `Point` too. Touching counts,
  and so does one lying wholly inside the other, except in a `Shape`'s hole, which is outside the
  `Shape`. It works both ways round: `a.intersects(b)` and `b.intersects(a)` always agree.
- **`shape.contains(x)`** asks whether `x`, which can be a point, shape, or curve, lies wholly
  inside the shape. It works one way only: a big circle can contain a small one, but not the other
  way round. A curve has no inside, so it has no `contains`.

Both tests take a shape's rounded corners into account.

**How exact are they?** Tests involving a `Line` or an `Arc` are exact. A `Bezier`, `Spline`, or
`Path` is tested as a chain of very short straight lines that follow it to within a ten-thousandth
of its size. So a crossing is always found. Whether a curve just grazes a shape or just misses it is
decided only to within that distance, which is far finer than anything visible. A shape's `contains`
treats an `Arc`, `Bezier`, `Spline`, or `Path` inside it the same way, and a
[`Shape`](shapes.md#shape)'s curves are followed alike in every test it takes part in.

A point counts as on a curve when it lies within a billionth of the curve's size of it, for every
curve alike. A point worked out along a curve, such as `line.at(0.3)`, is rounded to the nearest
number a computer can hold, which is often just beside the curve, so an exact test would miss it.

## Moving shapes

The shapes are plain values, so a moving thing's collider is usually built fresh each frame, at the
thing's current position, as the player's circle is in the example above. To move a shape you keep
in a field, use `move_by(delta)`, which moves it by a vector, or `move_to(point)`, which puts its
centre on a point. To turn or scale it, use `rotate(angle)` or `scale(factor)` (see [Moving,
turning, and scaling](shapes.md#moving-turning-and-scaling)). Each returns the new shape, and every
test sees it as it is, so a spinning blade is tested against the player at its current angle:

```mojo
# In `update`, with a `blade: Capsule` field, a `player: Circle` and a `hurt` method:
self.blade = self.blade.rotate(3 * app.time.delta)
if self.blade.intersects(player):
    self.hurt()
```

**Fast objects can skip through thin walls.** A ball moving 30 units a frame can be on one side of a
10-unit wall in one frame and past it in the next, without its circle ever touching the wall. A
[`Capsule`](shapes.md#capsule) from where the ball was last frame to where it is now, with the
ball's radius, covers every point the ball passed through. Testing the capsule instead of the circle
catches the hit:

```mojo
# In `update`, with `position`, `velocity` and `radius` fields:
var previous = self.position
self.position = self.position + self.velocity * app.time.delta
if Capsule(previous, self.position, self.radius).intersects(self.wall):
    self.position = previous  # stop where it was, before the wall
    self.velocity = Vector.ZERO
```

## Where two outlines meet

**`a.intersection_points(b)`** is the list of points where the outline of `a` meets the outline of
`b`, for any two shapes or curves: where a laser strikes a wall, or where two roads cross. They come
in order along `a`, so on a `Line` the first is the one nearest its start:

```mojo
# In `update`, with a `wall: Rectangle` field: a laser from the left, stopped by the wall.
var beam = Line((-400, 0), app.input.mouse_position)
var hits = beam.intersection_points(self.wall)
canvas.line(beam.start, hits[0] if hits else beam.end)
```

- **The list is empty when the outlines don't meet,** even when one shape lies wholly inside the
  other, which `intersects` counts as touching.
- **Two edges that run along each other** share a whole stretch rather than a point, so the list has
  the two ends of that stretch.
- The points are exact for a `Line`, an `Arc`, and the shapes made of straight edges and arcs. On an
  `Ellipse`, a `Shape`, or another curve, a point is within a ten-thousandth of that shape's size.

## Pushing shapes apart

Knowing that the player has walked into a wall is half the work; the other half is getting them out.
**`a.separation(b)`** is the shortest move that takes `a` out of `b`, as a `Vector`, and zero when
they don't overlap. Move `a` by it and the two only touch:

```mojo
# In `update`, with a `player: Circle`, a `velocity: Vector`, and a `walls: List[Rectangle]` field:
self.player = self.player.move_by(self.velocity * app.time.delta)
for wall in self.walls:
    self.player = self.player.move_by(self.player.separation(wall))
```

Only the part of the movement that went into the wall is undone, so a player pressed against a wall
at an angle slides along it. Two bodies that can both move share it: move one by half of
`a.separation(b)`, and the other by half of it the other way.

- **It points straight out of the surface,** so `a.separation(b).normalize()` is the direction the
  surface faces, which is what a ball needs to bounce off it.
- **It works between any two shapes or curves,** holes and notches included: a ball inside a ring's
  wall is pushed out to whichever side is nearer.
- **It is exact** between any two of a `Circle`, `Capsule`, `Rectangle`, `Triangle`, and `Line`. Any
  other shape is followed by short straight lines, so the two may be left overlapping by a
  ten-thousandth of its size.
- **It costs more the more corners the two have,** unless they are among the five it is exact for.
  For a large level, test smaller shapes one by one rather than one `Shape` of them all.

## Distances

The tests only say whether shapes touch. To know how far apart a point and a shape or curve are, use
`shape.distance(p)`, which is 0 when `p` is inside the shape:

```mojo
# In `update`, with a `door: Rectangle`, a `player: Point`, and an `is_open` field:
self.is_open = self.door.distance(self.player) < 200
```

That is useful for things that should react before they touch, such as a door that opens once the
player is within 200 units of it, or a magnet pulling coins towards the player.

`shape.closest_point(p)` says where: the point of the shape or curve nearest `p`, and `p` itself
when `p` is inside a shape. An empty `Shape`, or a `Polygon` with no vertices, has no points, so its
distance from anything is infinite.
