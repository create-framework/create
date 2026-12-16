"""A program `test_run_settings.mojo` builds and runs with flags, to check
that `run` reads the command line, and ignores it with `command_line=False`.

It prints each frame's number. Run with `off` first, it runs only `__init__`'s
frame, headless, and ignores the flags after it.
"""

from std.sys import argv

from create import *


struct Frames(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        print("frame", app.time.frame_count())
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        print("frame", app.time.frame_count())


def main() raises:
    if len(argv()) > 1 and argv()[1] == "off":
        run[Frames](
            "Flags", RunSettings(headless=True, frames=1), command_line=False
        )
    else:
        run[Frames]("Flags", width=64, height=64)
