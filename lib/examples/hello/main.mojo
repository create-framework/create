"""Hello, world: the text drawn in the middle of the window.

The program from the "How a Program Works" section of the README.
"""

from create import *


struct Hello(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas):
        canvas.font_size(48)

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.text("Hello, world!", (0, 0))


def main() raises:
    run[Hello]()
