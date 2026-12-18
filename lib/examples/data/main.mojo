"""A bar chart drawn from a CSV file, styled from a JSON one.

Both are loaded once in `__init__`: the table is kept and read every frame,
the style is read into plain fields. Edit either file and run it again.
"""

from create import *


struct Data(Program):
    var scores: Table
    var title: String
    var background: Color
    var bar: Color
    var best: Color
    var text: Color
    var show_level: Bool

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var scores = Table.load("assets/scores.csv")
        scores.sort("score", descending=True)

        var style = JSON.load("assets/style.json")
        var colors = style["colors"]

        self.scores = scores^
        self.title = style["title"].string()
        self.background = Color.hex(colors["background"].string())
        self.bar = Color.hex(colors["bar"].string())
        self.best = Color.hex(colors["best"].string())
        self.text = Color.hex(colors["text"].string())
        self.show_level = style.get("show_level", False).bool()

        # The style every frame starts from.
        canvas.text_color(self.text)
        canvas.disable_stroke()

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(self.background)

        canvas.font_size(32)
        canvas.text(self.title, (0, canvas.top() - 50))

        # Each bar's label, measured first so the bars leave room for the
        # widest.
        canvas.font_size(18)
        var labels = List[String]()
        var widest = 0.0
        for ref row in self.scores.rows():
            var label = row.string("score")
            if self.show_level:
                label += "  (level " + row.string("level") + ")"
            widest = max(widest, canvas.text_width(label))
            labels.append(label^)

        # The rows share the height below the title, and the best score's bar
        # takes all the room the widest label leaves.
        var top_score = self.scores.row(0).float("score")
        var row_height = (canvas.top() - canvas.bottom() - 160) / Float64(
            self.scores.row_count()
        )
        var bar_start = canvas.left() + 180
        var bar_room = canvas.right() - 40 - widest - 12 - bar_start

        for i in range(self.scores.row_count()):
            ref row = self.scores.row(i)
            var y = canvas.top() - 120 - (Float64(i) + 0.5) * row_height
            var w = bar_room * row.float("score") / top_score

            canvas.fill(self.best if i == 0 else self.bar)
            canvas.rectangle(
                (bar_start, y), w, row_height * 0.7, anchor=Align.LEFT
            )

            with canvas.style(text_alignment=Align.RIGHT):
                canvas.text(row.string("name"), (bar_start - 16, y))
            with canvas.style(text_alignment=Align.LEFT):
                canvas.text(labels[i], (bar_start + w + 12, y))


def main() raises:
    run[Data](width=960, height=540)
