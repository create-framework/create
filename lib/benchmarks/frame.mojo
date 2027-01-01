"""The same heavy frame on both backends, timed.

    pixi run benchmark frame                 # GPU, vsync off
    pixi run benchmark frame --cpu           # CPU replay, for comparison
    pixi run benchmark frame --frames 600    # closes itself after 600 frames

It reads the rest of `RunSettings.from_arguments`'s flags too, such as
`--antialiasing off`.

The sketch is deliberately more than a display is worth: a few thousand
animated shapes, a few thousand more each drawn with a `Style` of its own,
two images and a block of text, all of it re-recorded every
frame so the measurement covers recording, tessellation, and rasterisation
rather than a static buffer being re-shown. Frame times are printed as a
rolling mean over `WINDOW` frames, so a single hitch does not read as a
regression.

Vsync is off on the GPU path — pinned to the refresh rate every frame would
measure the monitor. The CPU path has no equivalent switch: it blits through
SDL and is nowhere near the refresh rate on this sketch anyway.

`run_gpu` is internal, and `run` has no `vsync` switch, so this benchmark
calls it by path, through a `_Driver` as `run` does. It runs in the
benchmark's own build rather than the compiled library: the same code,
compiled the same way.
"""

from create import *
from create._native import Slot
from create.app._driver import _Driver, _Host
from create.app._run_gpu import run_gpu

comptime SHAPES = 2000
"""Shapes per frame. Chosen so the GPU path is still comfortable and the CPU
path is visibly not — the point of the sketch is the gap between them."""
comptime STYLED = 2000
"""Circles per frame drawn with a `Style` written out in the call, so the
measurement covers building a style for each draw, as a sketch that writes
`canvas.draw(shape, style=Style(...))` in a loop does."""
comptime WINDOW = 120
"""Frames per printed line."""


def two_decimals(v: Float64) -> String:
    """Two decimals. A frame time printed to fifteen is noise, not precision."""
    return String(Float64(Int(v * 100.0 + 0.5)) / 100.0)


struct Bench(Program):
    var t: Float64
    var logo: Image
    var frames: Int
    var elapsed: Float64
    var worst: Float64

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.t = 0.0
        self.logo = Image.load("../../assets/logo/png/logo-cutout.png")
        self.frames = 0
        self.elapsed = 0.0
        self.worst = 0.0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.t += app.time.delta
        # Frame 1 has no time before it, so counting it would skew the mean.
        if app.time.real_delta > 0.0:
            self.frames += 1
            self.elapsed += app.time.real_delta
            self.worst = max(self.worst, app.time.real_delta)
            if self.frames == WINDOW:
                var mean_ms = self.elapsed / Float64(WINDOW) * 1000.0
                print(
                    two_decimals(mean_ms)
                    + " ms mean, "
                    + two_decimals(self.worst * 1000.0)
                    + " ms worst, "
                    + two_decimals(1000.0 / mean_ms)
                    + " fps, "
                    + String(canvas.width())
                    + "x"
                    + String(canvas.height())
                )
                self.frames = 0
                self.elapsed = 0.0
                self.worst = 0.0

        canvas.background(Color.WHITE)

        # One generator re-seeded every frame, so the layout is identical from
        # frame to frame and the two backends render the same sketch — only the
        # phase of the animation moves.
        var rng = Random(1234)
        var w = canvas.right()
        var h = canvas.top()
        with canvas.style():
            canvas.disable_stroke()
            for i in range(SHAPES):
                var x = rng.float(-w, w)
                var y = rng.float(-h, h)
                var size = rng.float(8.0, 34.0)
                var phase = self.t + rng.float(0.0, 6.283)
                var hue = Color.hsv(rng.float(0.0, 360.0), 0.7, 1.0)
                canvas.fill(Color(hue.red, hue.green, hue.blue, 0xC0))
                var kind = i % 3
                if kind == 0:
                    canvas.rectangle(
                        (x + 20.0 * cos(phase), y), size, size * 0.7
                    )
                elif kind == 1:
                    canvas.circle((x, y + 20.0 * sin(phase)), size * 0.5)
                else:
                    canvas.triangle(
                        (x, y + size),
                        (x - size, y - size),
                        (x + size, y - size),
                    )

        # The same kind of shapes again, each with a style of its own built
        # in the call, rather than set on the canvas.
        for _ in range(STYLED):
            var centre = Point(rng.float(-w, w), rng.float(-h, h))
            var hue = Color.hsv(rng.float(0.0, 360.0), 0.5, 0.9)
            canvas.draw(
                Circle(centre, rng.float(3.0, 9.0)),
                style=Style(fill=hue, stroke_enabled=False),
            )

        # Two images: one texture, so one extra batch for the pair rather
        # than one each.
        canvas.image(self.logo, (-w + 90, h - 90), 140, 140)
        canvas.image(self.logo, (-w + 220, h - 90), 100, 100)

        with canvas.style():
            canvas.disable_stroke()
            canvas.font_size(48)
            canvas.font_weight(FontWeight.MEDIUM)
            canvas.text_alignment(Align.CENTER)
            canvas.text(
                String(SHAPES + STYLED) + " shapes, two images, this text",
                (0, 0),
            )


def main() raises:
    var settings = RunSettings.from_arguments(
        RunSettings(
            width=1920,
            height=1080,
            backend=RenderBackend.GPU,
            autoscale=Autoscale.OFF,
        )
    )
    if settings.backend == RenderBackend.CPU or settings.headless:
        run[Bench](settings.with(title="Bench (CPU)"), command_line=False)
    else:
        var host = Slot(_Host[Bench]())
        var driver = _Driver.of[Bench](host.address())
        run_gpu(driver, "Bench (GPU)", settings, vsync=False)
        _ = driver^
        _ = host^
