# What `pixi run check-reload` runs through the launcher (see
# lib/scripts/check_reload.sh). The script builds it twice, the second time
# with BUILD changed, and announces the second build once the first one runs.

from std.sys import argv

from create import *
from create.app._driver import _Driver

from build import BUILD


struct Reloaded(Program):
    var label: String

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.label = String(BUILD, " with ", argv()[1])
        print(self.label, "starts at frame", app.time.frame_count(), flush=True)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.circle((0, 0), 10)
        # The first build runs until the second takes over.
        if app.time.frame_count() == 3:
            print(self.label, "draws", flush=True)
            if BUILD == "second":
                app.window.close()

    def __deinit__(deinit self):
        print(self.label, "is dropped", flush=True)


def main() raises:
    # The layout `run` passes to the library, which only a build with
    # `-D CREATE_RELOAD` has.
    var driver = _Driver.of[Reloaded](host=0)
    if driver.layout:
        print(BUILD, "describes", driver.layout.value().names[0], flush=True)
    run[Reloaded](width=64, height=64)
    print(BUILD, "returns", flush=True)
    if BUILD == "second":
        raise Error("the second build's error")
