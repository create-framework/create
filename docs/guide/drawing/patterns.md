# Patterns and image fills

A shape can be filled with an image as well as with a colour or a gradient: bricks repeated across a
wall, planks across a floor, or a photo inside a circle. This page explains how to repeat an image
as a pattern, how the tiles line up from one shape to the next, how to fill a shape with one image,
and how both combine with the rest of the style.

## Filling with a pattern

A `Pattern` is an image repeated in tiles. `canvas.fill(pattern)` fills every shape drawn after it
with the pattern, as `canvas.fill(color)` fills them with a colour, and `canvas.background(pattern)`
covers the screen with it. Build the pattern once in `__init__` and keep it as a field:

```mojo
from create import *


struct Wall(Program):
    var bricks: Pattern

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var brick = Image.load("assets/brick.png")
        self.bricks = Pattern(brick, width=32)  # each tile 32 units wide

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.background(Color(150, 200, 240))
        canvas.disable_stroke()
        canvas.fill(self.bricks)
        canvas.rectangle((0, -100), 600, 200)


def main() raises:
    run[Wall]("Wall")
```

A **tile** is the whole image. Its size is set when the pattern is built:

- `Pattern(image)` makes each tile the image's own size: one unit for each of its pixels, the size
  `canvas.image` draws it.
- `Pattern(image, width=32)` makes each tile 32 units wide, and as tall as the image's proportions
  say. `height=` alone works the same way the other way round.
- `Pattern(image, width=32, height=16)` stretches the image to fit both.
- A width or height of 0 or less stops the program, and so does an image with no pixels.

## How tiles line up

**Tiles are placed by the world, not by the shape.** The first tile starts at the origin, `(0, 0)`,
and the tiles repeat every `width` and `height` from there, in every direction. Each shape shows the
tiles that lie under it, wherever it is. So two walls drawn side by side line up exactly, as if they
were one wall:

```mojo
# In `update`, with `bricks` built as above:
canvas.fill(self.bricks)
canvas.rectangle((-150, 0), 300, 200)
canvas.rectangle((150, 0), 300, 200)  # its bricks carry on from the first wall's
```

The tiles follow the transform, like everything a render call draws. A shape drawn inside a
`canvas.transform` block takes its tiles with it as it moves, turns, or scales, so a moving platform
keeps its texture rather than sliding over it:

```mojo
# In `update`, `self.offset` being a `Vector`, how far the platform has moved:
canvas.fill(self.bricks)
with canvas.transform(Transform(translation=self.offset)):
    canvas.rectangle((0, 0), 160, 32)  # the bricks move with the platform
```

A shape's own `rotation` turns its tiles with it, about its centre:

```mojo
# In `update`, `self.angle` being a `Float64`:
canvas.fill(self.bricks)
canvas.draw(Rectangle((100, 0), 64, 64, rotation=self.angle))  # the bricks turn with the block
```

This is where a pattern differs from a [gradient](gradients.md), which stretches over each shape's
own bounding box.

## Filling with an image

`canvas.fill(image)` fills shapes with one image rather than repeating it, such as a photo inside a
circle:

```mojo
# In `update`, `self.photo` being an `Image`:
canvas.fill(self.photo)
canvas.circle((0, 0), 100)
```

**The image covers each shape's bounding box**, the box a gradient spans: it is scaled until it
reaches both of the box's edges, keeps its proportions, and is centred on the box. Whatever reaches
past the box along one side is cut off, as a photo in a frame of another shape is. So a square photo
in a wide rectangle loses some of its top and bottom, and one in a circle shows its middle. The
image moves and turns with the shape, and every shape gets the whole image, whatever its size. To
repeat an image instead, fill with a `Pattern`.

## Patterns and the rest of the style

- In `Style` and `canvas.style`, `fill=` takes a pattern or an image, as `canvas.fill` does.
- While a pattern or an image is set, it fills in place of the fill colour, which is kept.
  `fill(color)` removes it, while `disable_fill()` and `enable_fill()` keep it.
- `tint` and `opacity` apply to it, as to `canvas.image`: a red tint reddens the image, and an
  opacity of 0.5 makes it half transparent. Transparent pixels in the image show what is behind the
  shape.
- A pattern only fills. Strokes, lines, curves, and text ignore it, and a shadow is still cast in
  the shadow's own colour.
- `background(pattern)` starts its tiles at the centre of the screen and ignores the camera, as
  `background(gradient)` does. `background(image)` covers the whole screen with one image. Either is
  drawn over the frame's clear (see [The background](canvas.md#the-background)), so where the image
  is transparent the clear colour shows through. To scroll a pattern with the world, fill a
  rectangle with it instead.

## Smoothing, and drawing a pattern small

**Each pixel blends the four pixels of the image nearest to it**, so an image drawn larger than its
own size comes out smooth rather than in blocks. For pixel art, call
`canvas.image_scaling(ImageScaling.SHARP)` to keep the blocks, in a pattern, an image fill, or a
background, as it does for `canvas.image` (see [Smooth or
sharp](../media/images.md#smooth-or-sharp)). Drawn much smaller than its own size, a tile has no
such help: its fine detail falls between the screen's pixels, and shimmers as the shape moves. Keep
a pattern's tiles at roughly the size the image was made for.
