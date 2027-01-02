# The canvas

Everything a program shows, it draws on the canvas it is handed each frame. This page explains how
shapes reach the screen: drawing them, drawing your own types, the background each frame starts
from, moving and turning what you draw with transforms, smoothing edges, and clipping. How shapes
look (their colours, strokes, gradients, shadows, and text) is explained in [Style](style.md).

## Shapes

`canvas.draw(shape)` draws any shape or curve (`Rectangle`, `Circle`, `Ellipse`, `Capsule`,
`Triangle`, `Sector`, `Polygon`, `Line`, `Arc`, `Bezier`, or `Spline`) in the current style and
transform. The named methods build a shape from numbers and draw it, so `canvas.rectangle(position,
width, height)` is `canvas.draw(Rectangle(position, width, height))`:

```mojo
from create import *


struct Shapes(Program):
    var sun: Circle

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.sun = Circle((150, 120), 40)

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.background(Color(200, 230, 255))
        canvas.fill(Color.YELLOW)
        canvas.draw(self.sun)  # a shape value
        canvas.fill(Color.GREEN)
        canvas.rectangle((0, -150), 640, 120)  # built from numbers
        canvas.line((-200, -90), (-200, 40))


def main() raises:
    run[Shapes]("Shapes")
```

A width, height, radius, corner radius, or stroke thickness below 0 draws as 0. For example, if a
tween takes a circle's radius below 0, the circle disappears until its radius grows again. A stroke
whose thickness falls to 0 disappears while the shape's fill stays visible.

A shape value is drawn with `draw`; there is no `canvas.rectangle(r)`. Every call that draws
something, such as `canvas.circle`, `canvas.draw`, or `canvas.text`, is a **render call**: it uses
the style and transform current when it is made, and later changes don't reach back to it. The
shapes themselves are described in [Shapes](../geometry/shapes.md) and
[Curves](../geometry/curves.md), and the tests for whether they touch in
[Collisions](../geometry/collisions.md).

**`canvas.point(position)` draws a dot**, in the stroke colour and as wide as the stroke is thick,
as Processing's `point` does. It is round, or square under `StrokeCap.SQUARE`, and is never dashed.
A point has no fill, so it draws nothing while the stroke is off:

```mojo
# In `update`: a star at each of the `stars` field's points.
canvas.stroke(Color.WHITE, 3)
for star in self.stars:
    canvas.point(star)
```

## Your own types

A program's own type draws itself with a `draw` method, which draws its parts. Adding the `Drawable`
trait lets the canvas draw it too, as it draws a shape:

```mojo
# From lib/examples/drawables:
struct Rocket(Copyable, Drawable, Movable):
    var body: Capsule
    var nose: Triangle
    var left_fin: Triangle
    var right_fin: Triangle

    def __init__(out self):
        self.body = Capsule((0, -60), (0, 20), 30)
        self.nose = Triangle((-30, 20), (30, 20), (0, 100))
        self.left_fin = Triangle((-30, -45), (-30, -100), (-70, -90))
        self.right_fin = Triangle((30, -45), (30, -100), (70, -90))

    def draw(self, mut canvas: Canvas):
        canvas.draw(self.nose)
        canvas.draw(self.left_fin)
        canvas.draw(self.right_fin)
        canvas.draw(self.body)
```

**Call `rocket.draw(canvas)` to draw it.** This `draw` sets no style, so the whole rocket takes the
style and transform current at the call, as a single shape would. Each part is still a shape of its
own: an outline goes round every part, even where two overlap, and so does a shadow.

**Call `canvas.draw(rocket, style=...)` to draw it in a style**, for that call alone:

```mojo
# In `update`, with `rocket: Rocket` and `enemy: Style` fields:
self.rocket.draw(canvas)  # in the current style
canvas.draw(self.rocket, style=self.enemy)  # in the `enemy` style
```

`canvas.draw(rocket)`, without a style, does the same as `rocket.draw(canvas)`. A type that is only
ever drawn with `rocket.draw(canvas)` doesn't need the trait: add `Drawable` when you want to give
it a style this way, or to pass it to a function that draws any `Drawable`. The trait asks for
exactly `def draw(self, mut canvas: Canvas)`, so a `draw` that `raises` or takes more arguments
doesn't fit it. See [lib/examples/drawables](../../../lib/examples/drawables/main.mojo).

**`canvas.draw(shape, style=...)` draws in a style for that call alone.** The parts the style sets
are applied over the current style, the rest are kept, and the style is as it was afterwards. So one
part can take a look of its own, such as a window on the rocket, while the rest take the style
around the rocket:

```mojo
# In `Rocket.draw`, with `window: Circle` and `glass: Style` fields:
canvas.draw(self.body)
canvas.draw(self.window, style=self.glass)
```

When the rocket is itself drawn in a style, the window's is applied over it in turn. Pass a style
you have named this way; one written out in the call reads better as a `with canvas.style(...)`
block around it (see [Style](style.md#four-ways-to-style)).

`canvas.draw` takes any shape or curve, which the canvas knows how to draw, or any type that is
`Drawable`: a program's own, and Create's `Text`, widgets, and `UI`. A shape knows nothing about
drawing: it is a value and its tests, and the canvas decides how each kind is drawn. So a `Geometry`
type of a program's own can't be passed to `canvas.draw`; draw the library's shapes it is made of
instead. To keep drawables of different types in one list, use `Variant` (see [Multiple
scenes](../basics/programs.md#multiple-scenes)).

## The background

Every frame starts cleared to the colour scheme's background, `canvas.color_scheme().background`: a
near-white grey in the light scheme, which is the default, and a near-black one in the dark scheme.
A shape drawn in the default style is a thin outline in the scheme's text colour (see
[Style](style.md#defaults)), so it shows up on the background in either scheme.
`canvas.background()` paints the frame another colour. It paints over everything drawn before it in
the frame, so call it before anything else you draw:

- A translucent `background()` blends over that clear, not over the last frame, so fading trails
  need the autoclear off (below). An opaque one costs nothing extra: it replaces the clear.
- `canvas.disable_autoclear()` switches the clear off, so ink accumulates from frame to frame, as in
  a painting program. It applies to the whole frame it is called in, wherever in `update` it is
  called, and lasts until changed, so set it once in `__init__`. Resizing the window starts the
  drawing over from transparent, and on the GPU backend so does changing `canvas.set_antialiasing`.

**Starting over.** `canvas.clear()` discards everything drawn so far, back to how the canvas
started: an [offscreen canvas](../media/images.md#drawing-into-an-image) becomes transparent again,
and the frame's canvas returns to the clear it started from (or, with the autoclear off, to the last
frame's pixels). Style, transform, and settings are untouched. To paint over what is there instead,
use `background()`.

## Settings that outlive the frame

Transform, camera, and clip reset every frame, and the style returns to the one `__init__` left (see
[How long a style lasts](style.md#how-long-a-style-lasts)). A few canvas settings are carried from
frame to frame instead and last until changed, so set them once in `__init__`. Everything that
lasts, and for how long, is listed in [What lasts how
long](../basics/programs.md#what-lasts-how-long). The canvas settings are:

- `set_autoclear_enabled`, above.
- `set_antialiasing`, below.
- `set_color_scheme`, the colour scheme a style's colour roles are taken from, and widgets are drawn
  in, and the frame is cleared to (see [Style](style.md#colours-by-role)), `ColorScheme.light()` by
  default.

Read these settings with `is_autoclear_enabled()`, `antialiasing()`, and `color_scheme()`. The clear
and antialiasing apply to the whole frame they are set in. The colour scheme applies to what is
drawn after the call, in every colour the style takes from a role, whenever the role was set.

## Transforms and guards

`canvas.translate(delta)`, `canvas.rotate(angle)`, and `canvas.scale(s)` move, turn, and scale
everything drawn after them, each applying inside the ones before it, as in Processing. What they
set lasts until the end of the frame, even in `__init__`: each `translate` builds on the one before,
so carried over, they would pile up from frame to frame. `with canvas.transform():` keeps the
transform as it is for a block, and puts it back when the block ends, so a transform set inside it
applies only to the block. `canvas.style(...)`, `canvas.overlay()`, and `canvas.clip(...)` work the
same way; each returns a **guard**, the object the `with` block holds:

```mojo
# In `update`:
with canvas.transform():
    canvas.translate(Vector(100, 0))
    canvas.rotate(app.time.elapsed)
    canvas.rectangle((0, 0), 60, 60)  # spins about (100, 0)
canvas.rectangle((0, 0), 60, 60)  # upright again
```

**`overlay`, `parallax`, and `clip` work only in a `with` block.** Called on their own, such as
`canvas.overlay()` without the `with`, they would never be undone, so the program doesn't compile,
and the error says to use a `with` block.

`with canvas.transform(t):` does the same, and also applies the `Transform` `t` for the block. What
a transform is, the order the calls apply in, and how transforms combine are explained in
[Transforms](../math/transforms.md). Blocks nest, each one's transform applying inside the one
around it.

Making style calls or transform calls directly in `update` is fine, since every frame starts from
the same style and from no transform. A helper function that changes either should wrap its drawing
in `with canvas.style():` or `with canvas.transform():` (no arguments), so its changes don't leak
into what its caller draws next. On an offscreen canvas, which has no frames, they last until a
guard around them ends, or for as long as the canvas is kept.

## Antialiasing

A screen is a grid of square pixels, so a slanted or curved edge drawn with whole pixels looks like
a staircase. **Antialiasing** smooths the staircase away, by colouring the pixels along an edge
partway between the shape and what is behind it. `run(..., antialiasing=Antialiasing.MEDIUM)` is the
starting level; `OFF`, `LOW`, and `HIGH` are the others. `canvas.set_antialiasing(level)` changes
it, starting with the whole of the frame it is called in.

It is one setting for both backends. A pixel along an edge is coloured by how much of it the shape
covers, which is found by testing several points inside the pixel. The CPU tests a grid of them
(`LOW` 2x2, `MEDIUM` 4x4, `HIGH` 8x8). The GPU uses the graphics card's own multisampling, with as
many points as the level asks for, or fewer if the driver allows no more or the graphics card is
short of memory.

It smooths shapes and the edge of a rotated or sheared image. Text and an image's own pixels are
smooth already, and a clip's edge is smoothed like a shape's (see [Clipping](#clipping)). A shape's
fill and stroke are blended onto the frame together, as one, so no seam shows between them. Two
separate shapes that meet inside a pixel are blended one after the other, each covering only part of
it, so a faint seam can show where they meet.

`run_headless` defaults to `MEDIUM` too, so a test that checks the exact colour of a pixel on an
edge should pass `antialiasing=Antialiasing.OFF`.

## Clipping

Clipping limits drawing to a shape, as painting through a stencil does: inside `with
canvas.clip(shape):`, only what falls inside `shape` is drawn. `invert=True` keeps only what is
outside it instead, for fog or a spotlight:

```mojo
# In `update`: darkness everywhere but a circle round the mouse.
with canvas.clip(Circle(app.input.mouse_position, 120), invert=True):
    canvas.background(Color(0, 0, 0, 220))
```

`shape` can be any `Region`: a `Rectangle`, `Circle`, `Ellipse`, `Capsule`, `Triangle`, `Sector`,
`Polygon`, or `Shape`. It is rounded by its own `corner_radius`, as when it is drawn. Lines and
curves can't be clips (that doesn't compile). A clip only works as a `with` block, so it can't
accidentally stay on. See [lib/examples/clipping](../../../lib/examples/clipping/main.mojo).

- **The clip is placed when the block starts**, like a render call, by the transform and camera
  current then. A `transform` or `overlay` inside the block moves what is drawn, not the clip.
- **A clip inside another** draws only where both allow. When the inner block ends, the outer clip
  applies again.
- **Everything is clipped**: shapes, images, text, shadows, and `background()`, which then paints
  only the clipped area. The letterbox is not.
- **Edges** are smoothed at the frame's antialiasing level, like a shape's, so the two backends
  agree inside a clip and may differ slightly along its rim. With `Antialiasing.OFF` a clip is
  hard-edged. Where the edges of nested clips pass through the same pixel, their smoothing combines:
  a pixel half inside each of two clips is drawn at a quarter strength.

A clip is always a shape: a gradient or an image's alpha can't be used as a soft mask.
