# Images

An image is a picture loaded from a file, such as a character's sprite, a background, or a tile, or
one the program makes itself. This page explains how to load and draw images, and how to draw
shapes, text, and gradients into an image of your own. Building an image one pixel at a time is in
[Pixels](../drawing/pixels.md#building-an-image-pixel-by-pixel), and animating a sprite sheet in
[Animations](../motion/animations.md).

## Drawing an image

An `Image` is loaded once, in `__init__`, kept as a field, and drawn with `canvas.image`:

```mojo
from create import *


struct Sprites(Program):
    var player: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.player = Image.load("assets/player.png")

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.background(Color.WHITE)
        canvas.image(self.player, (-200, 0))  # at its own size
        canvas.image(self.player, (0, 0), 128, 128)  # stretched to 128 by 128
        with canvas.style(tint=Color.RED, opacity=0.5):
            canvas.image(self.player, (200, 0))  # reddened, half transparent


def main() raises:
    run[Sprites]("Sprites")
```

- **`Image.load(path)`** reads a PNG, JPEG, or BMP file. A relative path is relative to the source
  file that makes the call (see [File paths](../data/files.md#file-paths)). An error reading or
  decoding an image includes its absolute path. A BMP whose alpha is 0 in every pixel loads opaque:
  most programs write a 32-bit BMP's fourth byte as 0 without meaning it as transparency.
- **`canvas.image(image, position)`** draws the image centred on `position`, like every shape, one
  unit per image pixel. `canvas.image(image, position, width, height)` stretches it to that size.
  Either way it is the right way up, even though y increases upwards.
- **It is a render call like any other:** the transform turns, scales, and mirrors it, the camera
  places it, and the style's `tint`, `opacity`, `blend_mode`, and shadow apply (an image casts the
  shadow of its opaque pixels). Fill and stroke don't apply. See [Style](../drawing/style.md).
- `image.width()` and `image.height()` are its size in pixels, `Image.solid(width, height, color)`
  is an image of one colour, and `image.resize(width, height)` returns a resized copy. Resizing
  takes each new pixel from the nearest old one, so pixel art stays crisp rather than blurring. A
  negative width or height stops the program. A width or height of 0 gives an empty image.
- An `Image` is an asset: copying one is cheap, since copies share their pixels, and drawing one
  costs no copy either (see [Assets and playheads](../basics/programs.md#assets-and-playheads)). An
  image not drawn for 120 frames is dropped from the renderer's cache, so drawing a fresh image
  every frame, such as a snapshot, doesn't make memory use keep growing.

See [lib/examples/images](../../../lib/examples/images/main.mojo).

**A sprite is an image and a position of your own.** Keep the `Image` in a field of the thing it
shows, beside that thing's `position`, and draw it there with `canvas.image` every frame. Many
sprites of one image share its pixels, so each enemy can keep a copy of the same image. To turn a
sprite, draw it inside a `canvas.transform` block (see
[Transforms](../math/transforms.md#transforming-what-you-draw)):

```mojo
# In `update`, with a `ship` field that has an `image`, a `position` and a `heading` in radians.
with canvas.transform():
    canvas.translate(Vector(self.ship.position))
    canvas.rotate(self.ship.heading)
    canvas.image(self.ship.image, (0, 0))  # centred on the ship, turned with it
```

An image in a user interface, such as a logo above a menu, is a `Picture`, a widget a `UI` lays out
with the others (see [Widgets](../ui/widgets.md#the-widgets)).

## Drawing into an image

An **offscreen canvas** is a canvas that draws into an image of its own rather than onto the screen.
Build one with `Canvas(width, height, pixel_scale=1.0, antialiasing=Antialiasing.MEDIUM)`. It has
every render call and `with` block that a frame's canvas has, so draw into it as usual. Then read
the result back with `snapshot`, which gives an `Image`, or with `color_at` (see [Reading the
screen](../drawing/pixels.md#reading-the-screen)). It is the way to draw shapes, text, and gradients
into an image, such as a badge, a label, or a texture made once and drawn many times:

```mojo
# In `__init__`, or anywhere else:
var badge = Canvas(64, 64)
badge.fill(Color.YELLOW)
badge.circle((0, 0), 30)
badge.text("1", (0, 0))
var icon = badge.snapshot()  # an Image, drawn later with canvas.image(icon, position)
```

Build one anywhere, `__init__` included, and keep it as a field to draw into across frames. See
[lib/examples/offscreen](../../../lib/examples/offscreen/main.mojo).

- **It has a colour scheme of its own**, `ColorScheme.light()` unless you give it one, whatever the
  frame canvas's scheme is. Its starting stroke and text, and every `ColorRole` drawn on it, take
  their colours from that scheme. To draw in the frame's scheme, such as under `--dark`, pass it in:
  `Canvas(64, 64, color_scheme=canvas.color_scheme())`.
- **It starts transparent**, and is never cleared automatically. Its coordinates are the usual ones:
  the origin at its centre, and y increasing upwards.
- **It is always drawn on the CPU**, whatever the program's backend, though the `Image` it gives can
  be drawn by either.
- **Reading it bakes in the drawing:** each read draws everything drawn since the last read into the
  canvas's own pixels, and then forgets those drawing calls. So a canvas kept for a long time
  doesn't keep growing, and what is drawn after a read lands on top of what is there. Read it when
  something has changed, rather than every frame regardless.
- **`pixel_scale` fixes its sharpness:** it is how many pixels the canvas has per unit.
  `snapshot(pixel_scale=canvas.pixel_scale())` reads its pixels as they are, and any other scale
  resizes them, taking each new pixel from the nearest old one. Choose a fixed `pixel_scale` rather
  than taking it from the frame's canvas in `__init__`, since the window's size can change while the
  program runs (see [The window's size](../basics/programs.md#the-windows-size)).
- **[`save_image` and `save_screenshot`](capture.md#saving-images) save what it has drawn so far**,
  as on the frame's canvas. `save_screenshot` writes the canvas's pixels at its own `pixel_scale`,
  with their alpha, and `save_image` keeps the alpha only with `transparent=True`. The `autoclear`
  setting has no effect on an offscreen canvas.
- **Each one keeps its own caches** of the letters and images drawn into it (the fonts themselves
  are shared). So a few canvases kept for the whole run are cheap, but a new one for every object
  every frame is not.
