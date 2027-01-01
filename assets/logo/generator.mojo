"""Draws every file of the Create logo, each as a PNG and an SVG.

    pixi run logo

A file's name says how it is drawn: `logo` is in colour on white, `-black` is
black on white, and `-white` is white on black. A `-cutout` has no background,
and a `-trim` has none either and is cut to the logo's edges. The `-outline` is
a cutout with a white edge that keeps it apart from anything behind it.
"""

from create import *


comptime SIZE = 2500
"""The width and height of a file that isn't trimmed."""
comptime SIDE = 1948.0
"""The triangle's side. Its height, 1687.02, is as good as whole, so a trimmed
file ends where the triangle does."""
comptime HEIGHT = 1687
"""The triangle's height, rounded."""
comptime BASE = -783.0
"""Where the triangle's base lies: as low as it goes with its two corners inside
the largest circle that fits in the file, whose edge they touch. A round crop,
such as a profile picture, then keeps the whole triangle, and it looks centred
in the square too."""
comptime OUTLINE = 60
"""The width of the outlined files' edge, before the untrimmed one is drawn
smaller to make room for it. It is about a pixel wide where the logo is 32 pixels high, as
in a website's header."""


@fieldwise_init
struct Variant(Copyable):
    """One file of the logo."""

    var name: String
    var ink: Optional[Color]
    """The one colour it is drawn in, if it isn't in the logo's own."""
    var background: Optional[Color]
    """What is behind it, or nothing for a cutout."""
    var trimmed: Bool
    var outlined: Bool


struct Generator(Program):
    """Draws a variant a frame."""

    var variants: List[Variant]

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.variants = variants()

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var variant = self.variants[app.time.frame_count() - 1].copy()
        if variant.background:
            canvas.background(variant.background.value())
        canvas.disable_stroke()
        if variant.ink:
            canvas.fill(variant.ink.value())
            for triangle in triangles(pointing_up=True):
                canvas.draw(triangle)
        else:
            with canvas.transform():
                if variant.outlined and not variant.trimmed:
                    canvas.scale(outlined_scale())
                draw_in_colour(canvas, outlined=variant.outlined)

        var area = canvas.bounds()
        if variant.trimmed:
            area = trim(outlined=variant.outlined)
        var transparent = not variant.background
        canvas.save_image(
            area, "png/" + variant.name + ".png", transparent=transparent
        )
        canvas.save_svg(
            area, "svg/" + variant.name + ".svg", transparent=transparent
        )
        # The template's copy is as wide as it is drawn there.
        if variant.name == "logo-trim":
            canvas.save_image(
                area,
                "../../lib/template/assets/logo.png",
                pixel_scale=240 / SIDE,
                transparent=True,
            )


def variants() -> List[Variant]:
    var black = Color.BLACK
    var white = Color.WHITE
    return [
        Variant("logo", None, white, False, False),
        Variant("logo-cutout", None, None, False, False),
        Variant("logo-trim", None, None, True, False),
        Variant("logo-outline", None, None, False, True),
        Variant("logo-outline-trim", None, None, True, True),
        Variant("logo-black", black, white, False, False),
        Variant("logo-black-cutout", black, None, False, False),
        Variant("logo-black-trim", black, None, True, False),
        Variant("logo-white", white, black, False, False),
        Variant("logo-white-cutout", white, None, False, False),
        Variant("logo-white-trim", white, None, True, False),
    ]


def draw_in_colour(mut canvas: Canvas, *, outlined: Bool):
    """Draw the logo in its own colours."""
    # One black triangle with the others on top, so no seam shows between two
    # that meet.
    canvas.fill(Color.BLACK)
    with canvas.style():
        if outlined:
            canvas.stroke(Color.WHITE, thickness=OUTLINE)
            canvas.stroke_alignment(StrokeAlign.OUTSIDE)
            canvas.stroke_join(StrokeJoin.MITER)
        canvas.triangle(corner(0, 0), corner(4, 0), corner(4, 4))

    # The gap in the middle bulges a little under the coloured triangle on each
    # side of it, so none of the black shows along their edges.
    var gap: List[Point] = [corner(2, 1), corner(3, 1), corner(3, 2)]
    var middle = Triangle(gap[0], gap[1], gap[2]).center()
    var outline = List[Point]()
    for i in range(3):
        var side = gap[i].lerp(gap[(i + 1) % 3], 0.5)
        outline.append(gap[i])
        outline.append(middle.lerp(side, 1.1))
    canvas.fill(Color.WHITE)
    canvas.draw(Polygon(outline^))

    var colors: List[Color] = [
        Color.RED,
        Color.YELLOW,
        Color.MAGENTA,
        Color.GREEN,
        Color.CYAN,
        Color.BLUE,
    ]
    var coloured = triangles(pointing_up=False)
    for i in range(len(coloured)):
        canvas.fill(colors[i])
        canvas.draw(coloured[i])


def triangles(*, pointing_up: Bool) -> List[Triangle]:
    """The small triangles pointing up, without the gap in the middle, or the
    ones pointing down between them, row by row from the top."""
    var found = List[Triangle]()
    for row in range(4):
        for index in range(row + 1):
            if not pointing_up:
                if index > 0:
                    found.append(
                        Triangle(
                            corner(row, index - 1),
                            corner(row, index),
                            corner(row + 1, index),
                        )
                    )
            elif row != 2 or index != 1:
                found.append(
                    Triangle(
                        corner(row, index),
                        corner(row + 1, index),
                        corner(row + 1, index + 1),
                    )
                )
    return found^


def corner(row: Int, index: Int) -> Point:
    """Corner `index` along grid line `row`, counting rows down from the apex
    (0) to the base (4)."""
    var step = SIDE / 4
    return Point(
        (Float64(index) - Float64(row) / 2) * step,
        BASE + Float64(4 - row) * step * sqrt(3.0) / 2,
    )


def outlined_scale() -> Float64:
    """How much smaller the untrimmed outlined file is drawn, so that the bottom two
    corners of its edge touch the circle the triangle's touch in the others."""
    # The edge meets in a point at each corner, sqrt(3) times its width further
    # out to the side than the triangle's.
    var x = SIDE / 2 + sqrt(3.0) * OUTLINE
    var y = BASE - OUTLINE
    return SIZE / 2 / sqrt(x * x + y * y)


def trim(*, outlined: Bool) -> Rectangle:
    """The logo's bounding box, in whole pixels."""
    if not outlined:
        return Rectangle((0, BASE + HEIGHT / 2), SIDE, HEIGHT)
    # The edge adds its width under the base and twice that over the apex, where
    # it meets in a point. The box is 2155.85 wide before rounding up.
    var height = Float64(HEIGHT + 3 * OUTLINE)
    return Rectangle((0, BASE - OUTLINE + height / 2), 2156, height)


def main() raises:
    _ = run_headless[Generator](width=SIZE, height=SIZE, frames=len(variants()))
