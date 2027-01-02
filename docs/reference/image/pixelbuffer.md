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

### `set_pixel`

```mojo
def set_pixel(mut self, x: Int, y: Int, color: Color)
```

Replace the pixel in column `x` of row `y`, counted from the top-left corner. Outside the buffer it does nothing.
