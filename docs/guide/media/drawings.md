# Drawings

A drawing is vector art loaded from an SVG file: a logo, an icon, a level's outline, or a map, made
in a vector editor such as Inkscape, Illustrator, Figma, or Affinity Designer. Unlike an image, it
is made of shapes rather than pixels, so it stays sharp at any size, and each shape can be tested
and redrawn. This page explains how to load and draw a drawing, how to reach its shapes, and how
each part of an SVG file is read.

## Drawing a drawing

A `Drawing` is loaded once, in `__init__`, kept as a field, and drawn with `canvas.draw`:

```mojo
from create import *


struct Logos(Program):
    var logo: Drawing

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.logo = Drawing.load("assets/logo.svg")

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.draw(self.logo)  # centred on the origin, at its own size
        canvas.draw(self.logo, (-300, 0), width=100)  # 100 wide, in proportion
        canvas.draw(self.logo, (300, 0), width=100, height=300)  # stretched


def main() raises:
    run[Logos]("Logos")
```

- **`Drawing.load(path)`** reads an SVG file. A relative path is relative to the source file that
  makes the call (see [File paths](../data/files.md#file-paths)). A file that can't be read, isn't
  XML, or holds something SVG doesn't allow, such as a path whose data doesn't parse, raises an
  error naming the file. So does one whose elements are nested more than 512 deep.
  `Drawing.parse(text)` reads SVG text already in memory.
- **`canvas.draw(drawing)`** draws it centred on the origin at its own size, in the current
  transform, as `canvas.draw` draws any shape.
- **`canvas.draw(drawing, position, width=…)`** draws it centred on `position` and scaled to that
  width, its height in proportion; `height=` alone does the same by height, and both stretch it. Its
  strokes thicken with it. A width or height of 0 or less draws nothing. `style=` draws it in a
  style for that call alone, such as `style=Style(opacity=0.5)` (see [Styles](#styles)).
- `drawing.width()` and `drawing.height()` are its size in units, and `drawing.bounds()` the box
  round it.
- A `Drawing` is an asset: copying one is cheap, since copies share their shapes (see [Assets and
  playheads](../basics/programs.md#assets-and-playheads)).

See [lib/examples/drawings](../../../lib/examples/drawings/main.mojo).

## Where a drawing sits

**A drawing is centred on the origin, y up.** An SVG file has its origin at the top left and y
pointing down, as an image does. Its editor frames the art in a rectangle, the file's view box, and
Create puts that rectangle's centre at `(0, 0)` and turns it the right way up, so a drawing sits
like a shape centred where it is drawn. One unit in the file is one unit on the canvas: a view box
200 wide makes a drawing 200 units wide.

A file without a view box is framed by its `width` and `height` instead, and a file with neither by
the box round what it draws. Art outside the view box still draws, past the drawing's `bounds()`.

## Styles

**Each shape keeps the style the file gives it**: its fill and stroke, their colours and opacity,
the stroke's thickness, caps, joins, and dashes, and the fill rule that decides its holes. So
setting `fill` or `stroke` before `canvas.draw(drawing)` changes nothing. What the file has no say
in still applies to the whole drawing: the style's `opacity`, `tint`, `blend_mode`, and shadow, and
the transform.

```mojo
# In `update`, with a `logo: Drawing` field: the logo, faded.
with canvas.style(opacity=0.5):
    canvas.draw(self.logo)
```

To draw the shapes in a style of your own instead, draw them one at a time, as the next section
shows.

## Reaching its shapes

- **`drawing.shapes()`** is every shape in it, each a `Shape`, in the order the file draws them.
  Test one with `contains`, or draw it with `canvas.draw(shape)` in the current style.
- **`drawing["id"]`** is the part of the drawing that the element with that `id` holds: one shape,
  or every shape in a group, in the same place, so it draws where it does in the whole drawing. An
  `id` no element has raises an error. Editors set an element's `id` from its name: in Inkscape,
  Object Properties; in Illustrator and Figma, the layer's name.
- **`drawing.ids()`** lists every `id` that `drawing["id"]` takes, in the order of the file, and
  `drawing.has_id("france")` is whether it has one.
- **`drawing.contains(point)`** is whether any of its shapes holds the point.

```mojo
# In `update`, with a `map: Drawing` field: the country under the mouse,
# filled in.
for country in self.map.shapes():
    if country.contains(app.input.mouse_position):
        with canvas.style(fill=Color.YELLOW):
            canvas.draw(country)
var france = self.map["france"]
```

**A part keeps the whole drawing's frame**, so the parts of one file line up with each other. Its
`bounds()` are then the file's view box, and `canvas.draw(part, position, width=…)` places and sizes
the whole view box with the part somewhere inside it. To use a part on its own, such as one icon
from a sheet of them, `trimmed()` gives it a frame that fits its own shapes:

```mojo
# In `__init__`, building the `star` field from a file of many icons:
var star = Drawing.load("icons.svg")["star"].trimmed()

# In `update`: the star alone, centred on the mouse and 40 units wide.
canvas.draw(self.star, app.input.mouse_position, width=40)
```

The shapes are where `canvas.draw(drawing)` draws them, centred on the origin. A drawing drawn
somewhere else, or at another size, needs its shapes moved to match before they are tested or drawn.
`move_to`, `move_by`, `rotate`, and `scale` give a drawing moved as shapes are moved, its shapes
with it, so place the drawing once and keep it, as `lib/examples/drawings` does when the mouse wheel
resizes its map:

```mojo
# In `update`: the map scaled to the window, kept until the window changes.
self.placed = self.map.scale(canvas.width() / self.map.width(), about=(0, 0))
```

## What is read

An SVG file can hold much more than shapes. A drawing reads what vector art is made of, and leaves
out the rest without an error, as a browser leaves out what it doesn't know:

| Read | Left out |
|---|---|
| Shapes: `path`, `rect` (rounded corners too), `circle`, `ellipse`, `line`, `polyline`, `polygon` | Text, and embedded images |
| Groups (`g`), links (`a`), and `svg` inside `svg`, with their transforms and opacity, and an inner `svg`'s view box fitted to its size | `use`, `symbol`, and `marker`, and an inner `svg` cutting off what reaches past its edges |
| Fill and stroke colours, as hex (`#f80`), `rgb(…)`, `hsl(…)`, `hwb(…)`, or a name, with `fill-opacity`, `stroke-opacity`, and `opacity` | Filters, such as a blur, and masks, clip paths, and patterns |
| Stroke thickness, `stroke-linecap`, `stroke-linejoin`, `stroke-dasharray`, and `stroke-dashoffset` | Animation and scripts |
| `fill-rule` | A style sheet's selectors with spaces, `>`, `[…]`, or `:`, and its `@` rules |
| `inherit`, `initial`, and `unset` | A colour or an opacity that can't be read, such as `lab(…)`, which is left out as if it weren't there |
| Linear and radial gradients (see below) | |
| A `<style>` element's rules by element, class, `id`, or a mix of them, such as `path.outline` | |
| `display="none"` and `visibility="hidden"`, which leave a shape out | |

- **A line that isn't closed** is stroked as it is. Its shape, for `shapes()` and `contains`, is the
  area it would enclose if a straight edge closed it, as for a fill.
- **A group's opacity** is applied to each shape in it, so where two of its shapes overlap, the
  overlap shows through more than it would in a browser, which fades the group as a whole.
- **A stroke's thickness under a stretched transform** is scaled by the transform's average stretch,
  so a stroke that a browser draws thicker one way than the other is drawn evenly.
- **Lengths** can have units: `px`, `pt`, `pc`, `mm`, `cm`, and `in`, at 96 units to the inch. A
  percentage is of the view box's width, height, or for a radius or a stroke, its diagonal.

## Gradients

A fill naming a `linearGradient` or `radialGradient` by its `id` fills the shape with a `Gradient`
(see [Gradients](../drawing/gradients.md)). An SVG gradient is placed by points, while Create's is
stretched across each shape's box, so each SVG gradient is worked out again as the `Gradient` that
looks the same on the shape:

- **A linear gradient looks the same as in a browser**, whatever its direction, units, or
  `gradientTransform`.
- **A radial gradient looks the same when its rings fit the shape's box**, as they do in the default
  units, `objectBoundingBox`. A gradient whose rings are rounder or longer than the box, such as a
  circular one in `userSpaceOnUse` units over a long shape, takes the box's proportions, at about
  the same size. Rings beyond the box's edge keep the colour at the edge.
- A gradient takes the attributes and stops it doesn't set from the gradient its `href` names.
- **A stroke can't take a gradient.** A stroke naming one is drawn in the colour written after the
  `url(…)` if the file gives one, such as `url(#sky) blue`, and otherwise in the gradient's middle
  colour.
- A radial gradient's focal point (`fx`, `fy`) and a `spreadMethod` other than `pad` are left out.
