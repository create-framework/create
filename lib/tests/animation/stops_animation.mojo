"""The calls in `animation` that stop the program, one case each, run by
test_animation_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    var frame = Image.solid(1, 1, Color.WHITE)
    var sheet = Image.solid(4, 4, Color.WHITE)
    if which == "tween-duration":
        _ = Tween(0, 1, 0)
    elif which == "tween-fraction-duration":
        _ = Tween(-1)
    elif which == "tween-set-duration":
        var tween = Tween(0, 1, 1)
        tween.set_duration(0)
    elif which == "tween-nan-duration":
        var tween = Tween(1)
        tween.set_duration(Float64(0.0) / 0.0)
    elif which == "tween-delay":
        _ = Tween(0, 1, 1, delay=-1)
    elif which == "tween-fraction-delay":
        _ = Tween(1, delay=-0.5)
    elif which == "tween-set-delay":
        var tween = Tween(1)
        tween.set_delay(-1)
    elif which == "with-fps":
        _ = Animation([frame]).with(fps=-1)
    elif which == "nan-fps":
        _ = Animation([frame]).with(fps=Float64(0.0) / 0.0)
    elif which == "no-frames":
        _ = Animation(List[Image]())
    elif which == "fps":
        _ = Animation([frame], fps=0)
    elif which == "sheet-frame-size":
        _ = Animation.from_sheet(sheet, 0, 2)
    elif which == "sheet-start":
        _ = Animation.from_sheet(sheet, 2, 2, start=-1)
    elif which == "sheet-fps":
        _ = Animation.from_sheet(sheet, 2, 2, fps=-12)
    elif which == "frame-index":
        _ = Animation([frame, frame]).frame(5)
    elif which == "negative-frame-index":
        _ = Animation([frame, frame]).frame(-1)
    elif which == "folder-fps":
        _ = Animation.from_folder("../fixtures/anim", fps=0)
