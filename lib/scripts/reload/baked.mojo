# The same in every build: a file of its own, since lib/scripts/check_reload.sh
# takes `update` out of main.mojo for one of them.

from create import *


struct Baked(Program):
    """What `main` draws without a window before `run`, for as many frames as
    it takes."""

    def __init__(out self, mut app: App, mut canvas: Canvas):
        pass

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.circle((0, 0), 10)
        if app.time.frame_count() == 3:
            app.window.close()
