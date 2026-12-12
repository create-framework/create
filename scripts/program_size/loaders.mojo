"""A program calling every loader, for `pixi run check-program-size`:
images, animations, fonts, sounds, JSON, tables and text, loaded and
saved. Each reads, decodes, parses or writes its file in the compiled
library, so the program compiles little of that. It is only built, never
run, so the files it names needn't exist."""

from create import *


@fieldwise_init
struct Loaders(Program):
    var image: Image
    var walk: Animation
    var font: Font
    var sound: Sound
    var settings: JSON
    var scores: Table
    var words: String

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Loaders:
        return Loaders(
            Image.load("hero.png"),
            Animation.from_folder("walk"),
            Font.load("title.ttf"),
            Sound.load("jump.wav"),
            JSON.load("settings.json"),
            Table.load("scores.csv"),
            load_text("words.txt"),
        )

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.image(self.image, (0, 0))
        canvas.font(self.font)
        canvas.text(self.words, (0, 0))
        var parsed = JSON.parse('{"best": 3}')
        parsed.save("best.json")
        Table.parse("name,score").save("empty.csv")
        self.scores.save("scores.csv")
        save_text("words.txt", self.words)


def main() raises:
    run[Loaders]("Loaders")
