# Colours

Every colour in Create is a `Color`: the fill, the stroke, text, shadows, the background, and the
stops of a gradient. This page explains how a colour is made up, the ways to write one, and how to
mix and fade colours.

## Red, green, blue, and alpha

A screen makes every colour it shows by mixing red, green, and blue light, so a `Color` is three
numbers, one for each, from 0 (none of that light) to 255 (as much as possible). All three at 0 is
black, all three at 255 is white, and equal amounts of each make a grey. A fourth number, the
**alpha**, is how opaque the colour is, from 0 (invisible) to 255 (fully opaque). It is 255 when you
leave it out:

```mojo
# In `update`:
canvas.fill(Color(255, 128, 0))  # orange: full red, half green, no blue
canvas.fill(Color(255, 128, 0, 128))  # the same orange, half transparent
canvas.fill(Color(200))  # one number is a grey: Color(200, 200, 200)
```

Each number is rounded to a whole number and kept from 0 to 255. So one you calculated works too:
`Color(brightness * 255)` is white for a `brightness` of 1 or more.

A translucent colour lets what is behind it show through, blended with it by its alpha.

The four numbers are the colour's fields, `red`, `green`, `blue`, and `alpha`, so you can read each
one, such as to check whether a pixel is transparent:

```mojo
# In `update`, with an `image` field:
var color = self.image.pixel(0, 0)
if color.alpha == 0:
    print("the corner is transparent")
```

## Named colours

The common colours have names, so you don't need to remember their numbers: `BLACK`, `WHITE`,
`DARK_GRAY`, `GRAY`, `LIGHT_GRAY`, `RED`, `GREEN`, `BLUE`, `CYAN`, `MAGENTA`, `YELLOW`, `ORANGE`,
`PINK`, `PURPLE`, `BROWN`, and `TRANSPARENT`, which is invisible.

```mojo
# In `update`:
canvas.fill(Color.RED)
canvas.fill(Color.RED.with_opacity(0.25))  # red, mostly transparent
```

`with_opacity(...)` gives the same colour at another opacity, as a fraction from 0 (invisible) to 1
(opaque). `with` changes the channels you name and keeps the rest, so `base.with(red=200)` is `base`
with more red. Its channels are from 0 to 255, the alpha included, and each is kept in that range:
`color.with(alpha=128)` is the same as `color.with_opacity(0.5)`.

**An alpha is a whole number, not a fraction.** An alpha of 0.5 would be half of 1 out of 255, which
is invisible. So `color.with(alpha=0.5)` and `Color(255, 0, 0, 0.5)` don't compile, nor does an
alpha from a `Float64` variable, and the error points to `with_opacity`. Use `with_opacity` for an
alpha you calculate too: `color.with_opacity(fade)` fades a colour in as `fade` goes from 0 to 1.

Like every method of a value in Create, `with` and `with_opacity` return a new colour and leave the
one they were called on as it was.

## Hex codes

Design tools, colour pickers, and web pages write colours as **hex codes**, such as `#336699`: a `#`
and then two hexadecimal digits each for red, green, and blue. `Color.hex` reads them, so a colour
can be copied straight from one of those tools:

```mojo
# In `update`:
canvas.fill(Color.hex("#336699"))
canvas.fill(Color.hex("#33669980"))  # two more digits are the alpha
canvas.fill(Color.hex("#369"))  # the short form: the same as #336699
```

The forms are `#rgb`, `#rgba`, `#rrggbb`, and `#rrggbbaa`, with or without the `#`. A code written
in the program is checked as it compiles, so a mistyped one is an error there. `Color.hex` also
reads a `String` the program has as it runs, such as one from a settings file, and then raises an
error for one that isn't a hex code.

`color.to_hex()` goes the other way: `"#336699"`, or `"#33669980"` for a colour that isn't opaque,
such as to save a colour the player picked.

## Hue, saturation, and value

Red, green, and blue are how a screen thinks about colour, but not how people usually do. "A
slightly darker, less intense blue" is hard to turn into three numbers. **HSV** describes a colour
the way people tend to:

- The **hue** is which colour it is, as an angle in degrees round a colour wheel: 0 is red, 60
  yellow, 120 green, 180 cyan, 240 blue, 300 magenta; 360 is back to red.
- The **saturation**, from 0 to 1, is how intense it is: 0 is a grey, and 1 the purest form of the
  hue.
- The **value**, from 0 to 1, is how bright it is: 0 is black, and 1 as bright as the colour gets.

```mojo
# In `update`:
canvas.fill(Color.hsv(200, 0.8, 1.0))  # a bright sky blue
canvas.fill(Color.hsv(200, 0.8, 0.5))  # the same blue, darker
canvas.fill(Color.hsv(200, 0.3, 1.0))  # the same blue, paler
```

Because the hue wraps round, moving it steadily cycles through the rainbow, which is the usual way
to make a colour that keeps changing:

```mojo
# In `update`: a colour that runs through the whole rainbow every 6 seconds.
canvas.fill(Color.hsv(app.time.elapsed * 60, 1.0, 1.0))
```

`color.to_hsv()` goes the other way, returning a colour's hue, saturation, and value, so you can
take an existing colour and change only its brightness, for example.

## Lightness that looks even

HSV's value has a catch: it says how bright a colour is to the screen, not to the eye. Yellow and
blue at the same value look very different: the yellow bright, the blue dark. So stepping the value
in equal amounts doesn't look like equal steps, and two colours picked at "the same brightness"
often don't match.

**OKLCH** fixes that. It describes a colour as:

- The **lightness**, from 0 (black) to 1 (white), as the eye sees it: a yellow and a blue at the
  same lightness look about as light as each other, and equal steps look equal.
- The **chroma**, how colourful it is: 0 is a grey, and the most vivid colours a screen can show
  reach about 0.32. How far a colour can go depends on its hue and lightness.
- The **hue**, in degrees round a colour wheel, as in HSV, though the wheel is spaced differently:
  about 30 is red, 110 yellow, 145 green, 265 blue.

```mojo
# In `update`: three hues at one lightness and chroma, which look equally light.
canvas.fill(Color.oklch(0.7, 0.12, 30))  # a soft red
canvas.fill(Color.oklch(0.7, 0.12, 110))  # a yellow, no brighter-looking
canvas.fill(Color.oklch(0.7, 0.12, 265))  # a blue, no darker-looking
```

Use it to make sets of colours that belong together, such as a palette where every colour has the
same lightness, or a ramp from dark to light that steps evenly. A chroma too high for the screen to
show at that lightness and hue is brought down until the colour fits, keeping its lightness and hue,
so `Color.oklch` always gives a colour you can draw. `color.to_oklch()` goes the other way. Reach
for HSV when you want to sweep the rainbow quickly, and OKLCH when colours have to look right
together.

## Changing a colour

Five methods change a colour you already have, each keeping the rest of it, its alpha included:

```mojo
# In `update`, with a `base` colour:
canvas.fill(base.lighten(0.1))  # a step lighter, such as under the mouse
canvas.fill(base.darken(0.1))  # a step darker
canvas.fill(base.saturate(0.5))  # half as vivid again
canvas.fill(base.desaturate(0.5))  # half as vivid; 1 makes a grey
canvas.fill(base.shift_hue(180))  # the opposite colour
```

- **`lighten` and `darken`** move the lightness by an amount from 0 to 1. They use
  [OKLCH](#lightness-that-looks-even)'s, so the same amount looks like the same step on a yellow as
  on a blue.
- **`saturate` and `desaturate`** scale how vivid the colour is by a fraction of what it was. A grey
  stays grey, and no colour goes past what the screen can show.
- **`shift_hue`** moves the hue round the colour wheel by a number of degrees. 120 and 240 give two
  colours that go with the first, equally spaced round the wheel.

## Mixing colours

`a.lerp(b, t)` mixes two colours: `t` is how far to go from `a` towards `b`, from 0 (all `a`) to 1
(all `b`), so 0.5 is halfway between them. It is the way to fade smoothly from one colour to
another:

```mojo
# In `update`: a health bar that turns from green to red as health runs out.
canvas.fill(Color.RED.lerp(Color.GREEN, self.health / self.max_health))
```

**A fade to `TRANSPARENT` keeps its colour.** Each colour counts by how much of it shows, so
`Color.RED.lerp(Color.TRANSPARENT, 0.5)` is red at half opacity, not a darker red.

A `t` outside 0 to 1 carries on past either colour, as it does for numbers, as far as each channel's
0 to 255 allows. To stop at the two colours, keep it in range: `a.lerp(b, clamp(t, 0, 1))`. How
`lerp` works for numbers, and why it is so useful, is in [Interpolation](../math/interpolation.md).

## Adding and scaling light

Colours can be added, subtracted, and multiplied, which works on their red, green, and blue as
amounts of light. Each result is kept from 0 to 255, and the colour on the left keeps its alpha:

```mojo
# In `update`, with `base` and `glow` colours:
canvas.fill(base * 0.5)  # half the light
canvas.fill(base + glow * 0.3)  # some of the glow's light added
canvas.fill(base * Color.YELLOW)  # base seen through yellow glass: its blue is gone
```

`color.to_fractions()` gives the red, green, blue, and alpha as fractions from 0 to 1, and
`Color.from_fractions(red, green, blue)` makes a colour from them. Use them for a longer
calculation, since each sum of colours rounds its result to whole numbers.

## Light or dark

`color.luminance()` is how bright a colour looks to the eye, from 0 (black) to 1 (white). Green
looks much brighter than blue at the same strength, and luminance takes that into account.

**`Color.readable_on(background)` picks the text colour for a background:** black or white,
whichever reads better on it.

```mojo
# In `update`, with the `panel` colour the text is drawn on:
canvas.text_color(Color.readable_on(panel))
```

**`a.contrast(b)` says how well two colours of your own read together,** as a number from 1 (equally
light, so text would be invisible) to 21 (black on white). Text needs at least 4.5 to read
comfortably, and large text at least 3. These are the levels the web's accessibility guidelines ask
for.
