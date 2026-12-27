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
    elif which == "outside-window-set-design-size":
        Window.set_design_size(64, 64)
    elif which == "outside-window-set-autoscale":
        Window.set_autoscale(Autoscale.OFF)
    elif which == "outside-window-set-pixel-density":
        Window.set_pixel_density(1)
    elif which == "outside-window-set-title":
        Window.set_title("Early")
    elif which == "outside-window-set-resizable":
        Window.set_resizable(False)
    elif which == "outside-window-enable-resizing":
        Window.enable_resizing()
    elif which == "outside-window-disable-resizing":
        Window.disable_resizing()
    elif which == "outside-window-set-mode":
        Window.set_mode(WindowMode.FULLSCREEN)
    elif which == "outside-window-set-cursor":
        Window.set_cursor(Cursor.HAND)
    elif which == "outside-window-set-letterbox-color":
        Window.set_letterbox_color(Color.RED)
    elif which == "outside-window-close":
        Window.close()
    elif which == "outside-after-run":
        _ = run_headless[Blank](8, 8)
        Window.set_title("Late")


def main() raises:
    var which = String(argv()[1])
    if which.startswith("outside-"):
        outside_a_run(which)
        return
    _reset_run()
    if which == "time-scale":
        Time.set_scale(-1)
    elif which == "time-scale-nan":
        Time.set_scale(Float64(0.0) / 0.0)
    elif which == "pixel-density":
        Window.set_pixel_density(0)
    elif which == "max-frame-rate":
        Time.set_max_frame_rate(-5)
    elif which == "design-size":
        Window.set_design_size(0, -10)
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
