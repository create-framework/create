"""A stroke's settings, a tab each: Caps, how its ends look; Joins, how it
turns a corner; Alignment, where it sits against a shape's edge; and
Dashes, how it is broken up. Each page shows a column for each value of its
setting, with a thin guide marking the true geometry.

Each page is drawn in a file of its own (`caps.mojo`, `joins.mojo`,
`alignment.mojo` and `dashes.mojo`), from the look they share in
`look.mojo`. This file builds the tabs and draws the selected tab's page.

Click a tab, or Tab to the tabs and use the left and right arrows; a
gamepad's d-pad works too.
"""

from create import *
from look import BACKGROUND, COLORS, HEIGHT, WIDTH
from caps import draw_caps
from joins import draw_joins
from alignment import draw_alignment
from dashes import draw_dashes

comptime TABS = Rectangle((0, 350), 640, 48)
"""Where the tabs sit, across the top."""


@fieldwise_init
struct Strokes(Program):
    var ui: UI
    var tabs: WidgetHandle[Tabs]

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Strokes:
        # The tabs take their colours from the canvas's scheme, which lasts
        # until it is changed.
        canvas.set_colors(COLORS)
        var ui = UI()
        var tabs = ui.add(Tabs(["Caps", "Joins", "Alignment", "Dashes"], TABS))
        return Strokes(ui^, tabs)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.background(BACKGROUND)
        self.ui.update(context, canvas)
        canvas.draw(self.ui)

        var page = self.ui[self.tabs].selected
        if page == 0:
            draw_caps(canvas)
        elif page == 1:
            draw_joins(canvas, context.time.elapsed)
        elif page == 2:
            draw_alignment(canvas)
        else:
            draw_dashes(canvas, context.time.elapsed)


def main() raises:
    run[Strokes]("Strokes", width=WIDTH, height=HEIGHT)
