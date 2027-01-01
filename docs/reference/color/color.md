# Color

```mojo
struct Color
```

A colour: red, green, and blue, each from 0 to 255, and an alpha from 0 (invisible) to 255 (opaque, the default).

`Color(200)` is a gray. Build one from text with `hex`, or from hue,
saturation, and value with `hsv`; the named colours (`RED`, `TRANSPARENT`,
…) are constants. `with`, `with_opacity`, `lighten`,
`darken`, `saturate`, `desaturate`, `shift_hue`, and `lerp` derive new
colours.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `TRANSPARENT = Color(0, 0, 0, 0)`
- `BLACK = Color(0)`
- `WHITE = Color(255)`
- `DARK_GRAY = Color(64)`
- `GRAY = Color(128)`
- `LIGHT_GRAY = Color(192)`
- `RED = Color(255, 0, 0, 255)`
- `GREEN = Color(0, 255, 0, 255)`
- `BLUE = Color(0, 0, 255, 255)`
- `CYAN = Color(0, 255, 255, 255)`
- `MAGENTA = Color(255, 0, 255, 255)`
- `YELLOW = Color(255, 255, 0, 255)`
- `ORANGE = Color(255, 128, 0, 255)`
- `PINK = Color(255, 128, 192, 255)`
- `PURPLE = Color(128, 0, 255, 255)`
- `BROWN = Color(128, 64, 0, 255)`

## Fields

- `red: UInt8`
- `green: UInt8`
- `blue: UInt8`
- `alpha: UInt8`

## Constructors

```mojo
@staticmethod
def __init__(out self, red: Number, green: Number, blue: Number, alpha: Number = 255)
```

A colour from channels written out or calculated, each rounded to a whole number and kept from 0 to 255: `Color(glow * 255, 0, 0)` is black for a `glow` below 0 and full red for one above 1.

Prefer it to `UInt8(glow * 255)`, which gives an unrelated number for
one outside 0 to 255.

```mojo
@staticmethod
def __init__(out self, gray: Number)
```

A grey from a channel written out or calculated, rounded to a whole number and kept from 0 to 255.

```mojo
@staticmethod
def __init__(out self, color: Color32)
```

The same colour in this type's precision: `Color32(color)` makes a `Color32` from a `Color`, and `Color(color)` turns it back. Nothing is lost either way, since both hold the same bytes.

### `readable_on`

```mojo
@staticmethod
def readable_on(background) -> Self
```

Black or white, whichever reads better on `background`: the one with more `contrast`.

```mojo
# In `update`, with the `panel` colour the text is drawn on:
canvas.text_color(Color.readable_on(panel))
```

### `hex`

```mojo
@staticmethod
def hex(rgb: Int) -> Self
```

Build a color from a packed literal: `Color.hex(0x336699)`.

It holds red, green, and blue only, so a number outside 0 to
`0xFFFFFF`, such as one with two more digits for an alpha, stops the
program. Write a colour with an alpha as a string,
`Color.hex("#33669980")`, or add it with `with(alpha=128)`.

A number whose first two of eight digits are `00` can't be told from
one of six digits: `0x00FF0080` is the same number as `0xFF0080`, so
it gives that opaque pink.

```mojo
@staticmethod
def hex(code: String) raises -> Self
```

Build a color from a CSS hex string: `Color.hex("#336699")`.

Accepts `#rgb`, `#rgba`, `#rrggbb`, and `#rrggbbaa`; the leading `#` is
optional and case does not matter. The short forms double each digit,
as CSS does, so `"#f80"` is `"#ff8800"`. Alpha defaults to opaque.

This is the form to paste into from a design tool, and the only one
that carries alpha in a single token. `hex(Int)` stays the form for a
literal written in source, since a parse can raise and so cannot run
at compile time.

**Raises** If the string is not one of the four accepted lengths, or holds a
character that is not a hex digit.

### `from_fractions`

```mojo
@staticmethod
def from_fractions(red: Number, green: Number, blue: Number, alpha: Number = 1) -> Self
```

Build a colour from channels written as fractions, from 0 (none) to 1 (full), as shaders often calculate them: `Color32.from_fractions(1, 0.5, 0)` is orange. Each is kept from 0 to 1, and NaN gives 0.

### `hsv`

```mojo
@staticmethod
def hsv(hue: Number, saturation: Number, value: Number) -> Self
```

Build a colour from hue in degrees (wraps) and saturation and value in 0..1.

Hue cycling is the point: `Color.hsv(app.time.frame_count() % 360, 1, 1)`
sweeps the spectrum without hand-mixing channels.

### `oklch`

```mojo
@staticmethod
def oklch(lightness: Number, chroma: Number, hue: Number) -> Self
```

Build a colour from OKLCH: perceived lightness from 0 (black) to 1 (white), chroma (how colourful, 0 for a grey, up to about 0.32 for the most vivid colours a screen shows) and hue in degrees (wraps).

Unlike HSV's value, equal steps of lightness look like equal steps
to the eye, whatever the hue: a yellow and a blue at the same
lightness look about as light as each other. A colour too vivid for
the screen to show is brought inside by lowering its chroma, keeping
its lightness and hue.

## Methods

### `luminance`

```mojo
def luminance(self) -> Float64
```

WCAG relative luminance, 0.0 (black) to 1.0 (white).

Answers "is this background light or dark", with 0.18 as the
crossover. To pick black or white text for it, call
`Color.readable_on(background)`.

### `contrast`

```mojo
def contrast(self, other: Self) -> Float64
```

The WCAG contrast ratio of this colour and `other`, the same either way round: 1 for two colours as light as each other, up to 21 for black and white. Text needs at least 4.5 to read comfortably on a background, and large text at least 3.

Alpha is left out, so composite a translucent colour first, as in
`text.over(panel).contrast(panel)`.

### `to_hsv`

```mojo
def to_hsv(self) -> Tuple[Float64, Float64, Float64]
```

Inverse of `hsv`: hue in degrees, saturation, and value in 0..1.

Hue is 0.0 for grays, which have none.

### `over`

```mojo
def over(self, dst: Self) -> Self
```

Composite this colour over `dst`, source-over.

`self.alpha` decides how much of `self` shows through. Compositing over an
opaque colour yields an opaque colour, so this is what a background
fill does against the framebuffer.

Over a translucent `dst`, each colour counts by how much of it shows:
`self` by its alpha, `dst` by its own alpha times what `self` leaves
uncovered. So a translucent colour over a transparent one is itself,
not darkened towards the transparent colour's channels.

### `with`

```mojo
def with(
    self,
    *,
    red: OptionalNumber = None,
    green: OptionalNumber = None,
    blue: OptionalNumber = None,
    alpha: OptionalNumber = None,
) -> Self
```

This colour with the channels named changed, and the rest kept.

`Color.RED.with(alpha=128)` is red, half transparent, and
`base.with(red=200)` is `base` with more red. A channel is rounded to
a whole number and kept from 0 to 255. An alpha is from 0 to 255 too,
not a fraction: `with_opacity(0.5)` takes one from 0 to 1, and
`with(alpha=0.5)` doesn't compile.

```mojo
def with(self, *, alpha: FloatLiteral) -> Self
```

This colour with the alpha written out, such as `with(alpha=128.0)`. One between 0 and 1 doesn't compile, since it would be invisible: use `with_opacity(0.5)`.

### `with_opacity`

```mojo
def with_opacity(self, opacity: Number) -> Self
```

This colour with its alpha set from a fraction: 0 is invisible, 1 opaque, and `Color.RED.with_opacity(0.5)` is red, half transparent.

It replaces the alpha the colour had, as `with(alpha=...)` does. An
`opacity` below 0 or above 1 gives the nearer of the two, and NaN
gives 0.

### `to_hex`

```mojo
def to_hex(self) -> String
```

This colour as a hex code, which `hex` reads back: `"#336699"`, or `"#33669980"` with the alpha when it isn't opaque.

### `to_fractions`

```mojo
def to_fractions(self) -> Tuple[Float64, Float64, Float64, Float64]
```

Inverse of `from_fractions`: red, green, blue, and alpha, each from 0 to 1, to calculate with: `var (r, g, b, a) = color.to_fractions()`.

### `to_oklch`

```mojo
def to_oklch(self) -> Tuple[Float64, Float64, Float64]
```

Inverse of `oklch`: perceived lightness from 0 to 1, chroma, and hue in degrees from 0 to 360. Hue is 0.0 for greys, which have none.

### `lighten`

```mojo
def lighten(self, amount: Number) -> Self
```

This colour made lighter by `amount`, from 0 (unchanged) to 1 (white), its hue and alpha kept: `Color.BLUE.lighten(0.1)`.

It adds `amount` to the colour's `oklch` lightness, so the same amount
looks like the same step on any colour. An `amount` below 0 darkens,
and NaN changes nothing.

### `darken`

```mojo
def darken(self, amount: Number) -> Self
```

This colour made darker by `amount`, from 0 (unchanged) to 1 (black): `lighten` the other way.

### `saturate`

```mojo
def saturate(self, amount: Number) -> Self
```

This colour made more vivid by a fraction of how vivid it is: `saturate(0.5)` is half as vivid again, as far as the screen can show. Its lightness, hue, and alpha are kept, and a grey stays grey.

An `amount` below 0 makes it less vivid, and NaN changes nothing.

### `desaturate`

```mojo
def desaturate(self, amount: Number) -> Self
```

This colour made less vivid by `amount`, from 0 (unchanged) to 1 (a grey as light as it was): `saturate` the other way.

### `shift_hue`

```mojo
def shift_hue(self, degrees: Number) -> Self
```

This colour with its hue moved `degrees` round the colour wheel, as light and as vivid as before, as far as the screen can show: `shift_hue(180)` is its opposite. Its alpha is kept, a grey has no hue to move, and NaN or an infinity changes nothing.

The hue is `oklch`'s, in degrees as in `hsv`, and wraps.

### `lerp`

```mojo
def lerp(self, other: Self, t: Number) -> Self
```

A new colour `t` of the way from this one to `other`, `t` clamped to 0..1; this one is unchanged. Mixes in sRGB, like a paint program's gradient, not perceptually uniform, but what the eye expects from two swatches.

Each colour counts by how much of it shows, as in a `Gradient`: a
fade to `TRANSPARENT` keeps its colour as it goes, rather than
darkening towards the transparent colour's black.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```

### `__add__`

```mojo
def __add__(self, other: Self) -> Self
```

The light of both colours together, channel by channel, each kept to 255. Like every sum of colours, it keeps the left one's alpha.

### `__sub__`

```mojo
def __sub__(self, other: Self) -> Self
```

This colour with `other`'s light taken away, channel by channel, none below 0. Keeps this one's alpha.

### `__mul__`

```mojo
def __mul__(self, other: Self) -> Self
```

This colour seen through `other`, as a tint: each channel scaled by `other`'s as a fraction, so white changes nothing and black gives black. Keeps this one's alpha.

```mojo
def __mul__(self, scale: Number) -> Self
```

This colour's light scaled, its alpha kept: `color * 0.5` has half of each channel. Each is rounded and kept from 0 to 255.

### `__rmul__`

```mojo
def __rmul__(self, scale: Number) -> Self
```

`scale * color`, the same as `color * scale`.
