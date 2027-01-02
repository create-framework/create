"""Compile benchmark: the `image` package, used as programs use it.

See lib/scripts/benchmark_compile.py. Calls only need to compile, so the values
make no sense.
"""

from std.sys import argv

from create import *


def exercise() raises:
    var solid = Image.solid(8, 8, Color.RED)
    var bytes = List[UInt8](length=4 * 4 * 4, fill=255)
    var raw = Image.from_rgba(4, 4, bytes)
    var resized = raw.resize(16, 16)
    print(solid.width(), resized.height(), resized.pixel(1, 1))
    var buffer = PixelBuffer(4, 4)
    buffer.set_pixel(0, 0, Color.GREEN)
    print(buffer.pixel(0, 0), buffer.width(), buffer.height())
    if len(argv()) > 99:  # never true: it keeps the loaders compiled, not run
        var loaded = Image.load("player.png")
        print(loaded.width(), Image(buffer^).height())


def main() raises:
    exercise()
