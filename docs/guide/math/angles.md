# Angles

Turning a shape, aiming a cannon, sending a spark off in a random direction, sweeping a slice of a
circle: all of these need angles. This page explains how Create measures angles, in radians, and how
to turn an angle into a direction and back with `sin`, `cos`, `angle_to`, and `atan2`. It assumes no
prior knowledge of trigonometry.

## Which way angles go

In Create, an angle is measured from the direction **straight to the right** (along the positive x
axis), and grows **counter-clockwise**:

<p align="center">
    <img src="angles.svg" width="560" alt="A circle with its four directions labelled: 0 points right, PI / 2 up, PI left, and -PI / 2 down. An arrow turning counter-clockwise from 0 to PI / 4 shows which way angles grow.">
</p>

So an angle of 0 points right, a quarter turn points up, a half turn points left, and three quarters
of a turn points down. Rotating something by a positive angle turns it counter-clockwise, and by a
negative angle clockwise. This is the convention used throughout mathematics, and it goes with y
increasing upwards (see [Coordinates](../basics/coordinates.md)).

## Radians

Create measures angles in **radians** rather than degrees. A full turn is 2π radians, about 6.28,
rather than 360 degrees:

| Turn | Degrees | Radians | In Create |
|---|---|---|---|
| None | 0° | 0 | `0` |
| An eighth | 45° | π/4 | `PI / 4` |
| A quarter | 90° | π/2 | `PI / 2` |
| A half | 180° | π | `PI` |
| Three quarters | 270° | 3π/2 | `3 * PI / 2` |
| A whole | 360° | 2π | `TAU` |

`PI` is π, about 3.14159, and `TAU` is 2π, a whole turn. Thinking in fractions of `TAU` is often
easiest: `TAU / 4` is a quarter turn, and `TAU / 3` a third of one.

Why radians? An angle in radians is the length of the arc it sweeps on a circle of radius 1, so the
distance round a circle's edge is its radius times the angle. A wheel of radius 20 that turns by 2
radians has rolled 40 units. Angles in degrees would need a conversion in every such sum.

To work in degrees anyway, convert at the edges: `radians(90)` is `PI / 2`, for passing an angle
written in degrees to Create, and `degrees(PI)` is 180, for showing an angle to a person.

## From an angle to a direction

`cos` and `sin` turn an angle into a direction. For an angle `a`, the point `(cos(a), sin(a))` lies
on a circle of radius 1 round the origin, at that angle: `cos` gives how far right it is, and `sin`
how far up. Multiply both by a distance to go that far instead:

```mojo
# In `update`: twelve dots in a ring of radius 150.
for i in range(12):
    var angle = TAU * Float64(i) / 12
    canvas.circle((cos(angle) * 150, sin(angle) * 150), 8)
```

`Vector.from_angle(angle, magnitude)` does the same and gives a vector, which is usually the more
convenient form: `Vector.from_angle(angle, 150)` (see [Points and
vectors](points-and-vectors.md#angles)).

Moving the angle with the time makes something go round in a circle:

```mojo
# In `update`: a moon circling the origin once every 4 seconds.
var angle = app.time.elapsed * TAU / 4
canvas.circle(Point(0, 0) + Vector.from_angle(angle, 200), 20)
```

`sin` on its own swings smoothly between -1 and 1 as its angle grows, which makes it handy for
anything that should rise and fall, such as a bobbing or pulsing motion:

```mojo
# In `update`: a coin bobbing 10 units up and down, once a second.
var bob = sin(app.time.elapsed * TAU) * 10
canvas.image(self.coin, self.position + Vector(0, bob))
```

## From a direction to an angle

Going the other way, from a direction to the angle it points at, is how to aim something at a
target. `angle_to` gives the angle from one point to another, from `-PI` to `PI`:

```mojo
# In `update`: turn a turret to face the mouse.
var angle = self.turret.angle_to(app.input.mouse_position)
with canvas.transform():
    canvas.translate(Vector(self.turret))
    canvas.rotate(angle)
    canvas.rectangle((30, 0), 60, 12)  # the barrel, pointing along +x before turning
```

When the direction is already a `Vector`, such as a velocity, its `angle()` gives the angle it
points at: `self.velocity.angle()` is the angle to turn a ship by so that it faces the way it is
moving.

When the direction is two separate numbers instead, an amount across and an amount up, `atan2(y, x)`
gives its angle. Note the order: `y` comes first. `atan2(dy, dx)` gives the same angle as
`Vector(dx, dy).angle()`; it is the name most maths books and other programming languages use.

## Keeping angles in range

An angle that keeps growing, such as a spinning wheel's, works fine as it is: an angle of `TAU`
points the same way as 0, and `5 * TAU` the same way again. To bring an angle back into one turn,
from 0 up to `TAU`, use `wrap(angle, TAU)` (see [Interpolation](interpolation.md#other-helpers)).

## The short way round

Two angles can be far apart as numbers but close together as directions: 3 and -3 both point almost
straight left, though subtracting them gives 6, nearly a whole turn. `angle_difference(start, end)`
gives the turn from one direction to the other the short way round, from `-PI` to `PI`, and positive
when it is counter-clockwise. `angle_difference(3, -3)` is about 0.28.

With it, something can turn towards a target without ever spinning the long way. Here `clamp` keeps
each frame's turn small, so the turret turns at a steady speed and stops when it faces the mouse:

```mojo
# In `update`, with `turret: Point` and `aim: Float64` fields: turn by at most 2
# radians a second.
var wanted = self.turret.angle_to(app.input.mouse_position)
var step = 2 * app.time.delta
self.aim += clamp(angle_difference(self.aim, wanted), -step, step)
```

## Other functions

Create also provides `tan`, and the inverse functions `asin` and `acos`. Like `sin` and `cos`, each
takes any number, an `Int` as well as a `Float64`.
