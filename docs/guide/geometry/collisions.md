# Collisions

A game needs to know when things touch: when the player reaches a coin, when a ball hits a wall,
when a laser crosses an enemy. Create's shapes answer this with tests that say yes or no. This page
explains the three tests, how exact they are and a few ways to use them.

## The three tests

Three tests answer whether shapes touch. A circle following the mouse turns red against the wall and
orange on the laser:

```mojo
from create import *


@fieldwise_init
struct Collisions(Program):
    var wall: Rectangle
    var laser: Line

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Collisions:
        return Collisions(
            Rectangle((200, 0), 40, 300), Line((-400, 100), (400, 100))
        )

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        canvas.fill(Color.GRAY)
        canvas.draw(self.wall)
        canvas.stroke(Color.BLUE, 4)
        canvas.draw(self.laser)

        var player = Circle(context.input.mouse_position, 30)
        canvas.stroke(Color.BLACK, 1)
        if player.overlaps(self.wall):  # two shapes touch
            canvas.fill(Color.RED)
        elif self.laser.intersects(player):  # a curve crosses a shape
            canvas.fill(Color.ORANGE)
        else:
            canvas.fill(Color.GREEN)
        canvas.draw(player)

        if self.wall.contains(context.input.mouse_position):  # a point is inside a shape
            context.window.set_cursor(Cursor.HAND)
        else:
            context.window.set_cursor(Cursor.ARROW)


def main() raises:
    run[Collisions]("Collisions")
```

- **`shape.overlaps(other)`** asks whether two shapes (`Rectangle`, `Circle`, `Ellipse`, `Capsule`,
  `Triangle`, `Sector`, `Polygon`, `Shape`) share any point. A shape wholly inside a `Shape`'s hole
  doesn't overlap the `Shape`. It works both ways round: `a.overlaps(b)` and `b.overlaps(a)` always
  agree.
- **`curve.intersects(x)`** asks whether a curve (`Line`, `Arc`, `Bezier`, `Spline`, `Path`) crosses
  or touches `x`, which can be any shape, curve or `Point`. It is a method of curves only, since
  crossing is all a curve can do: write `line.intersects(circle)`, not the other way round.
- **`shape.contains(x)`** asks whether `x`, which can be a point, shape or curve, lies wholly inside
  the shape. It works one way only: a big circle can contain a small one, but not the other way
  round.

A curve has no inside, so `overlaps` never takes a `Line`; use `intersects` instead. All three tests
take a shape's rounded corners into account.

**How exact are they?** Tests involving a `Line` or an `Arc` are exact. A `Bezier`, `Spline` or
`Path` is tested as a chain of very short straight lines that follow it to within a ten-thousandth
of its size. So a crossing is always found. Whether a curve just grazes a shape or just misses it is
decided only to within that distance, which is far finer than anything visible. A shape's `contains`
treats an `Arc`, `Bezier`, `Spline` or `Path` inside it the same way, and a
[`Shape`](shapes.md#shape)'s curves are followed alike in every test it takes part in.

## Moving shapes

The shapes are plain values, so a moving thing's collider is usually built fresh each frame, at the
thing's current position, as the player's circle is in the example above. To move a shape you keep
in a field, use `move_by(delta)`, which moves it by a vector, or `move_to(point)`, which puts its
centre on a point. To turn or scale it, use `rotate(angle)` or `scale(factor)` (see [Moving, turning
and scaling](shapes.md#moving-turning-and-scaling)). Each returns the new shape, and every test sees
it as it is, so a spinning blade is tested against the player at its current angle:

```mojo
# In `update`, with a `blade: Capsule` field, a `player: Circle` and a `hurt` method:
self.blade = self.blade.rotate(3 * context.time.delta)
if self.blade.overlaps(player):
    self.hurt()
```

**Fast objects can skip through thin walls.** A ball moving 30 units a frame can be on one side of a
10-unit wall in one frame and past it in the next, without its circle ever overlapping the wall. A
[`Capsule`](shapes.md#capsule) from where the ball was last frame to where it is now, with the
ball's radius, covers every point the ball passed through. Testing the capsule instead of the circle
catches the hit:

```mojo
# In `update`, with `position`, `velocity` and `radius` fields:
var previous = self.position
self.position = self.position + self.velocity * context.time.delta
if Capsule(previous, self.position, self.radius).overlaps(self.wall):
    self.position = previous  # stop where it was, before the wall
    self.velocity = Vector.ZERO
```

## Distances

The tests only say whether shapes touch. To know how far apart a point and a shape are, use
`closest_point`, which every shape has: `shape.closest_point(p)` is the point of the shape nearest
`p`, and `p` itself when `p` is inside a shape. So the distance is:

```mojo
# With a `point` and any `shape`:
var distance = point.distance(shape.closest_point(point))  # 0 inside the shape
```

That is useful for things that should react before they touch, such as a door that opens once the
player is within 200 units of it, or a magnet pulling coins towards the player.
