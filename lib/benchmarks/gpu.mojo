"""Frames that each stress one cost of the GPU backend the `frame` sketch
doesn't reach, timed with vsync off.

    pixi run benchmark gpu --scene sprites --frames 600
    pixi run benchmark gpu --scene curves --frames 600
    pixi run benchmark gpu --scene shadows --frames 600
    pixi run benchmark gpu --scene clips --frames 600
    pixi run benchmark gpu --scene shaders --frames 600
    pixi run benchmark gpu --scene patterns --frames 600
    pixi run benchmark gpu --scene tiles --frames 600

- **`sprites`:** 3000 images, cycling through 16 different ones, so each
  draw switches the image the one before it used.
- **`curves`:** 400 translucent Béziers whose strokes cross themselves, so
  each is painted once through the stencil.
- **`shadows`:** 150 stars with a blurred drop shadow and 150 triangles
  with a blurred inset shadow, whose masks are built every frame.
- **`clips`:** 300 small groups, each clipped to a circle of its own.
- **`shaders`:** 40 circles filled with a program's own shader, shaded on
  the graphics card if it runs Mojo, or else on the CPU, then a filter over
  the whole frame, shaded in the same place, which reads the frame back.
- **`patterns`:** 40 walls filled with a `Pattern` of 32-unit tiles, about
  2400 tiles in all, alternating between two images.
- **`tiles`:** the same walls, each tile drawn as an image of its own inside
  a clip of the wall: what `patterns` replaces.

Frame times are printed as a rolling mean over `WINDOW` frames, as the
`frame` benchmark prints them. It reads the rest of
`RunSettings.from_arguments`'s flags too, such as `--antialiasing off`.
"""

from std.sys import argv

from create import *
from create._native import Slot
from create.app._driver import _Driver, _Host
from create.app._run_gpu import run_gpu

comptime WINDOW = 120
"""Frames per printed line."""
comptime IMAGES = 16
"""Distinct images the `sprites` scene cycles through."""


def two_decimals(v: Float64) -> String:
    """Two decimals. A frame time printed to fifteen is noise."""
    return String(Float64(Int(v * 100.0 + 0.5)) / 100.0)


@fieldwise_init
struct Rings(Shader):
    """Rings of colour, a `sin` and a `distance` a pixel."""

    def color(self, pixel: Pixel) -> Color32:
        var t = (sin(pixel.position.distance((0, 0)) / 4.0) + 1.0) / 2.0
        return Color32(UInt8(t * 255.0), UInt8(pixel.local.x * 255.0), 120)


@fieldwise_init
struct Smear(Shader):
    """Each pixel mixed with the one beside it."""

    def color(self, pixel: Pixel) -> Color32:
        var c = pixel.sample(pixel.position + Vector32(2, 0))
        return pixel.color.lerp(c, 0.5)


def scene_name() -> String:
    """The value of `--scene`, or `sprites` when it isn't given."""
    var args = argv()
    for i in range(len(args) - 1):
        if args[i] == "--scene":
            return String(args[i + 1])
    return "sprites"


struct Bench(Program):
    var scene: String
    var t: Float64
    var images: List[Image]
    var frames: Int
    var elapsed: Float64
    var worst: Float64

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.scene = scene_name()
        self.t = 0.0
        self.images = List[Image]()
        for i in range(IMAGES):
            var hue = Color.hsv(Float64(i) * 360.0 / Float64(IMAGES), 0.7, 1.0)
            self.images.append(Image.solid(32, 32, hue))
        self.frames = 0
        self.elapsed = 0.0
        self.worst = 0.0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.t += app.time.delta()
        # Frame 1 has no time before it, so counting it would skew the mean.
        if app.time.real_delta() > 0.0:
            self.frames += 1
            self.elapsed += app.time.real_delta()
            self.worst = max(self.worst, app.time.real_delta())
            if self.frames == WINDOW:
                var mean_ms = self.elapsed / Float64(WINDOW) * 1000.0
                print(
                    self.scene
                    + ": "
                    + two_decimals(mean_ms)
                    + " ms mean, "
                    + two_decimals(self.worst * 1000.0)
                    + " ms worst"
                )
                self.frames = 0
                self.elapsed = 0.0
                self.worst = 0.0

        canvas.background(Color.WHITE)
        # Re-seeded every frame, so every frame draws the same layout.
        var rng = Random(1234)
        var w = canvas.right()
        var h = canvas.top()
        if self.scene == "sprites":
            for i in range(3000):
                var at = Point(rng.float(-w, w), rng.float(-h, h))
                canvas.image(self.images[i % IMAGES], at, 24, 24)
        elif self.scene == "curves":
            canvas.stroke(Color(30, 90, 200, 128), thickness=6)
            for _ in range(400):
                var x = rng.float(-w, w)
                var y = rng.float(-h, h)
                var s = rng.float(20.0, 60.0)
                # Controls crossed over, so the curve loops on itself.
                canvas.bezier(
                    (x - s, y),
                    (x + s, y + s),
                    (x - s, y + s),
                    (x + s, y),
                )
        elif self.scene == "shadows":
            canvas.disable_stroke()
            canvas.fill(Color.ORANGE)
            canvas.shadow(blur=10)
            for _ in range(150):
                var x = rng.float(-w, w)
                var y = rng.float(-h, h)
                var s = rng.float(15.0, 40.0)
                canvas.polygon(
                    (x, y + s),
                    (x + s * 0.3, y + s * 0.3),
                    (x + s, y),
                    (x + s * 0.3, y - s * 0.3),
                    (x, y - s),
                    (x - s * 0.3, y - s * 0.3),
                    (x - s, y),
                    (x - s * 0.3, y + s * 0.3),
                )
            canvas.shadow(inset=True, blur=6)
            for _ in range(150):
                var x = rng.float(-w, w)
                var y = rng.float(-h, h)
                var s = rng.float(15.0, 40.0)
                canvas.triangle((x, y + s), (x - s, y - s), (x + s, y - s))
        elif self.scene == "shaders":
            canvas.disable_stroke()
            canvas.fill(Rings())
            for _ in range(40):
                var x = rng.float(-w, w)
                var y = rng.float(-h, h)
                canvas.circle((x, y), rng.float(20.0, 80.0))
            canvas.filter(Smear())
        elif self.scene == "patterns" or self.scene == "tiles":
            canvas.disable_stroke()
            for i in range(40):
                var x = rng.float(-w, w)
                var y = rng.float(-h, h)
                var wall = Rectangle((x, y), 256, 240)
                var image = self.images[i % 2]
                if self.scene == "patterns":
                    canvas.fill(Pattern(image, width=32))
                    canvas.draw(wall)
                    continue
                with canvas.clip(wall):
                    var tx = Float64(Int((x - 128.0) / 32.0) - 1) * 32.0
                    while tx < x + 128.0:
                        var ty = Float64(Int((y - 120.0) / 32.0) - 1) * 32.0
                        while ty < y + 120.0:
                            canvas.image(image, (tx + 16, ty + 16), 32, 32)
                            ty += 32.0
                        tx += 32.0
        else:
            canvas.disable_stroke()
            for _ in range(300):
                var x = rng.float(-w, w)
                var y = rng.float(-h, h)
                with canvas.clip(Circle((x, y), 30)):
                    canvas.fill(Color.GREEN)
                    canvas.rectangle((x, y), 50, 50)
                    canvas.fill(Color.PURPLE)
                    canvas.circle((x + 20, y + 20), 20)


def main() raises:
    var settings = RunSettings.from_arguments(
        RunSettings(
            width=1920,
            height=1080,
            backend=RenderBackend.GPU,
            autoscale=Autoscale.OFF,
        )
    )
    var host = Slot(_Host[Bench]())
    var driver = _Driver.of[Bench](host.address())
    run_gpu(driver, "Bench (GPU)", settings, vsync=False)
    _ = driver^
    _ = host^
