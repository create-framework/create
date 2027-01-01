# Shaders

A shader is an effect of your own, worked out one pixel at a time: you write how to colour a single
pixel, and Create runs it for every pixel it covers. With one you can fill a shape with moving
rings, recolour a picture, or bend and tint everything drawn so far, like a ripple on water or the
scan lines of an old screen. This page explains how to write a shader, what it is told about each
pixel, and the three places to use one.

## Writing a shader

A shader is a struct that conforms to `Shader` and has one method, `color`. `color` is given a
`Pixel` and returns the colour that pixel should be, as a `Color32`:

```mojo
from create import *


@fieldwise_init
struct Rings(Shader):
    var time: Float32

    def color(self, pixel: Pixel) -> Color32:
        var distance = pixel.local.distance((0.5, 0.5))
        var wave = (sin(distance * 40 - self.time) + 1) / 2
        return Color32.MAGENTA.lerp(Color32.CYAN, wave)


struct Sketch(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas):
        pass

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.fill(Rings(Float32(app.time.elapsed * 3)))
        canvas.circle((0, 0), 150)


def main() raises:
    run[Sketch]()
```

Here each pixel's colour depends on how far it is from the middle of the circle, so the circle is
filled with rings of magenta and cyan, and since the distance is offset by the time, the rings move
outwards.

**A shader's settings are its fields.** `Rings` has a `time` field, and its `color` reads it. To
change a setting, build a new value: here a new `Rings` is built every frame, with the time so far.
The canvas keeps a copy of the shader each time it is drawn with, so two shapes drawn with different
settings each keep their own.

**`color` gives the same answer for the same pixel.** It takes `self` without `mut`, so it can't
change the shader's fields, and it can't count or remember the pixels it has seen. The canvas shades
many pixels at once, in no particular order, so a pixel's colour has to come from the shader's
fields and the `Pixel` alone.

## Numbers in a shader

**Use only 32-bit types in a shader:** `Float32`, `Point32`, `Vector32`, and `Color32`. The rest of
Create calculates in `Float64`, which holds a number to about 16 digits. A `Float32` takes half the
memory and holds about 7 digits, which is plenty for choosing a colour. It is also the kind of
number graphics cards are built for, which is where a shader [runs when it
can](#where-a-shader-runs). In practice:

- **A number field is a `Float32`.** The time so far is a `Float64`, so `Rings` is given
  `Float32(app.time.elapsed * 3)`, which rounds it. A number written out, such as the 2 in
  `Split(2)` below, needs nothing.
- **Points, vectors, and colours are `Point32`s, `Vector32`s, and `Color32`s.** They do everything a
  `Point`, a `Vector`, and a `Color` do. Name the type to turn one into the other, such as
  `Point32(app.input.mouse_position)` or `Color32(color)`. A `Color32` has the same red, green,
  blue, and alpha as the `Color`, each from 0 to 255: only its calculations are in `Float32`.
- **The maths functions follow what they are given.** `sin`, `lerp`, `smoothstep`, and the others
  give a `Float32` when given one, and so work as they do elsewhere.
- **Give `Color32` a channel as you calculated it.** `Color32(glow * 255, 0, 0)` rounds each number
  and keeps it from 0 to 255. Don't turn it into a `UInt8` yourself: `UInt8(glow * 255)` gives an
  unrelated number when `glow` is below 0 or above 1, and a different one on the graphics card than
  on the processor.
- **Channels can be fractions too.** `color.to_fractions()` gives the red, green, blue, and alpha
  from 0 to 1, as shaders in other languages have them, and `Color32.from_fractions(red, green,
  blue)` makes a colour from them. For a short sum, calculate with the colours themselves: `color *
  0.5` or `color + glow` (see [Adding and scaling light](colours.md#adding-and-scaling-light)).
- **A number written out takes the type of what it is used with,** as the 40 in `distance * 40`
  does. A variable that starts from one doesn't, so give it its type: `var brightness: Float32 =
  0.5`.

**A shader's fields are plain values:** numbers, `Bool`s, `Color32`s, `Point32`s, `Vector32`s, and
structs, `Array`s, or `Optional`s of them. A program whose shader has another kind of field, such as
a `List`, a `String`, an `Image`, a `Float64`, or a `Color`, doesn't compile, and the error names
the field. To work on an image, [filter it](#three-places-to-use-a-shader) rather than keeping it in
a field.

## What a shader knows about each pixel

A `Pixel` says where the pixel is and what is under it:

- **`position`** is where the pixel's centre is. For a fill, it is in the coordinates the shape was
  drawn in, so the effect moves and turns with the shape. For a background or a filter over the
  canvas, it is in the canvas's own coordinates, centred and y up, without the camera. For a filter
  over an image, it is in the image's coordinates, as if the image were drawn centred on `(0, 0)` at
  its own size.
- **`local`** is where the pixel is across what is being shaded, from `(0, 0)` at its bottom-left
  corner to `(1, 1)` at its top-right. For a fill, that is the shape's box, as for a
  [gradient](gradients.md#how-a-gradient-fits-a-shape): `local` gives the same pattern on shapes of
  any size, like the rings above. For a filter, it is the whole canvas or image.
- **`color`** is the colour of the **source** at this pixel: the image being filtered, or for a
  filter over the canvas, what was drawn before it.
- **`pixel.sample(point)`** reads the source at another point, in the same coordinates as
  `position`, blending the pixels around it. Reading a little to one side moves the picture; reading
  further away for some pixels than for others bends it. Past the source's edge, it reads the edge's
  colour.

**A fill has no source**, since nothing is under a shape until it is drawn, so a fill's `color` and
`sample` are `Color32.TRANSPARENT`. A fill makes its colours from `position`, `local`, and its
fields.

## Three places to use a shader

**As a fill**, a shader paints shapes and backgrounds as a colour or gradient does:
`canvas.fill(shader)`, `fill=shader` in a `Style` or `canvas.style`, and
`canvas.background(shader)`. As with a gradient, the fill colour is kept while the shader fills in
its place, the tint and opacity apply on top of the shader's colours, strokes and text ignore it,
and a shadow is cast in its own colour.

**Over an image**, `image.filter(shader)` gives a new image, each pixel the shader's colour for the
pixel of the image under it, and leaves the image as it was. It works like the image's built-in
filters (see [Filtering an image](../media/images.md#filtering-an-image)):

```mojo
# After the program, one colour for each pixel's alpha:
@fieldwise_init
struct Silhouette(Shader):
    var tone: Color32

    def color(self, pixel: Pixel) -> Color32:
        return self.tone.with(alpha=pixel.color.alpha)


# In `__init__`, building the `shadow` field from a `sprite`:
self.shadow = sprite.filter(Silhouette(Color32.BLACK))
```

**Over what is drawn**, `canvas.filter(shader)` shades every pixel of the canvas with the shader,
its source being everything drawn before the call. What is drawn after the call is drawn over the
result as usual, so to shade the whole frame, call it last:

```mojo
# After the program, red and blue pulled a little apart:
@fieldwise_init
struct Split(Shader):
    var amount: Float32

    def color(self, pixel: Pixel) -> Color32:
        var offset = Vector32(self.amount, 0)
        var red = pixel.sample(pixel.position + offset).red
        var blue = pixel.sample(pixel.position - offset).blue
        return Color32(red, pixel.color.green, blue)


# At the end of `update`:
canvas.filter(Split(2))
```

A filter replaces each pixel with the shader's colour rather than drawing over it, so a shader that
returns a transparent colour leaves a transparent pixel. It ignores the style, the camera, and the
transform, but keeps to a clip: inside `with canvas.clip(shape):` it shades only the pixels in the
shape. An offscreen canvas has `filter` too (see [Drawing into an
image](../media/images.md#drawing-into-an-image)).

## Where a shader runs

**A shader that fills a shape or the background, or filters the canvas, runs on the graphics card
when it can.** A graphics card works out thousands of pixels at once, so an effect that is far too
slow on the processor can run smoothly there. You write the shader the same way for both. It runs on
the graphics card when:

- the graphics card draws the program's frames, so `app.window.backend()` is `RenderBackend.GPU`
  (see [Running a program](../basics/programs.md#running-a-program))
- the card can run Mojo, and is like the one in the computer the program was built on
- what it shades covers at least as many pixels as a square of 16 by 16: for a smaller one, copying
  the pixels back would take longer than most shaders do on the processor

Everything else runs on the processor: tiny shapes, `image.filter`, and what is drawn into an
offscreen canvas, its filters included. So does a shader the graphics card turns out not to run.
Create prints why, and draws every shader on the processor from then on.

**Reading or saving the frame shades it again on the processor,** even when the graphics card shaded
it for the window. That goes for `canvas.color_at`, `canvas.snapshot`, `canvas.save_image`,
`canvas.save_screenshot`, and every frame of a recording. One `canvas.color_at` a frame is enough to
make a heavy shader as slow as it is without the card, so read or record with a cheaper shader.

**Only NVIDIA's cards have been tested so far,** and need driver version 580 or later. Mojo supports
some of AMD's cards and Apple silicon too, and Create tries them. Mojo doesn't support Intel's.

**`app.window.shader_backend()` says which of the two it is,** `RenderBackend.GPU` or
`RenderBackend.CPU`. A heavy shader can be a hundred times slower on the processor, so use it to
pick something cheaper there:

```mojo
# In `update`, with two shaders of your own:
if app.window.shader_backend() == RenderBackend.GPU:
    canvas.background(Clouds(time, detail=8))
else:
    canvas.background(Clouds(time, detail=2))
```

**The first shader pauses the program** for about a fifth of a second, while Create gets the
graphics card ready. To hide that, draw with a shader in the first frame.

**Colours can differ slightly between the two,** usually by 1 out of 255 at most, since each rounds
its sums its own way. So a saved image can differ slightly from the window. A shader that magnifies
a tiny difference can look quite different. The usual case is random numbers made by keeping only
the digits after the point of a large number, as in `x = sin(n) * 43758.5` followed by `x -
floor(x)`. Make them from whole numbers instead, which are the same everywhere:

```mojo
# After the program, a number from 0 to 1 for each whole x and y:
def random_at(x: Int32, y: Int32) -> Float32:
    var n = x * 374761393 + y * 668265263
    n = (n ^ ((n >> 13) & 0x7FFFF)) * 1274126177
    return Float32(n & 0xFFFF) / 65535
```

**An index past the end of an `Array` isn't caught on the graphics card.** The shader reads whatever
is in memory there, so it draws wrong colours and says nothing. The processor stops the program and
names the line, so try a new shader with `--cpu` before you share it. To have the graphics card
check too, which is slower, build the program with `mojo build -D ASSERT=all`.

**A shader that crashes the graphics card** leaves it unable to run any other until the program is
started again. If `create watch` runs the program, start that again too.

**A maths function given a `Float64` doesn't compile for the graphics card,** and the error says so.
`sin(1)` is one, since a number written out on its own counts as a `Float64`: write
`sin(Float32(1))`. Making a `Point` or a `Vector`, or calculating with a `Color`, doesn't compile
either: use a `Point32`, a `Vector32`, or a `Color32`. You see the error only when you build on a
computer whose graphics card runs Mojo, so check for it if you share a shader's code. A shader used
only with `image.filter` isn't compiled for the graphics card, so it doesn't get the error. One used
with a canvas does get it, even on an offscreen canvas, which always shades on the processor.

## How fast a shader runs

**A shader runs for every pixel it covers, every frame it is drawn.** These are whole frames of 1920
by 1080 pixels, on a computer with 6 cores and 12 threads and an NVIDIA RTX 2070. A frame has about
17 ms at 60 frames a second:

| Shader | On the graphics card | On the processor |
|---|---|---|
| A simple one as the background, like the rings above | 3.6 ms | 7.1 ms |
| A heavy one as the background, with 240 `sin` and `cos` calls a pixel | 3.8 ms | 360 ms |
| A simple one as a filter over the canvas | 9 ms | 15 ms |
| The heavy one as a filter over the canvas | 10 ms | 360 ms |

On the graphics card, most of that time goes on copying the finished pixels, so a heavier shader
costs little more. A filter costs more than a background, since the frame has to be copied back
before the shader can read it. On the processor, Create spreads the work over its cores, but a
shader over a large window is still the most expensive thing a frame can draw. So for a program that
filters the canvas, or that should run well without a supported card:

- Shade only what needs it: a fill shades only the pixels inside the shape.
- For an effect over the whole screen, draw into a smaller [offscreen
  canvas](../media/images.md#drawing-into-an-image), filter that, and draw its snapshot scaled up. A
  canvas of half the width and height has a quarter of the pixels.
- Filter an image once, when it changes, and keep the result, rather than every frame.
- Keep `color` short: work out in `__init__`, or when building the shader, what doesn't change from
  pixel to pixel, and keep it in a field.

See [lib/examples/shaders](../../../lib/examples/shaders/main.mojo).
