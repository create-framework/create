"""The calls in `app` that stop the program, one case each, run by
test_app_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *


struct Blank(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        pass


def main() raises:
    var which = String(argv()[1])
    var app = App()
    if which == "time-scale":
        app.time.set_scale(-1)
    elif which == "time-scale-nan":
        app.time.set_scale(Float64(0.0) / 0.0)
    elif which == "time-scale-infinite":
        app.time.set_scale(Float64(1.0) / 0.0)
    elif which == "pixel-density":
        app.window.set_pixel_density(0)
    elif which == "max-frame-rate":
        app.time.set_max_frame_rate(-5)
    elif which == "design-size":
        app.window.set_design_size(0, -10)
    elif which == "window-size":
        app.window.set_size(640, 0)
    elif which == "run-size":
        run[Blank]("Blank", width=0)
    elif which == "run-settings-size":
        run[Blank](RunSettings(height=-1, headless=True))
    elif which == "run-frames":
        run[Blank](RunSettings(headless=True, frames=-2))
    elif which == "headless-settings-frames":
        _ = run_headless[Blank](RunSettings(width=64, height=64, frames=-1))
    elif which == "headless-size":
        _ = run_headless[Blank](width=640, height=0)
    elif which == "headless-frames":
        _ = run_headless[Blank](width=64, height=64, frames=0)
    elif which == "headless-window":
        _ = run_headless[Blank](width=64, height=64, window_size=(0, 5))
    elif which == "run-object-size":
        _ = HeadlessRun[Blank](width=0)
    elif which == "run-object-window":
        _ = HeadlessRun[Blank](window_size=(8, 0))
    else:
        var run = HeadlessRun[Blank](width=8, height=8)
        if which == "step-frames":
            run.step(0)
        elif which == "press-player":
            run.press(Gamepad.SOUTH, player=-1)
        elif which == "release-player":
            run.release(Gamepad.SOUTH, player=-1)
        elif which == "axis-player":
            run.move_gamepad_axis(GamepadAxis.LEFT_X, 1, player=-1)
        elif which == "axis-value":
            run.move_gamepad_axis(GamepadAxis.LEFT_X, 1.5)
