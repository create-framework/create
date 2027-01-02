# PixelBuffer

```mojo
struct PixelBuffer
```

Pixels to change one at a time, and to show as an `Image`.

The mutable half of an image: `set_pixel` writes a pixel and `pixel` reads
one back. An `Image` never changes, so this is where one is built pixel by
pixel, and `PixelBuffer(image)` is where one is changed, in a copy of its
pixels. `snapshot` gives the pixels so far as an `Image` and leaves the
buffer to be changed further. `Image(buffer^)` takes the pixels over
without copying them, for a buffer that is finished with.

```mojo
# In `__init__`: a picture with its top-left pixel turned red.
var pixels = PixelBuffer(Image.load("hero.png"))
pixels.set_pixel(0, 0, Color.RED)
self.hero = Image(pixels^)
```

Image coordinates, as `Image.pixel`: column `x` of row `y`, counted from
the top-left corner, y down, not the canvas's screen space. Off the
buffer, reads are transparent and writes do nothing. A new buffer is
transparent.

Implements `Deinitable`, `Movable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, width: Int, height: Int)
```

A transparent buffer. Both dimensions must be 0 or more and their RGBA byte count must fit in an Int. Otherwise the program stops.

```mojo
@staticmethod
def __init__(out self, image: Image)
```

A copy of `image`'s pixels, to change. `image` stays as it is.

## Methods

### `width`

```mojo
def width(self) -> Int
```

The buffer's width in pixels.

### `height`

```mojo
def height(self) -> Int
```

The buffer's height in pixels.

### `snapshot`

```mojo
def snapshot(self) -> Image
```

The pixels so far as an `Image`, as `canvas.snapshot` gives what is drawn so far. The image has a copy of the pixels, so the buffer can be changed further without changing the image.

```mojo
# In `update`, with a `pixels: PixelBuffer` and a `picture: Image`
# field: Space adds a pixel, shown at once.
if app.input.just_pressed(Key.SPACE):
    self.pixels.set_pixel(8, 8, Color.RED)
    self.picture = self.pixels.snapshot()
canvas.image(self.picture, (0, 0))
```

Each snapshot copies every pixel. Take one when the pixels have
changed, and keep it in a field, rather than one every frame.

### `pixel`

```mojo
def pixel(self, x: Int, y: Int) -> Color
```

The pixel in column `x` of row `y`, counted from the top-left corner. Outside the buffer it is `Color.TRANSPARENT`.

### `pixel_index`

```mojo
def pixel_index(self, point: Point, *, drawn_at: Point) -> Tuple[Int, Int]
```

The column and row of the pixel under `point` when the buffer's image is drawn centred on `drawn_at` at its own size, as `canvas.image(image, drawn_at)` draws it: the `x` and `y` that `pixel` takes. A point outside the buffer gives a column or a row outside it too.

`point` is in the units the image was drawn in: under a transform,
pass `canvas.to_local(app.input.mouse_position)` rather than the
mouse position itself.

```mojo
def pixel_index(
    self,
    point: Point,
    *,
    drawn_at: Point,
    width: Number,
    height: Number,
) -> Tuple[Int, Int]
```

The column and row of the pixel under `point` when the buffer's image is drawn centred on `drawn_at`, stretched to `width` by `height`, as `canvas.image` draws it: the `x` and `y` that `pixel` takes.

```mojo
# In `update`, with a `buffer: PixelBuffer` field drawn 400 by 400:
var (x, y) = self.buffer.pixel_index(
    app.input.mouse_position, drawn_at=(0, 0), width=400, height=400
)
self.buffer.set_pixel(x, y, Color.RED)
```

A point outside the buffer gives a column or a row outside it too,
counted on in pixels of the same size, so a brush whose middle is off
the edge still reaches the pixels it covers. When the width or height
is 0 or less, or a number is NaN, nothing is drawn to be under the
point, and it is `(-1, -1)`. Each pixel covers its left and top edges
but not its right and bottom ones.

### `set_pixel`

```mojo
def set_pixel(mut self, x: Int, y: Int, color: Color)
```

Replace the pixel in column `x` of row `y`, counted from the top-left corner. Outside the buffer it does nothing.
