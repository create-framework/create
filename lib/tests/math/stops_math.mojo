"""The calls in `math` that stop the program, one case each, run by
test_math_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    var random = Random(1)
    if which == "int-reversed":
        _ = random.int(5, 2)
    elif which == "int-empty":
        _ = random.int(5, 5)
    elif which == "float-reversed":
        _ = random.float(1, 0)
    elif which == "choice-empty":
        _ = random.choice(List[Int]())
    elif which == "noise-octaves":
        _ = Noise(1, octaves=0)
    elif which == "noise-falloff":
        _ = Noise(falloff=-0.5)
    elif which == "noise-nan-falloff":
        _ = Noise(falloff=Float64(0.0) / 0.0)
    elif which == "noise-feature-size":
        _ = Noise(1, feature_size=0)
    elif which == "noise-nan-feature-size":
        _ = Noise(1, feature_size=Float64(0.0) / 0.0)
    elif which == "matrix-count":
        _ = Matrix[2, 2](1.0, 2.0)
    elif which == "transform-perspective":
        _ = Transform(Matrix[3, 3](1, 0, 0, 0, 1, 0, 0, 1, 1))
    elif which == "matrix-read-row":
        print(Matrix[2, 3]()[2, 0])
    elif which == "matrix-read-column":
        print(Matrix[2, 3]()[0, 3])
    elif which == "matrix-write-column":
        var m = Matrix[2, 3]()
        m[0, 3] = 1
        print(m)
    elif which == "matrix-write-negative":
        var m = Matrix[2, 3]()
        m[1, -1] = 1
        print(m)
    elif which == "vector-limit":
        print(Vector(3, 4).limit(-1))
    elif which == "vector-move-towards":
        print(Vector(3, 4).move_towards(Vector.ZERO, -1))
    elif which == "point-move-towards":
        print(Point(3, 4).move_towards((0, 0), -1))
    elif which == "move-towards":
        print(move_towards(3, 4, -1))
    elif which == "move-towards-32":
        print(move_towards(Float32(3), 4, -1))
    elif which == "noise-infinite-falloff":
        _ = Noise(1, falloff=Float64(1.0) / 0.0)
    elif which == "noise-infinite-feature-size":
        _ = Noise(1, feature_size=Float64(1.0) / 0.0)
    elif which == "bool-above":
        print(random.bool(50))
    elif which == "bool-below":
        print(random.bool(-0.5))
    elif which == "bool-nan":
        print(random.bool(Float64(0.0) / 0.0))
    elif which == "gaussian-negative":
        print(random.gaussian(0, -1))
    elif which == "gaussian-nan":
        print(random.gaussian(0, Float64(0.0) / 0.0))
    elif which == "direction-negative":
        print(random.direction(-2))
    elif which == "with-magnitude-negative":
        print(Vector(3, 4).with_magnitude(-2))
