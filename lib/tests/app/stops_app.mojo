"""The calls in `app` that stop the program, one case each, run by
test_app_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *


@fieldwise_init
struct Blank(Program):
    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Blank:
        return Blank()

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        pass


def _read_missing_player(context: Context):
    """Read player 1's actions through an immutable `Context`."""
    _ = context.actions(1).is_pressed("jump")


def main() raises:
    var which = String(argv()[1])
    var context = Context()
    if which == "time-scale":
        context.time.set_scale(-1)
    elif which == "time-scale-nan":
        context.time.set_scale(Float64(0.0) / 0.0)
    elif which == "pixel-density":
        context.set_pixel_density(0)
    elif which == "max-frame-rate":
        context.time.set_max_frame_rate(-5)
    elif which == "design-size":
        context.set_design_size(0, -10)
    elif which == "gamepad":
        _ = context.gamepad(-1)
    elif which == "actions":
        _ = context.actions(-1).bindings("jump")
    elif which == "actions-missing":
        _read_missing_player(context)
    elif which == "run-size":
        run[Blank]("Blank", width=0)
    elif which == "run-settings-size":
        run[Blank]("Blank", RunSettings(height=-1, headless=True))
    elif which == "run-frames":
        run[Blank]("Blank", RunSettings(headless=True, frames=-2))
    elif which == "run-untitled-size":
        run[Blank](RunSettings(height=-1, headless=True))
    elif which == "run-untitled-frames":
        run[Blank](RunSettings(headless=True, frames=-2))
    elif which == "headless-settings-frames":
        _ = run_headless[Blank](RunSettings(width=64, height=64, frames=-1))
    elif which == "headless-size":
        _ = run_headless[Blank](640, 0)
    elif which == "headless-frames":
        _ = run_headless[Blank](64, 64, frames=0)
    elif which == "headless-window":
        _ = run_headless[Blank](64, 64, window_size=(0, 5))
