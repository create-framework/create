"""A program with a `UI`, for `pixi run check-program-size`: a button added,
updated, drawn, and read back. Every call reaches the `UI` tree's machinery
through the compiled library, so the program compiles little of it."""

from create import *


struct Menu(Program):
    var ui: UI
    var play: WidgetHandle[Button]

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var ui = UI()
        var play = ui.add(Button("Play"))
        self.ui = ui^
        self.play = play

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.ui.update(app, canvas)
        canvas.draw(self.ui)
        if self.ui[self.play].just_released():
            print("play")


def main() raises:
    run[Menu]("Menu")
