"""Blend modes, each easiest to read against a range of brightness.

The circles cross bars from black to white:

    ADD       light: brightens, saturating to white over the light bars
    SUBTRACT  takes light away: vanishes over black, darkens elsewhere
    MULTIPLY  tinted film: plain colour over white, black stays black
    SCREEN    softer ADD: brightens without burning out to white

Space cycles the modes.
"""

from create import *

comptime BARS = 8
comptime COLORS = ColorScheme.dark()
comptime TEXT = COLORS.on_surface
comptime PANEL = COLORS.background.with(alpha=180)


struct Blending(Program):
    var mode: BlendMode

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.mode = BlendMode.NORMAL

        # The style every frame starts from.
        canvas.disable_stroke()

    def update(mut self, mut app: App, mut canvas: Canvas):
        if app.input.just_pressed(Key.SPACE):
            if self.mode == BlendMode.NORMAL:
                self.mode = BlendMode.ADD
            elif self.mode == BlendMode.ADD:
                self.mode = BlendMode.SUBTRACT
            elif self.mode == BlendMode.SUBTRACT:
                self.mode = BlendMode.MULTIPLY
            elif self.mode == BlendMode.MULTIPLY:
                self.mode = BlendMode.SCREEN
            else:
                self.mode = BlendMode.NORMAL

        # Grey bars, black on the left to white on the right. Measured from
        # the edges, since the origin is the middle of the screen.
        #
        # Each bar reaches all the way to the right edge and the next one
        # paints over it. Bars that merely abutted would each antialias their
        # shared edge against the clear colour underneath, which shows as a
        # thin light seam whenever the window scale puts an edge mid-pixel.
        canvas.background(Color.BLACK)

        var bar_w = (canvas.right() - canvas.left()) / Float64(BARS)
        for i in range(BARS):
            var gray = UInt8(i * 255 // (BARS - 1))
            canvas.fill(Color(gray, gray, gray))
            var x0 = canvas.left() + Float64(i) * bar_w
            canvas.draw(
                Rectangle.from_corners(
                    (x0, canvas.bottom()), (canvas.right(), canvas.top())
                )
            )

        # Three overlapping circles, turning slowly while the cluster swings
        # from the black bar to the white one. Only these render under the
        # mode: the guard puts everything after it back to NORMAL.
        var t = app.time.elapsed
        var center_x = 0.55 * canvas.right() * sin(t * 0.5)

        # The primaries a quarter of the way to white: with every channel at
        # 0 or 255, SCREEN and ADD give identical results.
        var colors = [
            Color.RED.lerp(Color.WHITE, 0.25),
            Color.GREEN.lerp(Color.WHITE, 0.25),
            Color.BLUE.lerp(Color.WHITE, 0.25),
        ]

        with canvas.style(blend_mode=self.mode):
            for i in range(3):
                var angle = t * 0.8 + Float64(i) * 2 * PI / 3
                canvas.fill(colors[i])
                canvas.circle(
                    (center_x + 70 * cos(angle), 40 + 70 * sin(angle)),
                    110,
                )

        # A plain panel behind the label, so it reads over any bar.
        canvas.fill(PANEL)
        canvas.rectangle((0, canvas.bottom() + 60), 360, 100)

        canvas.text_color(TEXT)
        canvas.font_size(28)
        canvas.text(String(self.mode), (0, canvas.bottom() + 75))
        canvas.font_size(18)
        canvas.text("(Space to cycle)", (0, canvas.bottom() + 45))


def main() raises:
    run[Blending](width=800, height=600)
