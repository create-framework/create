"""Shaders: effects of your own, worked out one pixel at a time.

    pixi run example shaders          # the GPU, or the CPU without one
    pixi run example shaders --cpu    # the same scene through the CPU backend

A shader is used three ways here: the circle is filled with rings that move
with time, the picture on the right is a copy of the one beside it in two
colours, and a CRT filter shades the whole frame once everything is drawn.
Press Space to turn the filter on and off.
"""
from create import *

comptime TILE = 160.0
"""How big each tile is, in design units."""
comptime SPACING = 260.0
"""From one tile's centre to the next, in design units."""
comptime RING_SPEED = 3.0
"""How fast the rings move outwards."""
comptime CAPTION = ColorRole.ON_SURFACE_VARIANT


struct Shaders(Program):
    var picture: Image
    var duotone: Image
    var crt: Bool

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        # Filtering an image works through all its pixels, so it is done
        # once here and the result kept.
        self.picture = painting(canvas.pixel_scale())
        self.duotone = self.picture.filter(
            Duotone(dark=Color32.BLUE, light=Color32.YELLOW, levels=4)
        )
        self.crt = True

    def update(mut self, mut app: App, mut canvas: Canvas):
        if app.input.just_pressed(Key.SPACE):
            self.crt = not self.crt

        # The rings move with time, so the fill is a new value every frame.
        var rings = Rings(time=Float32(app.time.elapsed() * RING_SPEED))
        with canvas.style(fill=rings, stroke_enabled=False):
            canvas.circle((-SPACING, 0), TILE / 2)

        canvas.image(self.picture, (0, 0), TILE, TILE)
        canvas.image(self.duotone, (SPACING, 0), TILE, TILE)

        with canvas.style(text_color=CAPTION, font_size=16):
            var below = Vector(0, -TILE / 2 - 20)
            canvas.text("fill(Rings(...))", Point(-SPACING, 0) + below)
            canvas.text("the picture", Point(0, 0) + below)
            canvas.text(
                "picture.filter(Duotone(...))", Point(SPACING, 0) + below
            )
            canvas.text(
                "Space: turn the CRT filter on and off",
                (0, canvas.bottom() + 30),
            )

        # Shades everything drawn so far, so it comes last.
        if self.crt:
            canvas.filter(Crt())


@fieldwise_init
struct Rings(Shader):
    """Coloured rings moving out from the centre of the shape they fill."""

    var time: Float32

    def color(self, pixel: Pixel) -> Color32:
        # `local` runs from 0 to 1 across the shape, so its middle is
        # (0.5, 0.5) whatever the shape's size.
        var distance = pixel.local.distance((0.5, 0.5))
        var wave = (sin(distance * 40 - self.time) + 1) / 2
        return Color32.MAGENTA.lerp(Color32.CYAN, wave)


@fieldwise_init
struct Duotone(Shader):
    """Each pixel in one of a few colours between `dark` and `light`, by how
    light it is."""

    var dark: Color32
    var light: Color32
    var levels: Int

    def color(self, pixel: Pixel) -> Color32:
        var steps = Float32(self.levels - 1)
        var lightness = sqrt(pixel.color.luminance())
        var level = floor(lightness * steps + 0.5) / steps
        var mixed = self.dark.lerp(self.light, level)
        return mixed.with(alpha=pixel.color.alpha)


@fieldwise_init
struct Crt(Shader):
    """An old screen: dark scan lines, and the red and blue a little apart."""

    def color(self, pixel: Pixel) -> Color32:
        var split = Vector32(1.5, 0)
        var red = pixel.sample(pixel.position + split).red
        var blue = pixel.sample(pixel.position - split).blue
        var shifted = Color32(red, pixel.color.green, blue)

        # Every third row of pixels is darker.
        if Int(floor(pixel.position.y)) % 3 == 0:
            return shifted.lerp(Color32.BLACK, 0.35)
        return shifted


def painting(pixel_scale: Float64) raises -> Image:
    """A sky, a sun, two hills, and a word, drawn into an offscreen canvas.

    It has as many pixels per unit as the window, so drawn at its own size in
    units, each of its pixels covers one of the window's and its edges stay
    sharp.
    """
    var layer = Canvas(TILE, TILE, pixel_scale=pixel_scale)
    var half = TILE / 2

    layer.fill(Gradient.linear(Color.BLUE, Color.CYAN, direction=Vector.DOWN))
    layer.rectangle((0, 0), TILE, TILE)

    layer.fill(Color.YELLOW)
    layer.circle((40, 40), 24)

    layer.fill(Color.GREEN)
    layer.circle((-50, -half), 80)
    layer.fill(Color.MAGENTA)
    layer.circle((60, -half - 20), 70)

    with layer.style(text_color=Color.RED, font_size=28):
        layer.text("Create", (-20, 20))

    return layer.snapshot(pixel_scale=pixel_scale)


def main() raises:
    run[Shaders](width=1280, height=720)
