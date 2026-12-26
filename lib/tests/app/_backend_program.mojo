"""A program `test_render_backend.mojo` builds and runs with flags, under a
video driver of its choice, to check which backend a windowed run picks.

It prints the backend each time the program is built, with the OpenGL
renderer's name on the GPU, and the number of its last frame.
"""

from create import *
from create.drawing._gl import GL


struct Report(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0
        if app.window.backend() == RenderBackend.GPU:
            print("built on GPU:", GL().renderer())
        else:
            print("built on", app.window.backend())

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.circle((0, 0), 10)
        if app.time.frame_count() == 3:
            print("frame 3 on", app.window.backend())


struct Fails(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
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
