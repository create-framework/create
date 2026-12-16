"""Compile benchmark: every package's program at once.

It calls each `use_*.mojo` program's `exercise`, so its build time is a
representative bound on what a Create program compiles: not the most a
program can compile, since a real one also instantiates Create's generics
with types of its own. See lib/scripts/benchmark_compile.py.
"""

from use_animation import exercise as use_animation
from use_app import exercise as use_app
from use_audio import exercise as use_audio
from use_color import exercise as use_color
from use_data import exercise as use_data
from use_files import exercise as use_files
from use_geometry import exercise as use_geometry
from use_image import exercise as use_image
from use_input import exercise as use_input
from use_math import exercise as use_math
from use_drawing import exercise as use_drawing
from use_text import exercise as use_text
from use_time import exercise as use_time
from use_ui import exercise as use_ui

from create import *


@fieldwise_init
struct Badge(Copyable, Drawable):
    """A type of the program's own, drawn with `canvas.draw`, as real programs
    instantiate Create's generics with their own types."""

    var plate: Rectangle
    var label: String

    def draw_to(self, mut canvas: Canvas):
        canvas.draw(self.plate)
        with canvas.style(text_color=Color.WHITE):
            canvas.text(self.label, self.plate.center())


@fieldwise_init
struct Hud(Program):
    """A program of the program's own, holding a widget and its own types."""

    var health: ProgressBar
    var badges: List[Badge]

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Self:
        var badges: List[Badge] = [
            Badge(Rectangle((0, 0), 40, 20, corner_radius=4), "1st"),
            Badge(Rectangle((0, 30), 40, 20), "2nd"),
        ]
        return Self(ProgressBar(0.5, Rectangle((0, -40), 100, 10)), badges^)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        self.health.update(context, canvas)
        canvas.draw(self.health)
        var random = Random(1)
        random.shuffle(self.badges)
        canvas.draw(random.choice(self.badges), style=Style(fill=Color.GREEN))
        for badge in self.badges:
            canvas.draw(badge)


def own_types() raises:
    print(run_headless[Hud](160, 120, frames=2).width())


def main() raises:
    use_math()
    use_color()
    use_time()
    use_geometry()
    use_image()
    use_text()
    use_audio()
    use_animation()
    use_data()
    use_files()
    use_drawing()
    use_app()
    use_input()
    use_ui()
    own_types()
