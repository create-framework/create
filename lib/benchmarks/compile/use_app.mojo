"""Compile benchmark: the `app` package, used as programs use it.

A `Program` run headless for a few frames, whose `create` reads and changes
the run's settings. See lib/scripts/benchmark_compile.py. Calls only need to
compile, so the values make no sense.
"""

from std.sys import argv

from create import *


@fieldwise_init
struct Settings(Program):
    var frames: Int

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Self:
        context.set_title("Level 1")
        context.set_design_size(800, 600)
        context.set_autoscale(Autoscale.EXTEND)
        context.set_window_mode(WindowMode.BORDERLESS)
        context.disable_resizing()
        context.set_resizable(True)
        context.set_cursor(Cursor.HAND)
        context.time.set_max_frame_rate(60)
        context.time.set_frame_mode(FrameMode.ON_DEMAND)
        context.time.set_scale(0.5)
        context.time.pause()
        context.time.resume()
        context.set_pixel_density(1)
        context.input.enable_text_input()
        context.input.disable_text_input()
        context.input.set_clipboard("copied")
        print(context.title(), context.design_size()[0], context.autoscale())
        print(context.window_mode(), context.is_resizable(), context.cursor())
        print(context.time.max_frame_rate(), context.time.frame_mode())
        print(
            context.time.scale(),
            context.time.is_paused(),
            context.pixel_density(),
        )
        print(context.display_density(), context.input.is_text_input_enabled())
        print(
            context.time.frame_count(),
            context.time.frame_rate(),
            context.input.clipboard(),
        )
        print(
            context.input.is_mouse_locked(),
            context.time.is_redraw_needed(),
            context.time.delta,
        )
        print(
            Cursor.from_name("crosshair").or_else(Cursor.ARROW),
            WindowMode.FULLSCREEN,
        )
        return Self(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        self.frames += 1
        context.time.request_frame()
        context.input.rumble(0.2)
        if self.frames > 2:
            context.quit()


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
