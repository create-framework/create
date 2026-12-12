"""Compile benchmark: every package's program at once.

It calls each `use_*.mojo` program's `exercise`, so its build time is a
representative bound on what a Create program compiles: not the most a
program can compile, since a real one also instantiates Create's generics
with types of its own. See scripts/benchmark_compile.py.
"""

from use_animation import exercise as use_animation
from use_audio import exercise as use_audio
from use_color import exercise as use_color
from use_data import exercise as use_data
from use_files import exercise as use_files
from use_geometry import exercise as use_geometry
from use_image import exercise as use_image
from use_math import exercise as use_math
from use_render import exercise as use_render
from use_text import exercise as use_text
from use_time import exercise as use_time

from create import *


@fieldwise_init
struct Badge(Drawable):
    """A type of the program's own, drawn with `canvas.draw`, as real programs
    instantiate Create's generics with their own types."""

    var plate: Rectangle
    var label: String

    def draw_to(self, mut canvas: Canvas):
        canvas.draw(self.plate)
        with canvas.style(text_color=Color.WHITE):
            canvas.text(self.label, self.plate.center())


def own_types() raises:
    var canvas = Canvas(64, 64)
    var badge = Badge(Rectangle((0, 0), 40, 20, corner_radius=4), "1st")
    canvas.draw(badge)
    canvas.draw(badge, style=Style(fill=Color.GREEN))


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
    use_render()
    own_types()
