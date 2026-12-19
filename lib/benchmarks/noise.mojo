"""Timings for `Noise`, sampled the way a sketch samples it.

    pixi run benchmark noise

A flow field or a terrain reads noise once a cell or a pixel, every frame, so
this times a grid of `.at` calls in one, two, and three dimensions,
at the default four octaves and at one.
"""

from std.time import perf_counter_ns
from create import *


comptime W = 480
comptime H = 270
"""A quarter-size grid each side, so a pass stays short: 129,600 samples."""
comptime REPS = 10


def three_decimals(v: Float64) -> String:
    return String(Float64(Int(v * 1000.0 + 0.5)) / 1000.0)


def report(label: String, t0: Int, t1: Int, total: Float64):
    var per = Float64(t1 - t0) / 1.0e6 / Float64(REPS)
    # The sum is printed so the samples can't be optimised away.
    print(label + three_decimals(per) + " ms  (sum " + String(Int(total)) + ")")


def bench(octaves: Int):
    var noise = Noise(1234, feature_size=60, octaves=octaves)
    var total = 0.0

    var t0 = perf_counter_ns()
    for _ in range(REPS):
        for y in range(H):
            for x in range(W):
                total += noise.at(Float64(y * W + x))
    var t1 = perf_counter_ns()
    report("1D, " + String(octaves) + " octaves   ", t0, t1, total)

    total = 0.0
    t0 = perf_counter_ns()
    for _ in range(REPS):
        for y in range(H):
            for x in range(W):
                total += noise.at(Point(x, y))
    t1 = perf_counter_ns()
    report("2D, " + String(octaves) + " octaves   ", t0, t1, total)

    total = 0.0
    t0 = perf_counter_ns()
    for _ in range(REPS):
        for y in range(H):
            for x in range(W):
                total += noise.at(Point(x, y), time=0.7)
    t1 = perf_counter_ns()
    report("3D, " + String(octaves) + " octaves   ", t0, t1, total)


def main():
    print(String(W) + "x" + String(H) + " samples, 1 thread")
    bench(4)
    bench(1)
