# Images

An image is a picture loaded from a file, such as a character's sprite, a background, or a tile, or
one the program makes itself. This page explains how to load and draw images, how to filter them,
how to cut out, mask, and blend them, how to draw shapes, text, and gradients into an image of your
own, and how to save an image to a file. Building an image one pixel at a time is in
[Pixels](../drawing/pixels.md#building-an-image-pixel-by-pixel), and animating a sprite sheet in
[Animations](../motion/animations.md). Vector art from an SVG file, which stays sharp at any size,
is a [drawing](drawings.md) rather than an image.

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
        canvas.image(self.player, (0, 0), width=128)  # 128 wide, in proportion
        with canvas.style(tint=Color.RED, opacity=0.5):
            canvas.image(self.player, (200, 0))  # reddened, half transparent


def main() raises:
    run[Sprites]("Sprites")
```

- **`Image.load(path)`** reads a PNG, JPEG, or BMP file. A relative path is relative to the source
  file that makes the call (see [File paths](../data/files.md#file-paths)). An error reading or
  decoding an image includes its absolute path. A BMP whose alpha is 0 in every pixel loads opaque:
  most programs write a 32-bit BMP's fourth byte as 0 without meaning it as transparency. A JPEG in
  CMYK, the colours of print, can't be loaded: save it as RGB first.
- **`canvas.image(image, position)`** draws the image centred on `position`, like every shape, one
  unit per image pixel. It is the right way up, even though y increases upwards.
- **`canvas.image(image, position, width=w)`** draws it `w` units wide, its height in proportion, so
  the picture isn't squashed. `height=` alone does the same by height. Giving both,
  `canvas.image(image, position, w, h)`, stretches it to that size. A width or height of 0 or less
  draws nothing.
- **`anchor`** names the point of the image that lands on `position`, when that isn't its centre, as
  a [rectangle's](../geometry/shapes.md) does. `canvas.image(tree, (x, ground),
  anchor=Anchor.BOTTOM)` stands a tree on the ground.
- **`flip_horizontal=True`** swaps the image's left and right, and `flip_vertical=True` its top and
  bottom. The image stays where it is, so a character drawn facing right can face left with no
  second file: `canvas.image(player, position, flip_horizontal=going_left)`.
- **It is a render call like any other:** the transform turns, scales, and mirrors it, the camera
  places it, and the style's `tint`, `opacity`, `blend_mode`, and shadow apply (an image casts the
  shadow of its opaque pixels). Fill and stroke don't apply. See [Style](../drawing/style.md). To
  fill a shape with an image, or repeat one across it, see [Patterns and image
  fills](../drawing/patterns.md).
- `image.width()` and `image.height()` are its size in pixels, `Image.solid(width, height, color)`
  is an image of one colour, and `image.resize(width, height)` returns a resized copy. Resizing
  takes each new pixel from the nearest old one, so pixel art stays crisp rather than blurring. A
  negative width or height stops the program. A width or height of 0 gives an empty image.
- An `Image` is an asset: copying one is cheap, since copies share their pixels, and drawing one
  costs no copy either (see [Assets and playheads](../basics/programs.md#assets-and-playheads)). The
  renderer caches the images it draws. It drops one your program no longer holds after the first
  frame that doesn't draw it, so drawing a fresh image every frame, such as a snapshot, doesn't make
  memory use keep growing. It drops one your program still holds after 120 frames without drawing
  it, and caches it again the next time you draw it.
- **A very large image may lose detail on the graphics card.** A card holds images up to a limit of
  its own, often 16384 pixels a side. A wider or taller one is drawn at the same size and place, but
  from a copy averaged down to that limit. The CPU backend has no such limit.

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

## Filtering an image

A **filter** changes every pixel of an image in the same way, such as blurring it, turning it gray,
or reducing it to black and white. Many pieces start from a photo and transform it: a blurred
backdrop behind a menu, a stencil, a poster of a few flat colours, or a sketch made of a picture's
edges. Each filter is a method on `Image` that returns a new image and leaves the original as it
was, so you can keep both and draw either:

```mojo
from create import *


struct Poster(Program):
    var photo: Image
    var poster: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.photo = Image.load("assets/photo.jpg")
        self.poster = self.photo.posterize(4)  # four values per channel

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.image(self.photo, (-200, 0))
        canvas.image(self.poster, (200, 0))


def main() raises:
    run[Poster]("Poster")
```

Since each filter returns an image, filters chain: `photo.blur(2).threshold(0.5)` blurs the photo a
little first, so the black and white has smoother edges. The filters are:

- **`image.blur(radius)`** softens the image. `radius` is in the image's own pixels, and is as soft
  as a shadow's `shadow_blur` of the same number (see [Shadows](../drawing/shadows.md)). The image
  keeps its size: past its edge, the blur repeats the edge's own pixels, so the edges stay as bright
  as they were rather than fading. A transparent pixel's colour doesn't tint its neighbours. A
  radius of 0 or less blurs nothing.
- **`image.gray()`** turns each pixel to the gray that looks as light as its colour did (a gray of
  the same `luminance`, see [Colours](../drawing/colours.md)).
- **`image.invert()`** gives each colour its opposite, as on a photo's negative: each of red, green,
  and blue becomes 255 minus itself.
- **`image.threshold(level)`** turns each pixel black or white: white where its gray, as `gray()`
  makes it, is at least `level` on a scale from 0 (black) to 1 (white), and black where it is
  darker. `level` is 0.5 if you leave it out, and is kept between 0 and 1.
- **`image.posterize(levels)`** rounds each of red, green, and blue to the nearest of `levels`
  evenly spaced values, for the flat colours of a screen-printed poster: `posterize(2)` leaves each
  channel only 0 or 255. `levels` must be from 2 to 256, or the program stops.
- **`image.erode()`** shrinks the light parts of the image by one pixel: each pixel becomes the
  darkest of itself and its four neighbours. **`image.dilate()`** grows them instead, taking the
  lightest. Both take a neighbour's pixel whole, alpha included, so no new colour appears. Call
  either again to shrink or grow further.
- **`image.edges()`** draws the edges in the image: white where the brightness or the opacity
  changes sharply, such as at an outline or around a sprite, and black where both are even.

`erode`, `dilate`, and `edges` compare a pixel with its neighbours by how bright it looks over
black, so a transparent pixel counts as dark whatever its colour. A white sprite on a transparent
background erodes into a smaller sprite, and its outline shows in `edges` whatever colour the
transparent pixels hold.

Every filter keeps each pixel's alpha, except `blur`, which spreads it as it spreads the colours,
and `erode` and `dilate`, which take it with the neighbour's colour.

**A filter works through every pixel of the image**, and a blur through each of them several times,
so a filter takes longer the larger the image. Filter an image once, in `__init__` or when something
changes, and keep the result in a field, rather than filtering it again every frame. Each filtered
image is a new image, so one made every frame is dropped from the renderer's cache once it is no
longer drawn.

**To filter what has been drawn**, take a snapshot and filter that: `canvas.snapshot().blur(12)` is
the frame so far, blurred. A blurred backdrop behind a menu is drawn this way (see [Reading the
screen](../drawing/pixels.md#reading-the-screen)). An offscreen canvas's snapshot filters the same
way (see [Drawing into an image](#drawing-into-an-image)).

**To filter an image your own way**, write a `Shader` and pass it to `image.filter(shader)`: it
returns a new image, each pixel the colour the shader gives for the pixel under it. See
[Shaders](../drawing/shaders.md).

See [lib/examples/filters](../../../lib/examples/filters/main.mojo).

## Cutting out part of an image

**`image.crop(x, y, width, height)`** returns the part of an image that is `width` by `height`
pixels, with its top-left corner in column `x` of row `y`, as a new image. A **tileset** is the
usual reason: many tiles of a game's world saved side by side in one file, each cut out once and
kept as an image of its own:

```mojo
# In `__init__`, with `grass` and `water` fields: tiles of 32 by 32 pixels.
var tiles = Image.load("assets/tiles.png")
self.grass = tiles.crop(0, 0, 32, 32)  # the first tile of the first row
self.water = tiles.crop(2 * 32, 1 * 32, 32, 32)  # the third tile of the second row
```

**A region is counted in the image's own pixels**, from its top-left corner with rows going down, as
`image.pixel(x, y)` counts them. This is unlike the canvas, whose origin is its centre and whose y
increases upwards: an image file is stored from its top row down, and a paint program shows the
position of a pixel that way, so these are the numbers you read off when you look up where a tile
is.

- **A region that reaches past the image's edge is transparent there**, as `image.pixel` is outside
  the image. A width or height of 0 gives an empty image, and a negative one stops the program.
- **A cropped image is an image like any other:** it has its own pixels, copied from the original,
  so the original can be dropped, and it can be filtered, cropped again, or drawn at any size.
- **For a grid of equal frames**, `Animation.from_sheet` cuts every cell at once (see
  [Animations](../motion/animations.md)).

## Masking and blending

Two methods combine an image with a second one, each returning a new image:

- **`image.mask(other)`** shows the image only where `other` is white. Each pixel keeps as much of
  its alpha as the pixel of `other` at the same place is light and opaque: white keeps it, black or
  transparent removes it, and a gray or a half-transparent white keeps part of it, which is what
  gives a mask a soft edge. So either kind of file works as a mask: a white shape on a transparent
  background, as a PNG often is, or white on black, as a grayscale JPEG is. The image keeps its
  colours, and a mask of another size is stretched to fit, as `resize` stretches it.
- **`image.blend(other, mode)`** blends `other` into the image by a blend mode, such as
  `BlendMode.SCREEN` for a light leak over a photo or `BlendMode.MULTIPLY` for a paper texture over
  a photo (see [Tint, opacity, and blend modes](../drawing/style.md#tint-opacity-and-blend-modes)
  for what each mode does). The result has the image's size, with `other` centred on it as
  `canvas.image` centres an image; outside `other` the image is unchanged, and what of `other`
  reaches past its edge is cut off. The mode is `BlendMode.NORMAL` if you leave it out, which puts
  `other` over the image, and `blend(other, mode, opacity=0.5)` blends it half as strongly.

```mojo
# In `__init__`, with `portrait` and `lit` fields:
var face = Image.load("assets/face.jpg")
self.portrait = face.mask(Image.load("assets/soft-circle.png"))  # cut to a soft-edged circle
var photo = Image.load("assets/photo.jpg")
self.lit = photo.blend(Image.load("assets/light-leak.png"), BlendMode.SCREEN)
```

**`blend` gives the pixels that drawing gives.** `photo.blend(leak, BlendMode.SCREEN)` is what
drawing `leak` over `photo` with `blend_mode=BlendMode.SCREEN` on an offscreen canvas of the photo's
size would give, without the canvas.

**Where the image is transparent, `other` shows as it is.** There is nothing there to blend with, so
an opaque texture blended into a sprite fills the sprite's transparent background too. To keep the
sprite's outline, mask the result with the sprite's own shape. `sprite.threshold(0)` is that shape:
every pixel turned white, with its alpha kept.

```mojo
# In `__init__`, with a `textured` field:
var sprite = Image.load("assets/hero.png")
var paper = Image.load("assets/paper.png")
self.textured = sprite.blend(paper, BlendMode.MULTIPLY).mask(sprite.threshold(0))
```

Like the filters, `mask` and `blend` work through every pixel, so combine images once and keep the
result.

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
- **`pixel_scale` fixes its sharpness:** it is how many pixels the canvas has per unit. `snapshot()`
  and `save_image()` take its pixels as they are, and given another `pixel_scale` they resize them,
  taking each new pixel from the nearest old one. An image is drawn one unit to each of its pixels,
  so give a snapshot of a canvas with a `pixel_scale` of 2 the canvas's size when drawing it:
  `canvas.image(icon, position, badge.width(), badge.height())`. Choose a fixed `pixel_scale` rather
  than taking it from the frame's canvas in `__init__`, since the window's size can change while the
  program runs (see [The window's size](../basics/programs.md#the-windows-size)).
- **[`save_image` and `save_screenshot`](capture.md#saving-images) save what it has drawn so far**,
  as on the frame's canvas. `save_screenshot` writes the canvas's pixels at its own `pixel_scale`,
  with their alpha, and `save_image` keeps the alpha only with `transparent=True`. The `autoclear`
  setting has no effect on an offscreen canvas.
- **Each one keeps its own caches** of the letters and images drawn into it (the fonts themselves
  are shared). So a few canvases kept for the whole run are cheap, but a new one for every object
  every frame is not.

## Saving an image

**`image.save(path)`** saves an image to a PNG file, every pixel as it is, alpha included. It saves
an image the program made, such as a generated texture, a filtered photo, or an offscreen canvas's
snapshot, without drawing it on the screen first:

```mojo
# In `update`, with a `texture` field: S saves the texture.
if app.input.just_pressed(Key.S):
    self.texture.save("texture.png")
```

It saves as every other file save does (see [Saves happen
whole](../data/files.md#saves-happen-whole)): it replaces a file already at `path`, whole or not at
all, so a crash during the save leaves the old file as it was; it creates a missing folder on the
way; and a relative path is relative to the source file that makes the call. A file that can't be
written raises, naming it, and so does an image with no pixels. The path must end in `.png`, or the
program stops. To save what the program drew rather than an image, use `canvas.save_image` (see
[Capture](capture.md)).
