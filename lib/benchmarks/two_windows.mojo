"""PROTOTYPE of #311: how long a frame takes with one window and with two, and
with the first one closed. Arguments: `cpu` or
`gpu`, and the cases, such as `12`."""

from std.sys import argv
from std.time import perf_counter_ns

from create import *
from create.app._extra_windows import _extra_windows
from create.app._platform._sdl import SDL, SDL_EVENT_WINDOW_CLOSE_REQUESTED

comptime FRAMES = 180


struct Timed[
    windows: Int,
    close_main: Bool = False,
    close_extra: Bool = False,
    size: Int = 300,
](Program):
    var extra: List[ExtraWindow]
    var start: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.extra = []
        for i in range(Self.windows - 1):
            self.extra.append(
                ExtraWindow(String("Extra ", i), Self.size, Self.size)
            )
        self.start = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.circle((sin(app.time.elapsed) * 100, 0), 40)
        for window in self.extra:
            ref other = window.canvas()
            other.background(Color(255, 0, 0))
            other.circle((sin(app.time.elapsed) * 100, 0), 40)
        var frame = app.time.frame_count()
        if frame == 30 and Self.close_main:
            var buf = Array[UInt8, 128](fill=0)
            var ptr = buf.unsafe_ptr()
            ptr.unsafe_bitcast[UInt32]()[] = SDL_EVENT_WINDOW_CLOSE_REQUESTED
            ptr.unsafe_offset(16).unsafe_bitcast[UInt32]()[] = UInt32(
                _extra_windows()[].windows[0][].sdl_id - 1
            )
            _ = SDL().push_event(ptr)
        if frame == 45 and Self.close_extra:
            self.extra[0].close()
        if frame == 60:
            self.start = Int(perf_counter_ns())
        if frame == FRAMES:
            var ms = Float64(Int(perf_counter_ns()) - self.start) / 1e6
            var line = String(
                app.window.backend(),
                " windows=",
                Self.windows,
                " main_closed=",
                Self.close_main,
                " extra_closed=",
                Self.close_extra,
                " extra_size=",
                Self.size,
                " ms/frame=",
                round(ms / (FRAMES - 60) * 100) / 100,
            )
            for i in range(len(self.extra)):
                ref w = _extra_windows()[].windows[i][]
                line += String(" shown", i, "=", w.shown)
                if w.renderer and w.is_open():
                    var p = w.renderer.value().read_frame()
                    line += String(" pixel=", p[0], ",", p[1], ",", p[2])
            print(line)


def main() raises:
    var backend = RenderBackend.CPU
    if len(argv()) > 1 and argv()[1] == "gpu":
        backend = RenderBackend.GPU
    var settings = RunSettings(
        width=400, height=400, frames=FRAMES, backend=backend
    )
    # Which cases to run, one after another: 1, 2, 3 windows, or `c`, two with
    # the first closed.
    for which in String(argv()[2]).codepoint_slices():
        if which == "1":
            run[Timed[1]](settings, command_line=False)
        elif which == "2":
            run[Timed[2]](settings, command_line=False)
        elif which == "3":
            run[Timed[3]](settings, command_line=False)
        elif which == "o":
            # The second covers the first, whose display server then stops
            # asking it for frames.
            run[Timed[2, False, False, 740]](settings, command_line=False)
        elif which == "x":
            run[Timed[2, False, True]](settings, command_line=False)
        else:
            run[Timed[2, True]](settings, command_line=False)
