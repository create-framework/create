"""A program calling every loader, for `pixi run check-program-size`:
images, animations, fonts, sounds, JSON, XML, SVG drawings, tables, and text, loaded and
saved. Each reads, decodes, parses, or writes its file in the compiled
library, so the program compiles little of that. It is only built, never
run, so the files it names needn't exist."""

from create import *


struct Loaders(Program):
    var image: Image
    var walk: Animation
    var font: Font
    var sound: Sound
    var settings: JSON
    var map: XML
    var logo: Drawing
    var scores: Table
    var words: String

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.load("hero.png")
        self.walk = Animation.from_folder("walk")
        self.font = Font.load("title.ttf")
        self.sound = Sound.load("jump.wav")
        self.settings = JSON.load("settings.json")
        self.map = XML.load("map.tmx")
        self.logo = Drawing.load("logo.svg")
        self.scores = Table.load("scores.csv")
        self.words = load_text("words.txt")

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.image(self.image, (0, 0))
        canvas.draw(self.logo, (0, 0), width=100)
        canvas.font(self.font)
        canvas.text(self.words, (0, 0))
        var parsed = JSON.parse('{"best": 3}')
        parsed.save("best.json")
        XML.parse("<best/>").save("best.xml")
        Table.parse("name,score").save("empty.csv")
        self.scores.save("scores.csv")
        save_text("words.txt", self.words)


def main() raises:
    run[Loaders]("Loaders")
