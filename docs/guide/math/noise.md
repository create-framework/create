# Noise

Random numbers jump: each one has nothing to do with the last. That is right for scattering stars,
but wrong for the outline of a range of hills, the drift of a cloud, or the wobble of a hand-drawn
line, where each value should be close to its neighbours. **Noise** gives values that vary randomly
but smoothly. This page explains how to use it and how to shape it.

## Random numbers and noise side by side

Stars scattered by a `Random`, and hills drawn from `Noise`, scrolling by:

```mojo
from create import *


struct Hills(Program):
    var stars: List[Point]
    var noise: Noise

    def __init__(out self, mut app: App, mut canvas: Canvas):
        var random = Random(7)
        var stars = List[Point]()
        for _ in range(60):
            stars.append(Point(random.float(-640, 640), random.float(0, 360)))
        self.stars = stars^
        self.noise = Noise(7, feature_size=300)

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.background(Color(20, 24, 48))
        canvas.disable_stroke()
        canvas.fill(Color.WHITE)
        for star in self.stars:
            canvas.circle(star, 2)
        var scroll = app.time.elapsed * 100
        canvas.stroke(Color(60, 140, 80), 6)
        var x = canvas.left()
        while x < canvas.right():
            var height = self.noise.at(Point(x + scroll, 0)) * 300
            canvas.line((x, canvas.bottom()), (x, canvas.bottom() + height))
            x += 6


def main() raises:
    run[Hills]("Hills")
```

The hills are a row of thin vertical lines, each as tall as the noise at its x position. Because
nearby positions give nearby values, the tops of the lines form a smooth, rolling outline. Had each
height come from a `Random`, the outline would be a jagged mess.

## Reading noise

Think of noise as a landscape that already exists, spread out in every direction: `at(...)` reads
the height of the landscape at a point. It gives a value from 0 to 1, and it comes in three forms:

- **`noise.at(x)`** reads along a line: a value that wanders smoothly as `x` moves. Pass the time as
  `x` for something that drifts over time, such as a flickering light's brightness.
- **`noise.at(position)`** reads over a flat plane, for terrain, a texture, or a direction that
  changes from place to place.
- **`noise.at(position, time)`** reads the plane as it slowly changes over time, for clouds that
  shift and churn.

The same input always gives the same value, so reading noise changes nothing, and asking twice gives
the same answer. That also means a `Noise` can be copied freely, and each copy is the same
landscape.

To use the value for something other than 0 to 1, scale it: `noise.at(x) * 300` is a height from 0
to 300, and `lerp(-20, 20, noise.at(x))` an offset from -20 to 20 (see
[Interpolation](interpolation.md)).

## Seeds

Like a `Random`, a `Noise` is built from a **seed**, a number that decides which landscape you get.
`Noise(seed)` gives the same landscape every time for the same seed, and `Noise()` takes its seed
from the clock, so the landscape differs every time the program runs. `noise.seed()` gives the seed
back, to build the same landscape again.

## Shaping noise

**`feature_size`** is the size of the landscape's features: roughly how far apart its hills are, in
the units you pass to `at`. `Noise(feature_size=120)` makes hills about 120 units across. A larger
feature size gives broad, gentle shapes; a smaller one, busy, tightly packed ones.

`feature_size` stretches only positions, not time. To make `at(position, time)` change faster or
more slowly, scale the time you pass in: `noise.at(position, app.time.elapsed * 0.3)` changes at
less than a third of the speed.

**Detail.** Noise is built in layers, called **octaves**: a broad first layer for the overall shape,
then layers of finer and finer detail on top, each fainter than the last, as a coastline has bays,
then coves within the bays, then rocks within the coves.

- `octaves` is how many layers there are, 4 by default. One octave gives smooth, blobby shapes, and
  more add finer detail.
- `falloff` is how strong each layer is compared with the one before it, 0.5 by default, so each
  layer is half as strong as the last. A larger falloff makes the detail rougher and more prominent.

`noise.feature_size()`, `noise.octaves()`, and `noise.falloff()` read these settings back.

Fewer than one octave, or a `falloff` or `feature_size` that isn't a finite number more than 0,
stops the program.

```mojo
# In `__init__`:
var smooth = Noise(7, octaves=1, feature_size=200)  # gentle, rounded hills
var rocky = Noise(7, octaves=6, falloff=0.6, feature_size=200)  # craggy, detailed hills
```

Adding the layers together evens them out, so noise values gather around 0.5 and seldom reach 0
or 1. For more contrast, stretch them with `smoothstep`, such as `smoothstep(value, 0.3, 0.7)`,
which spreads the values between 0.3 and 0.7 across the whole range from 0 to 1 (see
[Interpolation](interpolation.md#smoothstep)).

## Noise in a shader

A [shader](../drawing/shaders.md) colours every pixel of what it covers, which makes it the way to
fill a shape or the whole window with noise, such as drifting clouds. A shader calculates in
`Float32`, so it uses a `Noise32`, which is a `Noise` in every other way: the same seed and settings
give the same landscape. Keep it as a field of the shader, and build it once, since building one
takes far longer than reading it:

```mojo
from create import *


@fieldwise_init
struct Clouds(Shader):
    var noise: Noise32
    var time: Float32

    def color(self, pixel: Pixel) -> Color32:
        var cover = self.noise.at(pixel.position, self.time)
        return Color32.BLUE.lerp(Color32.WHITE, smoothstep(cover, 0.4, 0.7))


struct Sky(Program):
    var clouds: Clouds

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.clouds = Clouds(Noise32(7, feature_size=200), 0)

    def update(mut self, mut app: App, mut canvas: Canvas):
        self.clouds.time = Float32(app.time.elapsed * 0.2)
        canvas.background(self.clouds)


def main() raises:
    run[Sky]("Clouds")
```

`Noise32(noise)` makes one from a `Noise` the program already has, so that what a shader draws and
what the program calculates, such as a hill and the height of a ball on it, come from the same
landscape.
