# create.math

Maths: `Point`, `Vector`, `Transform` and `Matrix`, `Random` and `Noise`, `Number` and `OptionalNumber`, the easing curves, scalar helpers, `PI` and `TAU`, and the common maths functions, such as `sin` and `sqrt`.

## Types

| Type | Description |
|---|---|
| [`Easing`](easing.md) | Which curve `ease` applies. A `Tween` stores one as a field. |
| [`Point`](point.md) | A location in world space: `distance`, `lerp`, `move_towards`, `rotate` about another point, the affine operators, and an explicit constructor from a `Vector` for crossing between the two. |
| [`Point32`](point32.md) | A `Point` held in `Float32`, the precision graphics cards calculate in. It does everything a `Point` does, with `Vector32` in the place of `Vector`. `Point32(p)` makes one from a `Point`, and `Point(p)` turns it back. |
| [`Number`](number.md) | A number given to Create: an `Int`, a `UInt8`, or a `Float64`. |
| [`Number32`](number32.md) | A number given to one of Create's `Float32` types, such as the `x` and `y` of a `Vector32`: a `Float32`, an `Int`, a `UInt8`, or a number written out, such as `1.5`. It doesn't take a `Float64` variable: write `Float32(x)`, so that where digits are dropped stays visible. |
| [`OptionalNumber`](optionalnumber.md) | A number that may be left out: an `Int`, a `UInt8`, or a `Float64`, or `None`. |
| [`OptionalNumber32`](optionalnumber32.md) | An `OptionalNumber` held in `Float32`: a `Float32`, an `Int`, a `UInt8`, or a number written out, such as `1.5`, or `None`. |
| [`Vector`](vector.md) | A 2D displacement or direction: arithmetic operators, `magnitude`, `normalize`, `dot`, `cross`, `reflect`, `distance`, `lerp`, `move_towards`, the angle helpers `from_angle`, `angle`, and `rotate`, the magnitude helpers `with_magnitude` and `limit`, and an explicit constructor from a `Point`. |
| [`Vector32`](vector32.md) | A `Vector` held in `Float32`, the precision graphics cards calculate in. It does everything a `Vector` does, with `Point32` in the place of `Point`. `Vector32(v)` makes one from a `Vector`, and `Vector(v)` turns it back. |
| [`Transform`](transform.md) | A change of position applied to points: moving, turning, scaling, mirroring, and shearing, or any combination of them. |
| [`Matrix`](matrix.md) | A grid of numbers, `rows` by `cols`, sized when the program is compiled: for linear algebra, such as solving equations or working in more dimensions than two. |
| [`Random`](random.md) | A seeded pseudo-random generator: `.float()`, `.int()`, `.bool()`, `.gaussian()`, `.direction()`, `.choice()`, and `.shuffle()`. |
| [`Noise`](noise.md) | Smooth pseudo-random values: `.at(x)`, `.at(position)`, and `.at(position, time)`, each in `[0.0, 1.0]`. |
| [`Noise32`](noise32.md) | A `Noise` that calculates in `Float32`, the precision graphics cards calculate in, for a `Shader` to hold as a field. It does everything a `Noise` does, with `Point32` in the place of `Point`, and the same seed gives the same field. `Noise32(noise)` makes one from a `Noise`. |

## Functions

| Function | Description |
|---|---|
| [`lerp`](lerp.md) | Blend from `a` to `b`, `t` running 0 to 1. Not clamped: `t` outside that range extrapolates past either end. |
| [`map`](map.md) | Re-scale `value` from one range onto another: a slider position to a world coordinate, say. Linear and unclamped. |
| [`inverse_lerp`](inverse_lerp.md) | Where `value` sits in `[low, high]` as a 0-to-1 fraction. The inverse of `lerp`, and `map` with a 0..1 output range. |
| [`smoothstep`](smoothstep.md) | Like `inverse_lerp`, but clamped to 0..1 and eased at both ends: the usual choice for a transition that should not start or stop abruptly. With `low` and `high` the same it steps from 0 to 1 there. NaN gives NaN. |
| [`move_towards`](move_towards.md) | `value` moved up to `amount` closer to `target`, and `target` itself once that reaches it, so it never goes past: a speed, a volume, or a health bar changing at a steady rate. An `amount` below 0 stops the program. |
| [`angle_difference`](angle_difference.md) | The turn from the angle `start` to the angle `end` the short way round, in radians, from `-PI` to `PI`: positive counter-clockwise. Whole turns in either angle make no difference, so from just below `PI` to just above `-PI` is a small turn, where subtracting gives nearly a whole one. |
| [`sign`](sign.md) | -1.0, 0.0, or 1.0 by the sign of `x`. Zero is its own case, not positive. |
| [`fractional_part`](fractional_part.md) | The part after the decimal point, always positive: `fractional_part(-0.25)` is 0.75, since it floors rather than truncating. |
| [`wrap`](wrap.md) | `value` wrapped into `[0, period)`. Floored, so a negative `value` wraps forward instead of staying negative: what an angle or a scrolling offset wants. A `period` of 0 or less is no range, and gives NaN. |
| [`degrees`](degrees.md) | `radians` in degrees. Rotations take radians, so this is for display. |
| [`radians`](radians.md) | `degrees` in radians, for feeding `rotate` an angle written in degrees. |
| [`sin`](sin.md) | The sine of `angle`, in radians: the height of the point at that angle on a circle of radius 1, from -1 to 1. |
| [`cos`](cos.md) | The cosine of `angle`, in radians: how far across the point at that angle on a circle of radius 1 is, from -1 to 1. |
| [`tan`](tan.md) | The tangent of `angle`, in radians: its sine divided by its cosine, the slope of a line at that angle. |
| [`asin`](asin.md) | The angle, in radians, whose sine is `x`: the inverse of `sin`, from `-PI / 2` to `PI / 2`. NaN for `x` outside -1 to 1. |
| [`acos`](acos.md) | The angle, in radians, whose cosine is `x`: the inverse of `cos`, from 0 to `PI`. NaN for `x` outside -1 to 1. |
| [`atan2`](atan2.md) | The angle, in radians, of the direction `x` across and `y` up, from `-PI` to `PI`, counter-clockwise from +x, and 0 when both are 0. `y` comes first. For a direction you have as a `Vector`, `vector.angle()` gives the same; from one `Point` to another, `point.angle_to(other)`. |
| [`sqrt`](sqrt.md) | The square root of `x`: the number that gives `x` when multiplied by itself, so `sqrt(9)` is 3. NaN for a negative `x`. |
| [`exp`](exp.md) | *e* (about 2.718) to the power of `x`: the curve of growth or decay, such as a value that halves at a steady rate. |
| [`log`](log.md) | The natural logarithm of `x`, in base *e*: the power *e* must be raised to to give `x`, the inverse of `exp`. NaN for a negative `x`, and minus infinity for 0. |
| [`floor`](floor.md) | `x` rounded down to a whole number: `floor(2.7)` is 2, and `floor(-0.5)` is -1. Gives a `Float64`, so `floor(x / size) * size` snaps to a grid; `Int(floor(x))` gives an index. |
| [`ceiling`](ceiling.md) | `x` rounded up to a whole number: `ceiling(1.2)` is 2, and `ceiling(-1.2)` is -1. Other languages call it `ceil`. Gives a `Float64`, as `floor` does. |
| [`clamp`](clamp.md) | `value` kept within `low` to `high`: `low` when it is below, `high` when it is above, and `value` itself in between. Gives a `Float64`, even for `Int`s, so `Int(clamp(index, 0, len(items) - 1))` gives an index. A `value` of NaN gives NaN, which is no index. With `low` above `high`, there is nothing between them, and it gives `low`. |
| [`is_nan`](is_nan.md) | Whether `x` is NaN, "not a number": what a calculation with no answer gives, such as zero divided by zero or `sqrt(-1)`. NaN is not equal even to itself, so comparing with `==` can't find it. |
| [`is_infinite`](is_infinite.md) | Whether `x` is infinity or minus infinity, such as a number other than zero divided by zero gives. |
| [`is_finite`](is_finite.md) | Whether `x` is an ordinary number: neither NaN nor infinite. The check to make before using a result that may have divided by zero. |
| [`ease`](ease.md) | Reshape the fraction `t` by `curve`. |
| [`identity`](identity.md) | The N by N matrix that changes nothing when multiplied by: ones along its diagonal, zeros everywhere else. |
| [`inverse`](inverse.md) | The matrix that undoes `m`: `inverse(m) @ m` is the identity. |

## Constants

### `PI`

```mojo
comptime PI = pi
```

Half a turn in radians.

### `TAU`

```mojo
comptime TAU = tau
```

A whole turn in radians: `2 * PI`.
