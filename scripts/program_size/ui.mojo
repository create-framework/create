"""A program with a `UI`, for `pixi run check-program-size`: a button added,
updated, drawn and read back. Every call reaches the `UI` tree's machinery
through the compiled library, so the program compiles little of it."""

from create import *


@fieldwise_init
struct Menu(Program):
    var ui: UI
    var play: WidgetHandle[Button]

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Menu:
        var ui = UI()
        var play = ui.add(Button("Play"))
        return Menu(ui^, play)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        self.ui.update(context, canvas)
        canvas.draw(self.ui)
        if self.ui[self.play].just_released():
            print("play")


def main() raises:
    run[Menu]("Menu")
