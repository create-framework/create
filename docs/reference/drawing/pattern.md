# Pattern

```mojo
struct Pattern
```

An image repeated across a shape's fill, or across the background: a brick wall, a wooden floor, a hatching.

```mojo
# In `__init__`, building the `bricks` field from an image you loaded:
var bricks = Pattern(brick, width=32)

# In `update`:
canvas.fill(self.bricks)
canvas.polygon((-200, -100), (200, -100), (200, 100), (-200, 100))
```

**One tile** is the whole image, drawn `width` by `height` world units.
Leave both out and a tile is the image's own size, one unit for each of
its pixels, as `canvas.image` draws it. Give one and the other keeps the
image's proportions. Give both and the image is stretched to fit them.
A width or height of 0 or less stops the program, and so does an image
with no pixels.

**Placed by the world, not the shape.** Tiles start at the origin,
`(0, 0)`, and repeat every `width` and `height` from there, whatever
shape they fill. So two walls drawn side by side line up, and a shape
drawn under `translate` or `rotate` carries its tiles with it. A shape's
own `rotation` turns its tiles with it, about its centre. This is where a
pattern differs from a `Gradient`, which stretches over each shape's
bounding box.

`canvas.fill(image)` fills with one image instead, covering the shape's
bounding box (see `Canvas.fill`).

**Sampled smoothly.** Each pixel blends the four texels nearest to it,
which softens a tile drawn larger than its size. The style's
`image_scaling` set to `ImageScaling.SHARP` keeps its pixels as
hard-edged blocks instead. A tile drawn much
smaller than its size has no such help, and shimmers as it moves.

Only fills take a pattern: strokes, text, and shadows keep their
colours. Copying one is cheap: the image's pixels are shared.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    image: Image,
    width: OptionalNumber = None,
    height: OptionalNumber = None,
)
```

A pattern of `image`, each tile `width` by `height` world units: the image's own size if neither is given, and its proportions kept if only one is.

## Methods

### `image`

```mojo
def image(self) -> Image
```

The image each tile shows.

### `width`

```mojo
def width(self) -> Float64
```

A tile's width, in world units.

### `height`

```mojo
def height(self) -> Float64
```

A tile's height, in world units.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

Whether the two fill alike: the same image, tiled at the same size or both covering.

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
