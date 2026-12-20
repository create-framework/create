# Image

```mojo
struct Image
```

An RGBA image, row-major, 8 bits per channel: an asset, never changed once made.

Decoded once at load (`Image.load` picks a BMP, PNG, or JPEG decoder by
file extension), and blitted many times afterwards. `Image(buffer^)`
takes over the pixels of a `PixelBuffer`, the way to build one pixel by
pixel; `Image.solid` and `Image.from_rgba` build one without a file, and
`resize` returns a resampled copy. `pixel` reads one pixel, by its column
and row or under a point where the image is drawn. Since nothing
changes an image, a backend's cached copy of one is never stale.

Deliberately not a render type: `_raster.blit_image` takes a pixel pointer
with a width and a height rather than this struct, so the image decoders
stay out of the render path and the rasteriser is written against no layout
but its own.

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, var pixels: PixelBuffer)
```

An image of `pixels`, which it takes over without copying.

### `solid`

```mojo
@staticmethod
def solid(width: Int, height: Int, color: Color) -> Self
```

A `width` x `height` image every pixel of which is `color`. The same size rules as `PixelBuffer` apply.

### `from_rgba`

```mojo
@staticmethod
def from_rgba(width: Int, height: Int, data: List[UInt8]) -> Self
```

A `width` x `height` image of `data` in RGBA bytes, row by row from the top-left corner. Bytes past `width * height * 4` are ignored.

The same size rules as `PixelBuffer` apply. If `data` is shorter
than the required byte count, the program stops.

### `load`

```mojo
@staticmethod
def load(path: String) raises -> Self
```

Load an image file. Supports BMP, PNG, and JPEG.

A relative `path` is resolved against the directory of the calling
source file, not the working directory, so
`Image.load("assets/hero.png")` finds the file beside the program
wherever it is run from. If the file cannot be read or decoded,
the error names its absolute path.

A BMP whose alpha is 0 in every pixel loads opaque: most programs
write a 32-bit BMP's fourth byte as 0 without meaning it as
transparency.

## Methods

### `width`

```mojo
def width(self) -> Int
```

The image's width in pixels.

### `height`

```mojo
def height(self) -> Int
```

The image's height in pixels.

### `pixel`

```mojo
def pixel(self, x: Int, y: Int) -> Color
```

The pixel in column `x` of row `y`, counted from the top-left corner: image coordinates, unlike the canvas's. Outside the image it is `Color.TRANSPARENT`.

```mojo
def pixel(self, point: Point, *, drawn_at: Point) -> Color
```

The pixel under `point` when the image is drawn centred on `drawn_at` at its own size, as `canvas.image(image, drawn_at)` draws it. Outside the image it is `Color.TRANSPARENT`.

`point` is in the units the image was drawn in: under a transform,
pass `canvas.to_local(app.input.mouse_position)` rather than the
mouse position itself.

```mojo
def pixel(
    self,
    point: Point,
    *,
    drawn_at: Point,
    width: Number,
    height: Number,
) -> Color
```

The pixel under `point` when the image is drawn centred on `drawn_at`, stretched to `width` by `height`, as `canvas.image` draws it. Outside the image, or when the width or height is 0 or less, it is `Color.TRANSPARENT`.

`point` is in the units the image was drawn in: under a transform,
pass `canvas.to_local(app.input.mouse_position)` rather than the
mouse position itself. Each pixel covers its left and top edges but
not its right and bottom ones.

### `resize`

```mojo
def resize(self, width: Int, height: Int) -> Self
```

A copy of this image at `width` x `height`, nearest-neighbour sampled. This image is unchanged; the copy is a new image, with its own identity. The same size rules as `PixelBuffer` apply.

### `blur`

```mojo
def blur(self, radius: Number) -> Self
```

A copy of this image blurred by `radius` pixels, at the same size. This image is unchanged; the copy is a new image, with its own identity.

`radius` is in the image's own pixels and means what a shadow's
`shadow_blur` means, so `image.blur(8)` is as soft as `shadow_blur=8`:
a Gaussian blur of standard deviation `radius / 2`. Past the image's
edge the blur reads the edge's own pixels, so the edges don't fade.
A transparent pixel's colour doesn't tint its neighbours. A radius of
0 or less blurs nothing, and one more than 1024 times the image's
longer side blurs as that one does, since a wider blur changes no
pixel.
