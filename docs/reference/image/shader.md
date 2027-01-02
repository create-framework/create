# Shader

```mojo
trait Shader
```

A program's own effect, worked out one pixel at a time: a struct whose `color` method gives the colour of each pixel it shades.

```mojo
from create import *


@fieldwise_init
struct Ripple(Shader):
    var time: Float32
    var center: Point32

    def color(self, pixel: Pixel) -> Color32:
        var d = pixel.position.distance(self.center)
        var offset = sin(d / 8 - self.time * 4) * 3
        return pixel.sample(pixel.position + Vector32(offset, offset))
```

A shader is used in three places:

- **On an image:** `image.filter(shader)` gives a new image, each of
  its pixels the shader's colour for the pixel of `image` under it.
- **As a fill:** `canvas.fill(shader)`, `Style(fill=shader)`, and
  `canvas.background(shader)` paint a shape, or the whole background,
  with it, as a `Gradient` does.
- **Over what is drawn:** `canvas.filter(shader)` shades everything
  drawn so far on the canvas.

**A fill, a background, or a filter over the canvas runs on the graphics
card** when the card draws the frames and can run Mojo;
`app.window.shader_backend()` says whether it can. Tiny shapes and
`image.filter` run on the CPU. The shader is written the same way for both.

**Use only 32-bit types in it:** `Float32`, `Point32`, `Vector32`, and
`Color32`, and `Noise32` for noise. A shader calculates in `Float32`, the precision graphics cards
work in, so a `Pixel` holds these types too. The maths functions, such as
`sin`, give a `Float32` for a `Float32`. Given a `Float64`, or a number
written out on its own, they don't compile for a graphics card.

**Its settings are its fields.** Build a new value whenever they change,
such as every frame for a shader that moves with time:
`canvas.filter(Ripple(Float32(app.time.elapsed), (0, 0)))`, which rounds
the time, a `Float64`, to a `Float32`.
The canvas keeps a copy of the value when it is drawn with, so two
shapes drawn with different settings each keep their own.

**Its fields are plain values:** numbers, `Bool`s, `Color32`s,
`Point32`s, `Vector32`s, `Noise32`s, and structs, `Array`s, or `Optional`s of them. A
`List`, a `String`, or an `Image` holds its contents elsewhere in memory,
where a graphics card couldn't read them, so a shader with such a field
doesn't compile. Nor does one with a `Float64`, a `Point`, a `Vector`, a
`Noise`, or a `Color`: `Color32(color)` makes a `Color32` from a `Color`. To read an
image, filter it, and call `pixel.sample`.

**`color` takes `self` read only,** since the canvas shades many pixels
at once. It has to give a pixel's colour from the
shader's fields and the `Pixel` alone, the same colour every time.

Implements `Copyable`, `Deinitable`, `Movable`.

## Methods

### `color`

```mojo
def color(self, pixel: Pixel) -> Color32
```

The colour of `pixel`, which `Pixel` describes.
