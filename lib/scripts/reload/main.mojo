# What `pixi run check-reload` runs through the launcher. The script,
# lib/scripts/check_reload.sh, builds it several times, each with a build.mojo
# of its own, and announces one build after another.

from std.os import getenv, remove
from std.os.path import exists
from std.sys import argv
from std.time import sleep

from create import *
from create.app._platform._sdl import (
    SDL,
    SDL_EVENT_KEY_DOWN,
    SDL_EVENT_SIZE,
    _OFF_KEY_KEYCODE,
    _OFF_KEY_MOD,
)

from baked import Baked
from build import BUILD, SLOTS, Ball


def _press_ctrl_shift_r() raises:
    var event = Array[UInt8, SDL_EVENT_SIZE](fill=0)
    var start = event.unsafe_ptr()
    start.unsafe_bitcast[UInt32]()[] = SDL_EVENT_KEY_DOWN
    start.unsafe_offset(_OFF_KEY_KEYCODE).unsafe_bitcast[UInt32]()[] = UInt32(
        ord("r")
    )
    # The left Ctrl and Shift.
    start.unsafe_offset(_OFF_KEY_MOD).unsafe_bitcast[UInt16]()[] = 0x0041
    _ = SDL().push_event(start)


@fieldwise_init
struct Glow(Shader):
    """Large enough on the 64 x 64 frame to be shaded on the graphics card in
    the run on the GPU, so each build runs a kernel of its own on one device.
    """

    var brightness: Float32

    def color(self, pixel: Pixel) -> Color32:
        return Color32.BLACK.lerp(
            Color32.WHITE, pixel.local.x * self.brightness
        )


struct Reloaded(Program):
    var balls: List[Ball]
    var slots: Array[Int, SLOTS]
    var last: String
    """The build whose `update` ran last."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.balls = List[Ball]()
        self.slots = Array[Int, SLOTS](fill=0)
        self.last = ""
        canvas.circle((0, 0), 10)
        print(
            BUILD,
            "starts with",
            argv()[1],
            "at frame",
            app.time.frame_count(),
            flush=True,
        )

    # The script leaves this out of one build, up to the empty line.
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Glow(0.5))
        canvas.circle((0, 0), 10)
        if exists(getenv("RELOAD_KEY")):
            remove(getenv("RELOAD_KEY"))
            _press_ctrl_shift_r()
        if self.last != BUILD:
            self.last = BUILD
            var ball = Ball()
            ball.name = BUILD
            self.balls.append(ball^)
            var names = String()
            for ball in self.balls:
                names += " " + ball.name
            # A frame counts for at most 0.1 s, which `main` waits longer than.
            var waited = ", after a wait" if app.time.delta >= 0.1 else ""
            var title = app.window.title()
            print(title, " holds", names, waited, sep="", flush=True)
            if BUILD == "last":
                app.window.close()

    def __deinit__(deinit self):
        print(BUILD, "drops", len(self.balls), "balls", flush=True)


def main() raises:
    if exists(getenv("RELOAD_FAILS")):
        raise Error("the build's error")
    sleep(0.3)
    var baking = RunSettings.from_arguments(
        RunSettings(width=64, height=64, frames=10)
    )
    _ = run_headless[Baked](baking)
    # A `main` that never stops calling `run` by itself.
    while BUILD == "loop":
        run[Reloaded](BUILD, width=64, height=64)
    run[Reloaded](BUILD, width=64, height=64)
    print(BUILD, "returns", flush=True)
    if BUILD == "last":
        raise Error("the last build's error")
