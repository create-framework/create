# Pixels

A pixel is one of the tiny squares of colour a screen, or an image, is made of. Most programs never
need to think about them: they draw shapes, text, and images, and Create works out the pixels. Some
programs do need them, though: a colour picker reads the colour under the mouse, a feedback effect
draws the last frame back into the next, and a generated texture is built one pixel at a time. This
page explains how to read back what has been drawn and how to build an image pixel by pixel.

## Reading the screen

`canvas.color_at(position)` returns the `Color` at a point. `canvas.snapshot()` returns an `Image`
of the screen, and `snapshot(region)` an image of part of it; both snapshots take an optional
`pixel_scale=`. All three read what the frame has drawn **so far**. A colour picker:

```mojo
from create import *


struct Picker(Program):
    var spectrum: Gradient

    def __init__(out self, mut app: App, mut canvas: Canvas):
        var spectrum = Gradient.linear(
            Color.RED, Color.YELLOW, Color.GREEN, Color.BLUE,
            direction=Vector.RIGHT,
        )
        self.spectrum = spectrum

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        canvas.fill(self.spectrum)
        canvas.rectangle((0, 50), 500, 150)
        var picked = canvas.color_at(app.input.mouse_position)
        canvas.fill(picked)
        canvas.rectangle((0, -120), 100, 100)  # the colour under the mouse


def main() raises:
    run[Picker]("Picker")
```

Reading works the same on both backends: the frame so far is drawn again on the CPU, as
[`save_image`](../media/capture.md#saving-images) does. See
[lib/examples/pixels](../../../lib/examples/pixels/main.mojo).

- **Positions are in screen space**, not world space: the transform and camera don't apply (see
  [Coordinates](../basics/coordinates.md#screen-world-and-local-space)). So
  `canvas.color_at(app.input.mouse_position)` reads the colour under the mouse as it is. A
  snapshot's region is always upright, and a turned `Rectangle` stops the program. Reading off the
  screen gives transparent.
- **A snapshot is sized by the design:** it is the design size times `pixel_scale` (1 by default),
  without the letterbox bars. So `snapshot()` drawn back with `canvas.image(shot, (0, 0),
  canvas.width(), canvas.height())` lines up exactly, which is how a feedback effect works: each
  frame draws the last one back in, slightly changed (see
  [lib/examples/feedback](../../../lib/examples/feedback/main.mojo)).
  `pixel_scale=canvas.pixel_scale()` gives the window's own pixels instead.
- **A snapshot is an image like any other,** so the image filters apply to it:
  `canvas.snapshot().blur(12)` is the frame so far, blurred, such as a backdrop to draw behind a
  menu (see [Filtering an image](../media/images.md#filtering-an-image)).
- **Many reads cost one:** the frame is drawn again only when something new has been drawn since the
  last read, so many `color_at` calls in a row cost the same as one. Drawing the frame again takes
  about as long as drawing a frame on the CPU, which is fine for picking a colour, a snapshot, or a
  feedback effect. Read once per frame, though, rather than once for every object.
- **With `canvas.disable_autoclear()`**, the screen keeps the drawing of earlier frames, and reads
  see it too. On the GPU backend, the first read in a frame then waits for the graphics card to hand
  over the last frame's pixels. Frames that read nothing don't wait.

## Building an image pixel by pixel

**An `Image` never changes** once it is made, like every asset (see [Assets and
playheads](../basics/programs.md#assets-and-playheads)): `image.pixel(x, y)` reads one of its
pixels, but nothing writes them. To build an image pixel by pixel, start with a `PixelBuffer`, which
begins transparent, and set its pixels with `set_pixel(x, y, color)` (and read them back with
`pixel(x, y)`). Then turn it into an image with `Image(buffer^)`, which takes the pixels over
without copying them. The buffer's width and height must each be 0 or more. A negative size stops
the program.

```mojo
# In `__init__`: an 8 by 8 chessboard.
var buffer = PixelBuffer(8, 8)
for y in range(8):
    for x in range(8):
        if (x + y) % 2 == 0:
            buffer.set_pixel(x, y, Color.BLACK)
var board = Image(buffer^)
```

Pixels are counted in **image coordinates**, which work differently from the rest of Create: the
origin is the image's top-left pixel, y increases *downwards*, and x and y are whole numbers
(`Int`), one per pixel. This is the one place a position is two numbers rather than a `Point`, since
a pixel of an image is not a point on the screen. Reading off the image gives transparent, and
writing off it does nothing.

**To keep changing the pixels while you show them,** keep the `PixelBuffer` in a field and draw
`buffer.snapshot()`, an image of the pixels so far. `Image(buffer^)` uses the buffer up, while
`snapshot` copies the pixels and leaves the buffer as it was. Each snapshot is a new image, so take
one when the pixels have changed and keep it in a field, rather than taking one every frame:

```mojo
# In `update`, with a `buffer` and a `picture` field, and a `random` field: Space adds a dot.
if app.input.just_pressed(Key.SPACE):
    var x = self.random.int(0, self.buffer.width())
    var y = self.random.int(0, self.buffer.height())
    self.buffer.set_pixel(x, y, Color.RED)
    self.picture = self.buffer.snapshot()
canvas.image(self.picture, (0, 0))
```

**To change an image's pixels,** such as those of one loaded from a file, copy them into a buffer
with `PixelBuffer(image)`. The image stays as it was:

```mojo
# In `__init__`, with a `cutout` field: a picture with its white pixels made transparent.
var pixels = PixelBuffer(Image.load("assets/hero.png"))
for y in range(pixels.height()):
    for x in range(pixels.width()):
        if pixels.pixel(x, y) == Color.WHITE:
            pixels.set_pixel(x, y, Color.TRANSPARENT)
self.cutout = Image(pixels^)
```

**To read the pixel under the mouse**, give `image.pixel` the point and where you drew the image:
the same position, width, and height you gave `canvas.image`. It works out the image coordinates for
you. Off the image the pixel is transparent, so one test covers both an empty pixel and the mouse
being elsewhere:

```mojo
# In `update`, with an `image` field drawn as `canvas.image(self.image, (0, 0), 200, 200)`:
var color = self.image.pixel(
    app.input.mouse_position, drawn_at=(0, 0), width=200, height=200
)
if color.alpha > 0:
    canvas.background(color)
```

For an image drawn at its own size, leave out the width and height. For one drawn under a transform,
pass `canvas.to_local(app.input.mouse_position)` instead of the mouse position.

**To paint where the mouse is**, `buffer.pixel_index(point, drawn_at=…)` gives the column and row of
the pixel under a point, for a `PixelBuffer` whose image you drew there. It takes the same position,
width, and height as `image.pixel`, and an `Image` has it too. Off the image, the column or the row
is outside it, where `set_pixel` does nothing:

```mojo
# In `update`, with a `buffer` of 32 by 32 pixels and a `picture` field: hold the mouse to paint.
if app.input.is_pressed(Mouse.LEFT):
    var (x, y) = self.buffer.pixel_index(
        app.input.mouse_position, drawn_at=(0, 0), width=640, height=640
    )
    self.buffer.set_pixel(x, y, Color.RED)
    self.picture = self.buffer.snapshot()
# Each pixel of the buffer as a hard-edged block.
canvas.image(self.picture, (0, 0), 640, 640, scaling=ImageScaling.SHARP)
```

Shapes, text, and gradients go into an image through an offscreen `Canvas` instead (see [Drawing
into an image](../media/images.md#drawing-into-an-image)).
