"""A program `test_run_settings.mojo` builds and runs with flags, to check
that `run` reads the command line, and ignores it with `command_line=False`.

It prints each frame's number. Run with `off` first, it runs only `create`'s
frame, headless, and ignores the flags after it.
"""

from std.sys import argv

from create import *


@fieldwise_init
struct Frames(Program):
    var _unused: Int

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Frames:
        print("frame", context.time.frame_count())
        return Frames(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        print("frame", context.time.frame_count())


def main() raises:
    if len(argv()) > 1 and argv()[1] == "off":
        run[Frames](
            "Flags", RunSettings(headless=True, frames=1), command_line=False
        )
    else:
        run[Frames]("Flags", width=64, height=64)
