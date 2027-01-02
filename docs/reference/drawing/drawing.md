# Drawing

```mojo
struct Drawing
```

Vector art loaded from an SVG file: shapes, each with its own fill and stroke, drawn as a whole, sharp at any size. `load`, `parse`, `width`, `height`, `bounds`, `shapes`, `ids`, `has_id`, `trimmed`, `contains`, `move_to`, `move_by`, `rotate`, `scale`.

Every vector editor (Inkscape, Illustrator, Figma, Affinity) saves SVG,
so a logo, an icon, or a level's outline drawn in one loads as it was
drawn:

```mojo
# In `__init__`, building the `logo` and `map` fields:
var logo = Drawing.load("logo.svg")
var map = Drawing.load("europe.svg")

# In `update`:
canvas.draw(self.logo, (0, 0), width=300)  # 300 units wide, sharp
for country in self.map.shapes():
    if country.contains(app.input.mouse_position):
        with canvas.style(fill=Color.YELLOW):
            canvas.draw(country)
var france = self.map["france"]  # by the element's id
```

**A drawing is centred on the origin.** The file's view box, the
rectangle its editor framed it in, lands centred on `(0, 0)` with y
pointing up, one SVG unit to one unit, as an image is centred where it
is drawn. `canvas.draw(drawing)` draws it there at its own size, in the
current transform.

**Each shape keeps the style the file gives it**: its fill and stroke,
and how they are drawn. The canvas's opacity, tint,
blend mode, and shadow still apply to the whole drawing. Groups are
read through: their transforms and opacity are applied to the shapes
inside them, so `shapes()` is every shape in drawing order.

It reads the shapes (`path`, `rect`, `circle`, `ellipse`, `line`,
`polyline`, `polygon`), groups, nested `svg`s, transforms, fill and
stroke colours and opacities, stroke thickness, caps, joins, and dashes,
fill rules, linear and radial gradients, and a `<style>` sheet's rules
by element, class, and `id`. It leaves out text, images, filters, masks,
clip paths, markers, `use`, and anything else, without a word, as a
browser leaves out what it doesn't know. The user guide's "Drawings"
page says how each is read.

A drawing is an asset: it never changes, and `move_to`, `move_by`,
`rotate`, and `scale` give a new one. Copying one shares its shapes, so
it costs nothing. Not printable.

Implements `Copyable`, `Deinitable`, `Drawable`, `Movable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, *, copy: Self)
```

### `load`

```mojo
@staticmethod
def load(path: String) raises -> Self
```

Load an SVG file. A file that can't be read, isn't XML, or holds something that isn't SVG, such as a path's data that doesn't parse, raises, naming the file. So does one whose elements are nested more than 512 deep.

A relative `path` is resolved against the directory of the calling
source file, not the working directory, as `Image.load`'s is.

### `parse`

```mojo
@staticmethod
def parse(text: String) raises -> Self
```

Read SVG text already in memory, as `load` reads a file.

## Methods

### `draw`

```mojo
def draw(self, mut canvas: Canvas)
```

Draw every shape, in the order the file has them, each in its own style over the canvas's.

### `width`

```mojo
def width(self) -> Float64
```

The width of its frame, the file's view box, in units.

### `height`

```mojo
def height(self) -> Float64
```

The height of its frame, the file's view box, in units.

### `bounds`

```mojo
def bounds(self) -> Rectangle
```

The smallest upright rectangle round its frame, the file's view box, which is centred on the origin until the drawing is moved. Shapes the file draws outside its view box reach outside it.

### `center`

```mojo
def center(self) -> Point
```

The centre of its frame: the origin until it is moved.

### `shapes`

```mojo
def shapes(self) -> List[Shape]
```

Every shape, in drawing order, each closed: an open line's shape is the area it would enclose if closed. Draw one with `canvas.draw(shape)` in a style of your own, or test it with `contains`.

### `contains`

```mojo
def contains(self, point: Point) -> Bool
```

Whether any of its shapes holds `point`, by the shape's fill rule, whether the shape is filled or not.

### `trimmed`

```mojo
def trimmed(self) -> Self
```

It framed by its own shapes: `bounds`, `width`, `height`, and `center` are then those of the smallest upright box round them, rather than the file's view box. This one is unchanged.

Use it on a part, `drawing["id"]`, to place or size the part alone.
The shapes stay where they are, so `canvas.draw(part)` draws it in
the same place either way, while `canvas.draw(part, position)`
centres what is drawn on `position`.

The box is round the shapes' outlines, so a stroke reaches past it by
half its thickness, as a shape's does. A shape with neither a fill
nor a stroke isn't counted. A drawing in which no shape paints keeps
its frame.

### `ids`

```mojo
def ids(self) -> List[String]
```

The `id` of every element that holds a shape, each once, in the order the file has them, a group's before those inside it. Each can be given to `drawing[id]`.

### `has_id`

```mojo
def has_id(self, id: String) -> Bool
```

Whether an element with the `id` holds a shape, so that `drawing[id]` gives a part rather than raising.

### `move_to`

```mojo
def move_to(self, position: Point) -> Self
```

It moved so its frame's centre is at `position`; this one is unchanged.

### `move_by`

```mojo
def move_by(self, delta: Vector) -> Self
```

It moved by `delta`; this one is unchanged.

### `rotate`

```mojo
def rotate(self, angle: Number, *, about: Point) -> Self
```

It turned by `angle` radians, counter-clockwise, about `about`; this one is unchanged.

### `scale`

```mojo
def scale(self, factor: Number, *, about: Point) -> Self
```

It scaled evenly by `factor` about `about`, its strokes' thickness with it; this one is unchanged. A factor below 0 scales as 0.

## Special methods

### `__getitem__`

```mojo
def __getitem__(self, id: String) raises -> Self
```

The part of it the element with the `id` holds: that shape, or every shape in that group, in the same frame, so it draws where it does in the whole drawing. Its `bounds` are therefore the whole drawing's; `trimmed` frames it by its own shapes. Raises if no element has the `id`, which `has_id` tests.

```mojo
# In `update`, with a `cards: Drawing` field: one card, drawn where
# it sits in the file, then on its own, 80 units wide.
canvas.draw(self.cards["ace"])
canvas.draw(self.cards["ace"].trimmed(), (0, 0), width=80)
```
