# Renders text headlessly through the installed package. Text needs the
# Noto fonts compiled into the package and FreeType, so this fails if either
# is missing after install. The windowed and GPU entry points are only
# type-checked: a CI runner has no display.

from create import *


struct Smoke(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.text("Smoke Test", (0, 0))


def _windowed_entry_point() raises:
    run[Smoke]("Smoke Test", width=320, height=240)
    run[Smoke]("Smoke Test", width=320, height=240, backend=RenderBackend.GPU)


def main() raises:
    var image = run_headless[Smoke](width=320, height=240)
    var clear = ColorScheme.light().background
    if image.pixel(5, 5) != clear:
        raise Error("the frame was not cleared")
    var inked = 0
    for y in range(image.height()):
        for x in range(image.width()):
            if image.pixel(x, y) != clear:
                inked += 1
    if inked == 0:
        raise Error("the text drew nothing")
    print("create: drew", inked, "pixels of text")
