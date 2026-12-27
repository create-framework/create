# What `pixi run check-reload` runs through the launcher. The script,
# lib/scripts/check_reload.sh, builds it several times, each with a build.mojo
# of its own, and announces one build after another.

from std.os import getenv
from std.os.path import exists
from std.sys import argv
from std.time import sleep

from create import *

from build import BUILD, SLOTS, Ball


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
        canvas.circle((0, 0), 10)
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
    run[Reloaded](BUILD, width=64, height=64)
    print(BUILD, "returns", flush=True)
    if BUILD == "last":
        raise Error("the last build's error")
