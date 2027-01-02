"""Images: loaded from a file, built pixel by pixel, read back, tinted, cut
out, and masked.

Along the top, one picture saved as JPEG, PNG, and BMP, each loaded with
`Image.load`.

Below, a colour wheel built cell by cell in a `PixelBuffer`, then made an
`Image`. Hover it to tint the pictures with the colour under the mouse, read
back with `image.pixel`: a tint multiplies every pixel, so the white centre
leaves them as they are. On its left, the picture's top-left quarter, cut
out with `crop`; on its right, the picture masked by a soft-edged circle
with `mask`.
"""

from create import *

comptime HINT = ColorRole.ON_SURFACE_VARIANT
comptime SIZE = 220.0
"""How big each loaded picture is drawn, in design units."""
comptime ROW_Y = 120.0
comptime WHEEL_POSITION = Point(0, -200)
comptime WHEEL_SIZE = 200.0
"""How big the colour wheel is drawn, in design units."""
comptime CUTOUT_SIZE = 160.0
"""How big the cut-out and the masked picture are drawn, in design units."""
comptime WHEEL_CELLS = 400
"""The wheel's width and height in pixels: twice its drawn size, so it stays
smooth on a window scaled up to twice the design."""


struct Images(Program):
    var pictures: List[Image]
    """The same picture from each format in `formats()`."""
    var wheel: Image
    var quarter: Image
    """The PNG picture's top-left quarter."""
    var masked: Image
    """The PNG picture, cut to a soft-edged circle."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var pictures = List[Image]()
        for format in formats():
            pictures.append(Image.load("assets/sprite." + format))

        self.pictures = pictures^
        self.wheel = color_wheel()

        # A crop counts from the image's top-left corner, rows going down.
        var picture = self.pictures[1]
        self.quarter = picture.crop(
            0, 0, picture.width() // 2, picture.height() // 2
        )
        self.masked = picture.mask(soft_circle())

    def update(mut self, mut app: App, mut canvas: Canvas):
        # The colour under the mouse on the wheel tints the pictures; off
        # the wheel, white leaves them as they are.
        var tint = Color.WHITE

        # Off the wheel, and outside its circle, the pixel is transparent.
        var color = self.wheel.pixel(
            app.input.mouse_position,
            drawn_at=WHEEL_POSITION,
            width=WHEEL_SIZE,
            height=WHEEL_SIZE,
        )
        if color.alpha > 0:
            tint = color.with(alpha=255)

        var all_formats = formats()
        for i in range(len(self.pictures)):
            var center = Point(Float64(i - 1) * 300, ROW_Y)
            with canvas.style(tint=tint):
                canvas.image(self.pictures[i], center, SIZE, SIZE)
            with canvas.style(text_color=HINT, font_size=18):
                canvas.text(
                    "sprite." + all_formats[i],
                    (center.x, ROW_Y - SIZE / 2 - 30),
                )

        with canvas.style(font_size=18):
            canvas.text(
                "Hover colorwheel to tint the pictures",
                (0, ROW_Y + SIZE / 2 + 50),
            )

        canvas.image(self.wheel, WHEEL_POSITION, WHEEL_SIZE, WHEEL_SIZE)

        var left = WHEEL_POSITION - Vector(300, 0)
        var right = WHEEL_POSITION + Vector(300, 0)
        canvas.image(self.quarter, left, CUTOUT_SIZE, CUTOUT_SIZE)
        canvas.image(self.masked, right, CUTOUT_SIZE, CUTOUT_SIZE)
        with canvas.style(text_color=HINT, font_size=18):
            var below = Vector(0, CUTOUT_SIZE / 2 + 20)
            canvas.text("crop: the top-left quarter", left - below)
            canvas.text("mask: a soft circle", right - below)


def formats() -> List[String]:
    return ["jpeg", "png", "bmp"]


def color_wheel() raises -> Image:
    """Every hue around the rim, paling to white at the centre, set one
    cell at a time. A buffer starts transparent, so the corners outside the
    wheel stay see-through."""
    var buffer = PixelBuffer(WHEEL_CELLS, WHEEL_CELLS)
    var radius = Float64(WHEEL_CELLS) / 2

    for y in range(WHEEL_CELLS):
        for x in range(WHEEL_CELLS):
            # From the wheel's centre to the middle of the cell, y up.
            var offset = Vector(
                Float64(x) + 0.5 - radius, radius - Float64(y) - 0.5
            )
            var distance = offset.magnitude()
            if distance >= radius:
                continue

            var color = Color.hsv(degrees(offset.angle()), distance / radius, 1)
            # The outermost cell fades out, so the rim is smooth.
            var edge = clamp(radius - distance, 0, 1)
            buffer.set_pixel(x, y, color.with(alpha=edge * 255))

    # The buffer is handed over, not copied: it can't be used after this.
    return Image(buffer^)


def soft_circle() -> Image:
    """A white disc, opaque in the middle and fading to transparent at its
    rim: a mask that keeps the middle of a picture and softens its edge."""
    var buffer = PixelBuffer(100, 100)
    for y in range(100):
        for x in range(100):
            var offset = Vector(Float64(x) + 0.5 - 50, 50 - Float64(y) - 0.5)
            # Opaque within 30 pixels of the centre, gone at 50.
            var kept = clamp((50 - offset.magnitude()) / 20, 0, 1)
            buffer.set_pixel(x, y, Color.WHITE.with(alpha=kept * 255))
    return Image(buffer^)


def main() raises:
    run[Images](width=1280, height=720)
