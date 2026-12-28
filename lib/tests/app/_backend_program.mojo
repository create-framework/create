"""A program `test_render_backend.mojo` builds and runs with flags, under a
video driver of its choice, to check which backend a windowed run picks.

It prints the backend each time the program is built, with the graphics
device's name on the GPU, and the number of its last frame.
"""

from create import *
from create.drawing._gpu import GPU


struct Report(Program):
    var _unused: Int

    def __init__(out self, mut canvas: Canvas) raises:
        self._unused = 0
        if Window.main().backend() == RenderBackend.GPU:
            print("built on GPU:", GPU().name())
        else:
            print("built on", Window.main().backend())

    def update(mut self, mut canvas: Canvas) raises:
        canvas.circle((0, 0), 10)
        if Time.frame_count() == 3:
            print("frame 3 on", Window.main().backend())


struct Fails(Program):
    var _unused: Int

    def __init__(out self, mut canvas: Canvas) raises:
        self._unused = 0
        print("built")
        raise Error("the program failed")


def main() raises:
    var settings = RunSettings.from_arguments(
        RunSettings(width=64, height=64, frames=3)
    )
    # `--frames 1` picks the program that fails.
    if settings.frames.value() == 1:
        run[Fails](settings, command_line=False)
    else:
        run[Report](settings, command_line=False)
