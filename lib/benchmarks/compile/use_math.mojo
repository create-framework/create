"""Compile benchmark: the `math` package, used as programs use it.

See lib/scripts/benchmark_compile.py. Calls only need to compile, so the values
make no sense.
"""

from create import *


def exercise() raises:
    # Points and vectors.
    var p = Point(1, 2)
    var q = Point((3.0, 4.0))
    var v = Vector(1, 2) + Vector.UP * 2 - Vector.LEFT / 2
    v += Vector.from_angle(PI / 4, 3)
    v *= 2
    v -= -Vector.ONE
    v /= 3
    p += v
    p -= v
    var moved = q + v - Vector(p)
    print(p, moved, q - p, p.distance(q), p.distance_squared(q), p.lerp(q, 0.5))
    print(v.magnitude(), v.magnitude_squared(), v.normalize(), v.angle())
    print(
        v.dot(Vector.RIGHT), v.rotate(1), v.limit(2), v.lerp(Vector.DOWN, 0.2)
    )
    print(
        v.with_magnitude(4), v.distance(Vector.ZERO), 2 * v, Point(v), v.xy()[0]
    )
    var (x, y) = p.xy()

    # Transforms and matrices.
    var t = Transform(translation=Vector(10, 0), rotation=PI / 2, scale=2)
    var s = Transform(scale_x=2, scale_y=3)
    var both = t @ s
    print(both.apply(p), both.apply(v), both.inverse(), both == t)
    var m = Matrix[3, 3](t)
    var n = Matrix[2, 3](1, 2, 3, 4, 5, 6)
    m[0, 1] = 2.5
    print(m @ identity[3](), inverse(m), n.transpose(), m[1, 1], Transform(m))
    print(2 * m + m - m * 3, m.is_invertible())

    # Scalar helpers and the maths functions.
    print(lerp(1, 2, 0.5), map(5, 0, 10, 0, 1), inverse_lerp(3, 0, 10))
    print(smoothstep(x, 0, 1), sign(-y), fractional_part(1.5), wrap(7, 3))
    print(degrees(PI), radians(90), clamp(5.0, 0.0, 1.0), sqrt(2.0), TAU)
    print(sin(1.0), cos(1.0), atan2(1.0, 2.0), floor(1.5), exp(1.0))
    print(Point(0, 0).angle_to(Point(1, 2)))
    print(ease(Easing.IN_OUT_CUBIC, 0.3), ease(Easing.OUT_BOUNCE, 0.6))
    print(Easing.OUT_ELASTIC, Easing.LINEAR == Easing.IN_QUADRATIC)

    # Numbers.
    var number: Number = 3
    var optional: OptionalNumber = 2.5
    print(Float64(number), optional.or_else(1), Bool(optional), number)

    # Random numbers and noise.
    var random = Random(42)
    var items: List[Int] = [1, 2, 3]
    random.shuffle(items)
    print(random.float(), random.float(1, 2), random.int(0, 9))
    print(
        random.gaussian(),
        random.gaussian(0, 1),
        random.bool(),
        random.bool(0.3),
    )
    print(random.direction(5), random.choice(items), random.float())
    var fresh = Random()
    print(fresh.float())
    var noise = Noise(7, octaves=3, falloff=0.4, feature_size=50)
    print(noise.at(1.5), noise.at(p), noise.at(p, 2.0), Noise().at(0.5))
    print(Noise32(noise).at(Point32(p)), noise.seed(), random.seed())


def main() raises:
    exercise()
