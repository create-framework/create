# Style

The style is everything about how a shape looks rather than where it is: its fill, its stroke, its
shadow, the font of its text, and how it blends with what is already on the screen. This page
explains how the style works as a whole: what it starts as, the four ways to change it, and the
settings that affect everything a render call draws at once. (A **render call** is any call that
draws, such as `canvas.circle` or `canvas.text`.) The parts of the style each have a page of their
own:

- [Colours](colours.md): making a `Color`, and mixing and fading colours.
- [Strokes](strokes.md): the outline, where it sits, how its ends look, and dashes.
- [Gradients](gradients.md): fills that blend from one colour to another.
- [Patterns and image fills](patterns.md): fills that repeat an image in tiles, or show one image.
- [Shadows](shadows.md): drop shadows and inset shadows.
- [Text](text.md): fonts, alignment, lines, and wrapping.

A style setting applies to every render call made after it. Set in `__init__`, it lasts for every
frame; set in `update`, until the end of the frame or until the `with` block it was set in ends (see
[How long a style lasts](#how-long-a-style-lasts)).

## Defaults

**Shapes are not filled by default**, unlike in Processing. The style every canvas starts with takes
its colours from the canvas's [colour scheme](#colours-by-role), by role: the stroke, switched on
and 1 unit thick, and the text are `ColorRole.ON_SURFACE`, and the fill, switched off, is
`ColorRole.PRIMARY`. So a shape drawn with no style at all is a thin outline in the scheme's text
colour, which shows up on the scheme's background every frame starts with (see [The
canvas](canvas.md#the-background)), and `canvas.enable_fill()` fills it in the scheme's primary
colour. A program that sets no colours of its own is drawn in the scheme, light or dark.

## Fill, stroke, and text colours

**The fill, the stroke, and text each have their own colour**, set by `fill`, `stroke`, and
`text_color`. To hide text, use `canvas.text_color(Color.TRANSPARENT)`.

**Each part is switched on and off with a verb.** `disable_fill()` and `disable_stroke()` switch a
part off but remember its colour, and `enable_fill()` and `enable_stroke()` switch it back on with
the colour it had (the fill's is white, if it was never set). `fill(color)` sets the colour and
switches the fill on too, and so do `stroke(...)` and `shadow(...)` for theirs. The calls for one
detail of a part, such as `stroke_cap(...)`, leave it switched as it was. A part switched on or off
by a condition takes the call named after its `Style` keyword, such as
`canvas.fill_enabled(selected)`.

## How long a style lasts

**The style `__init__` leaves is the style every frame starts from.** A style that never changes is
set once, in `__init__`, and `update` keeps only the drawing:

```mojo
from create import *


struct Hello(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas):
        canvas.font_size(48)  # lasts for every frame

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.text("Hello, world!", (0, 0))


def main() raises:
    run[Hello]()
```

**A style call in `update` lasts until the end of its frame.** The next frame starts from the style
`__init__` left again, not from the one the last `update` ended with. So every frame starts the same
way, and a fill set near the end of `update` can't change the colour of the first shape the next
frame draws.

## Four ways to style

There are four ways to change the style, and they can be mixed and nested:

| Form | Effect |
|---|---|
| `canvas.fill(Color.RED)` (any style call) | Lasts for the rest of the frame, or for every frame in `__init__` |
| `with canvas.style(fill=Color.RED):` | Changes only the named parts, until the block ends |
| `with canvas.style(heading):` | Changes the parts a `Style` value sets, until the block ends |
| `canvas.draw(shape, style=heading)` | Changes the parts a `Style` value sets, for that one call |

```mojo
from create import *


struct Styles(Program):
    var label: Style
    var ring: Style

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.label = Style(text_color=Color.BLUE, font_size=32)
        self.ring = Style(fill=Color.BLUE, stroke_thickness=6)

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.background(Color.WHITE)
        canvas.fill(Color.ORANGE)  # for the rest of the frame
        canvas.circle((-225, 0), 50)
        with canvas.style(stroke=Color.RED, stroke_thickness=6):
            canvas.circle((-75, 0), 50)  # orange, thick red stroke
        canvas.circle((75, 0), 50)  # orange, thin stroke in the starting colour again
        canvas.draw(Circle((225, 0), 50), style=self.ring)  # blue, thick stroke
        with canvas.style(self.label):
            canvas.text("Four ways", (0, -120))


def main() raises:
    run[Styles]("Styles")
```

**A `Style` is a set of changes, kept to use again.** `Style(...)` names style parts as keywords,
such as `fill=` for what `canvas.fill(...)` sets. It holds only the parts it is given.
`Style(text_color=Color.BLUE, font_size=32)` says nothing about the fill or the stroke, so a shape
drawn inside its block keeps the ones set before it. So the two `with` forms do the same thing, and
`with canvas.style(self.label):` is `with canvas.style(text_color=..., font_size=...):` written once
and kept. A style you reuse is a field built in `__init__`, like `label` above. Building a style
takes a small allocation, while copying one costs almost nothing, since copies share its parts. So
in a loop that draws thousands of shapes, build the style once, before the loop, rather than writing
`Style(...)` out in each call.

**Give `canvas.draw` a style you have named**, `canvas.draw(button, style=ghost)`: it is applied
over the current style as a block's is, for that one call (see [Your own
types](canvas.md#your-own-types)). A style written out in the call reads better as a `with` block
around it, even for a single call.

As with the style calls, naming any part of the fill, stroke, or shadow switches that part on when
the style is applied, unless its `*_enabled` keyword says otherwise, so `Style(fill=Color.RED)`
fills.

**`s.with(...)` changes some parts of a style and keeps the rest.** It takes the same keywords as
`Style`, and is how to make a variant of a look without repeating it:

```mojo
# In `__init__`, building the `card` and `selected` fields:
var card = Style(fill=Color.WHITE, stroke=Color.GRAY, corner_radius=12)
var selected = card.with(stroke=Color.BLUE, stroke_thickness=3)
```

A part left out keeps its value, and so does a part given as `None`. To switch a part off, name its
switch: `card.with(stroke_enabled=False)`.

**`a.over(b)` layers one style over another:** each part `a` sets, and `b`'s for the rest. It is for
two styles you already have, such as a highlight kept as a style of its own and laid over several
looks: `highlight.over(card)`. `s.with(...)` is `Style(...).over(s)`.

**A style's parts are read with methods of the same names,** such as `card.corner_radius()` or
`card.fill()`. Each returns the part as it was given, or `None` when the style leaves it unset, so a
switch such as `card.stroke_enabled()` is an `Optional[Bool]`. A style never changes once built: to
change a part, build a new style with `with`, `card = card.with(corner_radius=8)`.

Printing a style shows only the parts it sets: `print(Style(fill=Color.RED))` prints
`Style(fill=Color(255, 0, 0, 255))`.

A keyword that takes a number (`stroke_thickness`, `shadow_blur`, `shadow_spread`, `font_size`,
`opacity`, and the like) accepts a whole number or a decimal alike, such as `12` or `1.5`.

**Corner radius** is part of the style only for shapes the canvas builds from numbers:
`canvas.corner_radius(radius)` rounds every `canvas.rectangle`, `triangle`, `polygon`, and `sector`
drawn after it. A shape value keeps its own radius (see [Corner
radius](../geometry/shapes.md#corner-radius)), so `with canvas.style(corner_radius=8):
canvas.draw(rect)` does not round `rect`.

## Colours by role

**A style can name a colour by what it is for,** with a `ColorRole`, wherever it takes a colour:
`Style(fill=ColorRole.PRIMARY)`, or `canvas.style(text_color=ColorRole.ON_SURFACE)`. The canvas's
colour scheme, `canvas.color_scheme()`, says which colour each role is: the light scheme unless set
with `canvas.set_color_scheme(scheme)`, or with `run`'s `color_scheme` or the `--dark` flag (see
[Running a program](../basics/programs.md#running-a-program)). A role always takes the current
scheme's colour, so a style follows the scheme when it changes, and what was drawn before keeps its
colours. The roles, and the schemes, are the ones a `UI`'s widgets are drawn in (see [Themes and
styling](../ui/themes.md#colours)):

```mojo
# In `__init__`:
canvas.set_color_scheme(ColorScheme.light())

# In `update`, with a `banner: Style` field built in `__init__` as
# `Style(fill=ColorRole.PRIMARY, text_color=ColorRole.ON_PRIMARY)`:
with canvas.style(self.banner):
    canvas.rectangle((0, canvas.top() - 30), canvas.width(), 60)
    canvas.text("Level 1", (0, canvas.top() - 30))
```

The style calls take a role too, wherever they take a colour: `canvas.fill(ColorRole.PRIMARY)`,
`canvas.stroke(ColorRole.OUTLINE, 2)`, `canvas.text_color(ColorRole.ON_SURFACE)`,
`canvas.tint(...)`, and `canvas.shadow(...)`. The style keeps the role, so a later
`canvas.set_color_scheme(...)` changes the colour of what is drawn after it. That includes a role
set in `__init__`, whichever of the two calls comes first there, and a dark mode switched on in
`update`, which every later frame starts in.

**A role can be translucent,** whichever colour the scheme gives it: `with(alpha=...)` and
`with_opacity(...)` work on a role as they do on a [colour](colours.md#named-colours).

```mojo
# In `update`: a panel that lets what is behind it show through.
canvas.fill(ColorRole.SURFACE_CONTAINER.with_opacity(0.8))
canvas.rectangle((0, 0), 300, 200)
```

## Tint, opacity, and blend modes

These three settings apply to everything a render call draws, images included, but never to
`background()`. A shape's fill and stroke never overlap, so a translucent shape is evenly
translucent, with no darker band where the two meet.

- **`canvas.tint(color)`** multiplies every colour of the call by `color`, channel by channel: the
  fill, a gradient's stops, the stroke, text, the shadow, and each pixel of an image or a pattern.
  The default, white, leaves the colours as they are. The tint's alpha multiplies with `opacity`.
  Where `fill`, `stroke`, and `text_color` each set one part, a tint recolours everything the call
  draws at once; to limit it to a few calls, set it with `with canvas.style(tint=...)`. Multiplying
  can only darken, so a tint can't flash a sprite white.
- **`canvas.opacity(a)`**, from 0 to 1, fades the whole call.
- **`canvas.blend_mode(mode)`** sets how the call combines with what is already drawn:

  | Mode | What it does |
  |---|---|
  | `NORMAL` | Paints over what is there (the default) |
  | `ADD` | Adds its colour to what is there, so overlaps grow brighter: glows, light, fire |
  | `SCREEN` | Brightens too, but more gently than `ADD`, so overlaps wash out less quickly |
  | `MULTIPLY` | Multiplies with what is there, so it can only darken: shade, ink, stains |
  | `SUBTRACT` | Takes its colour away from what is there, darkening towards black |
