"""Compile benchmark: the `app` package, used as programs use it.

A `Program` run headless for a few frames, whose `__init__` reads and changes
the run's settings. See lib/scripts/benchmark_compile.py. Calls only need to
compile, so the values make no sense.
"""

from std.sys import argv

from create import *


struct Settings(Program):
    var frames: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        app.window.set_title("Level 1")
        app.window.set_design_size(800, 600)
        app.window.set_autoscale(Autoscale.EXTEND)
        app.window.set_mode(WindowMode.BORDERLESS)
        app.window.toggle_fullscreen()
        app.window.set_size(640, 480)
        app.window.disable_resizing()
        app.window.set_resizable(True)
        app.window.set_cursor(Cursor.HAND)
        app.window.set_letterbox_color(Color.BLACK)
        app.time.set_max_frame_rate(60)
        app.time.set_frame_mode(FrameMode.ON_DEMAND)
        app.time.set_scale(0.5)
        app.time.pause()
        app.time.resume()
        app.window.set_pixel_density(1)
        app.input.enable_text_input()
        app.input.disable_text_input()
        app.input.set_clipboard("copied")
        print(
            app.window.title(),
            app.window.design_size()[0],
            app.window.autoscale(),
        )
        print(
            app.window.mode(),
            app.window.is_resizable(),
            app.window.size()[0],
            app.window.is_focused(),
            app.window.is_minimized(),
            app.window.is_closing(),
            app.window.cursor(),
        )
        print(app.window.letterbox_color())
        print(app.time.max_frame_rate(), app.time.frame_mode())
        print(
            app.time.scale(),
            app.time.is_paused(),
            app.window.pixel_density().or_else(1),
        )
        print(
            app.window.display_density(),
            app.input.is_text_input_enabled(),
        )
        print(
            app.time.frame_count(),
            app.time.frame_rate(),
            app.input.clipboard(),
        )
        print(
            app.input.is_mouse_locked(),
            app.time.is_redraw_needed(),
            app.time.delta,
        )
        print(
            Cursor.from_name("crosshair").or_else(Cursor.ARROW),
            WindowMode.FULLSCREEN,
        )
        self.frames = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.frames += 1
        app.time.request_frame()
        app.input.rumble(0.2)
        if self.frames > 2:
            app.window.close()


def exercise() raises:
    var development = RunSettings(
        title="Settings", width=320, height=240, backend=RenderBackend.CPU
    )
    var release = development.with(mode=WindowMode.FULLSCREEN, frames=3)
    var headless = release.with(headless=True)
    var frame = run_headless[Settings](width=160, height=120, frames=3)
    print(frame.width(), run_headless[Settings](headless).height())
    if len(argv()) > 99:  # never true: no window is opened
        run[Settings](RunSettings.from_arguments(development))
        run[Settings]("Settings", width=800, height=600, command_line=False)


def main() raises:
    exercise()
