"""The calls in `app` that stop the program, one case each, run by
test_app_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *
from create.app._run_state import _reset_run


struct Blank(Program):
    def __init__(out self, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut canvas: Canvas) raises:
        pass


struct Closing(Program):
    def __init__(out self, mut canvas: Canvas) raises:
        Window.main().close()


def test_run(which: String) raises:
    """The calls of `TestRun`."""
    if which == "test-run-size":
        _ = TestRun[Blank](0, 5)
    elif which == "test-run-window":
        _ = TestRun[Blank](window_size=(0, 5))
    elif which == "test-run-settings-size":
        _ = TestRun[Blank](RunSettings(height=-1))
    elif which == "test-run-ended":
        var closing = TestRun[Closing](8, 8)
        closing.step()
    var blank = TestRun[Blank](8, 8)
    if which == "test-run-frames":
        blank.step(frames=0)
    elif which == "test-run-delta":
        blank.step(delta=-1)
    elif which == "test-run-delta-nan":
        blank.step(delta=Float64(0.0) / 0.0)
    elif which == "test-run-press-key":
        blank.press(Key.CTRL)
    elif which == "test-run-press-mouse":
        blank.press(Mouse.NONE)
    elif which == "test-run-press-button":
        blank.press(Gamepad.NONE)
    elif which == "test-run-press-player":
        blank.press(Gamepad.SOUTH)
    elif which == "test-run-release-key":
        blank.release(Key.NONE)
    elif which == "test-run-release-mouse":
        blank.release(Mouse.NONE)
    elif which == "test-run-release-button":
        blank.release(Gamepad.NONE)
    elif which == "test-run-release-player":
        blank.release(Gamepad.SOUTH, player=-1)
    elif which == "test-run-disconnect":
        blank.disconnect_gamepad(player=1)
    elif which == "test-run-stick-position":
        blank.move_stick(Stick.LEFT, Vector(0, 2))
    elif which == "test-run-stick-player":
        blank.move_stick(Stick.LEFT, Vector(0, 1))
    elif which == "test-run-trigger-button":
        blank.pull_trigger(Gamepad.SOUTH, 1)
    elif which == "test-run-trigger-amount":
        blank.pull_trigger(Gamepad.LEFT_TRIGGER, -0.5)
    elif which == "test-run-trigger-player":
        blank.pull_trigger(Gamepad.LEFT_TRIGGER, 1)


def outside_a_run(which: String) raises:
    """The calls that need a running program, made without one."""
    if which == "outside-time-set-scale":
        Time.set_scale(2)
    elif which == "outside-time-set-paused":
        Time.set_paused(True)
    elif which == "outside-time-pause":
        Time.pause()
    elif which == "outside-time-resume":
        Time.resume()
    elif which == "outside-time-set-frame-mode":
        Time.set_frame_mode(FrameMode.ON_DEMAND)
    elif which == "outside-time-set-max-frame-rate":
        Time.set_max_frame_rate(30)
    elif which == "outside-time-request-frame":
        Time.request_frame()
    elif which == "outside-window-main":
        Window.main().set_title("Early")
    elif which == "outside-after-run":
        _ = run_headless[Blank](8, 8)
        Window.main().set_title("Late")


def main() raises:
    var which = String(argv()[1])
    if which.startswith("outside-"):
        outside_a_run(which)
        return
    if which.startswith("test-run-"):
        test_run(which)
        return
    _reset_run()
    if which == "time-scale":
        Time.set_scale(-1)
    elif which == "time-scale-nan":
        Time.set_scale(Float64(0.0) / 0.0)
    elif which == "pixel-density":
        Window.main().set_pixel_density(0)
    elif which == "max-frame-rate":
        Time.set_max_frame_rate(-5)
    elif which == "design-size":
        Window.main().set_design_size(0, -10)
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
