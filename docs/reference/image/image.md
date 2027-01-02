# Image

```mojo
struct Image
```

A picture, loaded from a file or made by the program, and drawn with `canvas.image`: an asset, never changed once made. Each of its pixels is a `Color`, and copying an image is cheap, since copies share their pixels.

- **Making one:** `Image.load` reads a PNG, JPEG, or BMP file,
  `Image.solid` and `Image.from_rgba` make one without a file,
  `Image(buffer^)` takes over the pixels of a `PixelBuffer`, built one by
  one, and `canvas.snapshot` gives what a canvas has drawn.
- **Changing a copy:** `resize`, `crop`, `mask`, `blend`, and the filters
  (`blur`, `gray`, `erode`, and the rest, and `filter` with a `Shader` of
  your own) each return a new image and leave this one as it was.
  `PixelBuffer(image)` copies the pixels to change them one at a time.
- **Reading one:** `pixel` reads one pixel, by its column and row or under
  a point where the image is drawn, and `pixel_index` gives the column
  and row under a point. `save` writes the image to a PNG file.

```mojo
# In `__init__`, with a `hero: Image` field:
self.hero = Image.load("hero.png").resize(width=128)
# In `update`:
canvas.image(self.hero, (0, 0))
```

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
transparency. A JPEG in CMYK, the colours of print, can't be loaded:
save it as RGB first.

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

### `pixel_index`

```mojo
def pixel_index(self, point: Point, *, drawn_at: Point) -> Tuple[Int, Int]
```

The column and row of the pixel under `point` when this image is drawn centred on `drawn_at` at its own size, as `canvas.image(image, drawn_at)` draws it: the `x` and `y` that `pixel` takes. A point outside the image gives a column or a row outside it too.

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

The column and row of the pixel under `point` when this image is drawn centred on `drawn_at`, stretched to `width` by `height`, as `canvas.image` draws it: the `x` and `y` that `pixel` takes.

```mojo
# In `update`, with a `buffer: PixelBuffer` field drawn 400 by 400:
var (x, y) = self.buffer.pixel_index(
    app.input.mouse_position, drawn_at=(0, 0), width=400, height=400
)
self.buffer.set_pixel(x, y, Color.RED)
```

A point outside the image gives a column or a row outside it too,
counted on in pixels of the same size, so a brush whose middle is off
the edge still reaches the pixels it covers. When the width or height
is 0 or less, or a number is NaN, nothing is drawn to be under the
point, and it is `(-1, -1)`. Each pixel covers its left and top edges
but not its right and bottom ones.

### `resize`

```mojo
def resize(
    self,
    width: Optional[Int] = None,
    height: Optional[Int] = None,
    *,
    scaling: ImageScaling = ImageScaling.SMOOTH,
) -> Self
```

A copy of this image at `width` x `height`. Given only one of them, the other is kept in proportion, rounded to a whole pixel and at least 1, as `canvas.draw` sizes a `Drawing`; given neither, the copy is this image's size.

```mojo
# In `__init__`: a photo 400 pixels wide, as tall as its shape makes it.
self.photo = Image.load("photo.jpg").resize(width=400)
# A 16-pixel sprite 64 pixels wide, its pixels still hard-edged.
var hero = Image.load("hero.png")
self.hero = hero.resize(width=64, scaling=ImageScaling.SHARP)
```

The copy is sampled as `canvas.image` samples it on an offscreen
canvas. Made smaller, each pixel averages the ones it covers, so fine
detail blends rather than being skipped, and a transparent pixel's
colour doesn't tint its neighbours. Made larger, each pixel blends the
ones around it, so a photo stays smooth; with
`scaling=ImageScaling.SHARP` it takes the nearest one, so pixel art
keeps its hard edges. This image is unchanged; the copy is a new image,
with its own identity. The same size rules as `PixelBuffer` apply. An
image with no pixels has no proportions, and stays empty when given one
size.

### `filter`

```mojo
def filter[S: Shader](self, shader: S) -> Self
```

A copy of this image with `shader` worked out for every pixel, at the same size. This image is unchanged; the copy is a new image, with its own identity.

Each pixel's `Pixel` has the image's own coordinates as its
`position`, as if the image were drawn centred on `(0, 0)` at its own
size, and this image as its source, so `pixel.color` is the pixel
being replaced and `pixel.sample` reads around it.

```mojo
@fieldwise_init
struct Swap(Shader):
    def color(self, pixel: Pixel) -> Color32:
        var c = pixel.color
        return Color32(c.blue, c.red, c.green, c.alpha)

var swapped = picture.filter(Swap())
```

### `crop`

```mojo
def crop(self, x: Int, y: Int, width: Int, height: Int) -> Self
```

A copy of the region `width` x `height` pixels whose top-left corner is in column `x` of row `y`: image coordinates, as `pixel` counts them, from the image's top-left corner with rows going down. This image is unchanged; the copy is a new image, with its own identity.

```mojo
# In `__init__`: the third tile of the second row of 32-pixel tiles.
var tileset = Image.load("tiles.png")
self.grass = tileset.crop(2 * 32, 1 * 32, 32, 32)
```

A region that reaches past the image's edge is transparent there,
as `pixel` is outside the image. A width or height below 0 stops
the program. For a grid of equal frames, `Animation.from_sheet`
cuts every cell at once.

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

### `gray`

```mojo
def gray(self) -> Self
```

A copy of this image in shades of gray. Each pixel becomes the gray of the same luminance (`Color.luminance`), so it looks as light as it did, and keeps its alpha. This image is unchanged; the copy is a new image, with its own identity.

### `invert`

```mojo
def invert(self) -> Self
```

A copy of this image in its opposite colours, as on a photo's negative: each of red, green, and blue becomes 255 minus itself, and alpha is kept. This image is unchanged; the copy is a new image, with its own identity.

### `threshold`

```mojo
def threshold(self, level: Number = 0.5) -> Self
```

A copy of this image in black and white only, keeping each pixel's alpha. A pixel turns white when its gray, as `gray` makes it, is at least `level` on a scale from 0 (black) to 1 (white), and black when it is darker. `level` is clamped to 0..1, so 0 turns every pixel white. This image is unchanged; the copy is a new image, with its own identity.

### `posterize`

```mojo
def posterize(self, levels: Int) -> Self
```

A copy of this image in fewer colours, as in a screen-printed poster: each of red, green, and blue is rounded to the nearest of `levels` evenly spaced values from 0 to 255, and alpha is kept. `posterize(2)` leaves each channel only 0 or 255, eight colours in all, and `posterize(256)` changes nothing.

`levels` must be from 2 to 256. Otherwise the program stops. This
image is unchanged; the copy is a new image, with its own identity.

### `erode`

```mojo
def erode(self, radius: Int = Int(1)) -> Self
```

A copy of this image with its light parts shrunk by `radius` pixels: each pixel becomes the darkest of those at most `radius` steps from it, a step being one pixel left, right, up, or down. So `erode(3)` is `erode()` three times over, and a radius of 0 or less changes nothing.

Pixels are compared by their gray as `gray` makes it times their
alpha, so a transparent pixel counts as dark whatever its colour. The
darkest is taken whole, alpha included, so no new colour appears, and
a sprite on a transparent background shrinks. This image is unchanged;
the copy is a new image, with its own identity.

### `dilate`

```mojo
def dilate(self, radius: Int = Int(1)) -> Self
```

A copy of this image with its light parts grown by `radius` pixels: each pixel becomes the lightest of those at most `radius` steps from it, a step being one pixel left, right, up, or down. So `dilate(3)` is `dilate()` three times over, and a radius of 0 or less changes nothing.

Pixels are compared by their gray as `gray` makes it times their
alpha, so a transparent pixel counts as dark whatever its colour. The
lightest is taken whole, alpha included, so no new colour appears, and
a sprite on a transparent background grows. This image is unchanged;
the copy is a new image, with its own identity.

### `mask`

```mojo
def mask(self, mask: Self, *, scaling: ImageScaling = ImageScaling.SMOOTH) -> Self
```

A copy of this image showing only where `mask` is white: each pixel keeps as much of its alpha as the pixel of `mask` at the same place is light and opaque. This image is unchanged; the copy is a new image, with its own identity.

A white, opaque pixel of `mask` keeps the pixel as it is, and a
black or transparent one removes it; a gray in between, or a white
that is half transparent, keeps it partly, which is what gives a
soft edge. So a mask can be either kind of file: a white shape on a
transparent background, as a PNG often is, or white on black, as a
grayscale JPEG is. Brightness is measured as `gray` measures it, and
red, green, and blue are kept as they are. A `mask` of another size
is stretched to this image's size first, as `resize` stretches it by
`scaling`, which makes a mask that is enlarged soft or hard-edged.

```mojo
# In `__init__`: a portrait cut to a soft-edged circle.
var face = Image.load("face.jpg")
self.portrait = face.mask(Image.load("soft-circle.png"))
```

### `blend`

```mojo
def blend(
    self,
    other: Self,
    mode: BlendMode = BlendMode.NORMAL,
    opacity: Number = 1,
    position: Point = Point(Number(0), Number(0)),
) -> Self
```

A copy of this image with `other` blended into it by `mode`, as drawing `other` over this image with that `blend_mode` would combine them. This image is unchanged; the copy is a new image, with its own identity.

The copy is this image's size, with `other` centred on `position`, as
`canvas.image(other, position)` places it on an offscreen canvas of
this image's size: `(0, 0)` is this image's centre, which is where
`other` goes if `position` is left out, and y increases upwards, in
pixels. `other` lands on whole pixels, an edge halfway between two
going right or down, so one that differs from this image's width by
an odd number lies half a pixel right of the centre. A `position` of
NaN blends nothing. Outside `other`, the pixels are this image's; what
of `other` falls outside this image is cut off. Each pixel follows
`BlendMode`'s formula, the one drawing uses, and `opacity` fades
`other` as the style's `opacity` fades an image: 1 blends it fully,
and 0, or NaN, leaves this image as it is.

Where this image is transparent, `other` shows as it is in every
mode, so an opaque `other` fills a sprite's transparent background.
To keep the sprite's outline, mask the result with the sprite's own
shape: `sprite.blend(paper, mode).mask(sprite.threshold(0))`.

```mojo
# In `__init__`: a light leak screened over a photo.
var photo = Image.load("photo.jpg")
self.lit = photo.blend(Image.load("light-leak.png"), BlendMode.SCREEN)
# A logo 100 pixels right of the centre and 50 above it.
var logo = Image.load("logo.png")
self.signed = photo.blend(logo, position=(100, 50))
```

### `edges`

```mojo
def edges(self) -> Self
```

A copy of this image showing its edges in gray: white where the brightness or the opacity changes sharply, such as at an outline or around a sprite, and black where both are even. Brightness is each pixel's gray as `gray` makes it times its alpha, so a transparent pixel's colour doesn't count. An edge from black to white or from clear to opaque, or any sharper one, is full white. Each pixel keeps its alpha. The image's own border is not an edge. This image is unchanged; the copy is a new image, with its own identity.

### `save`

```mojo
def save(self, path: String) raises
```

Save the image to a PNG file, replacing anything there, with every pixel as it is, alpha included.

```mojo
# In `__init__`: a texture made in code, kept as a file.
var buffer = PixelBuffer(64, 64)
for y in range(64):
    for x in range(64):
        buffer.set_pixel(x, y, Color.hsv(Float64(x + y) * 2.8, 0.6, 1.0))
Image(buffer^).save("texture.png")
```

The save happens whole or not at all, as `save_text`'s does: a crash
or a power cut during the save leaves the old file as it was. A
missing folder on the way is created. A relative `path` is resolved
against the directory of the calling source file, as `load`'s is. A
file that can't be written raises, naming the file, and so does an
image with no pixels, since a PNG can't hold one.

The program stops unless `path` ends in `.png`, in any case.
