"""Compile benchmark: the `app` package, used as programs use it.

A `Program` run headless for a few frames, whose `__init__` reads and changes
the run's settings. See lib/scripts/benchmark_compile.py. Calls only need to
compile, so the values make no sense.
"""

from std.sys import argv

from create import *


struct Settings(Program):
    var frames: Int

    def __init__(out self, mut canvas: Canvas) raises:
        Window.set_title("Level 1")
        Window.set_design_size(800, 600)
        Window.set_autoscale(Autoscale.EXTEND)
        Window.set_mode(WindowMode.BORDERLESS)
        Window.disable_resizing()
        Window.set_resizable(True)
        Window.set_cursor(Cursor.HAND)
        Window.set_letterbox_color(Color.BLACK)
        Time.set_max_frame_rate(60)
        Time.set_frame_mode(FrameMode.ON_DEMAND)
        Time.set_scale(0.5)
        Time.pause()
        Time.resume()
        Window.set_pixel_density(1)
        Input.enable_text_input()
        Input.disable_text_input()
        Input.set_clipboard("copied")
        print(
            Window.title(),
            Window.design_size()[0],
            Window.autoscale(),
        )
        print(
            Window.mode(),
            Window.is_resizable(),
            Window.cursor(),
        )
        print(Window.letterbox_color())
        print(Time.max_frame_rate(), Time.frame_mode())
        print(
            Time.scale(),
            Time.is_paused(),
            Window.pixel_density(),
        )
        print(
            Window.display_density(),
            Input.is_text_input_enabled(),
        )
        print(
            Time.frame_count(),
            Time.frame_rate(),
            Input.clipboard(),
        )
        print(
            Input.is_mouse_locked(),
            Time.is_redraw_needed(),
            Time.delta(),
        )
        print(
            Cursor.from_name("crosshair").or_else(Cursor.ARROW),
            WindowMode.FULLSCREEN,
        )
        self.frames = 0

    def update(mut self, mut canvas: Canvas) raises:
        self.frames += 1
        Time.request_frame()
        Input.rumble(0.2)
        if self.frames > 2:
            Window.close()


def exercise() raises:
    var development = RunSettings(
        width=320, height=240, backend=RenderBackend.CPU
    )
    var release = development.with(mode=WindowMode.FULLSCREEN, frames=3)
    var headless = release.with(headless=True)
    var frame = run_headless[Settings](160, 120, frames=3)
    print(frame.width(), run_headless[Settings](headless).height())
    if len(argv()) > 99:  # never true: no window is opened
        run[Settings]("Settings", RunSettings.from_arguments(development))
        run[Settings]("Settings", width=800, height=600, command_line=False)


def main() raises:
    exercise()
