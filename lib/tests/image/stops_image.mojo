"""Calls tested by test_image_stops.mojo."""

from std.sys import argv

from create import *


def main():
    var which = String(argv()[1])
    if which == "buffer-size":
        _ = PixelBuffer(-1, 2)
    elif which == "buffer-overflow":
        _ = PixelBuffer(Int.max, 2)
    elif which == "solid-size":
        _ = Image.solid(2, -1, Color.RED)
    elif which == "resize":
        _ = Image.solid(1, 1, Color.RED).resize(2, -1)
    elif which == "resize-width":
        _ = Image.solid(1, 1, Color.RED).resize(width=-2)
    elif which == "resize-overflow":
        _ = Image.solid(1, 2, Color.RED).resize(width=Int.max)
    elif which == "rgba-size":
        _ = Image.from_rgba(-1, -1, [])
    elif which == "rgba-data":
        _ = Image.from_rgba(2, 1, List[UInt8](length=7, fill=0))
    elif which == "posterize-one-level":
        _ = Image.solid(1, 1, Color.RED).posterize(1)
    elif which == "posterize-too-many-levels":
        _ = Image.solid(1, 1, Color.RED).posterize(257)
    elif which == "save-extension":
        try:
            Image.solid(1, 1, Color.RED).save("image.jpg")
        except:
            pass
    elif which == "crop-size":
        _ = Image.solid(1, 1, Color.RED).crop(0, 0, 2, -1)
