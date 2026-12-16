"""Hello, world: the text drawn in the middle of the window.

The program from the "How a Program Works" section of the README.
"""

from create import *


struct MyApp(Program):
    var greeting: String
    var position: Point

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.greeting = "Hello, world!"
        self.position = (0, 0)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.font_size(48)
        canvas.text(self.greeting, self.position)


def main() raises:
    run[MyApp]("Hello")
