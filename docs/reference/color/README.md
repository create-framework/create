# create.color

Colours: `Color`, `Color32`, `Alpha`, and `BlendMode`, and the colour schemes that name colours by what they are for: `ColorScheme`, `ColorRole`, and `OptionalColor`.

## Types

| Type | Description |
|---|---|
| [`Alpha`](alpha.md) | How opaque a colour is, as a whole number from 0 (invisible) to 255 (opaque), or `None` where it may be left out. A number outside them is kept to the nearer of the two. |
| [`Color`](color.md) | A colour: red, green, and blue, each from 0 to 255, and an alpha from 0 (invisible) to 255 (opaque, the default). |
| [`Color32`](color32.md) | A `Color` that calculates in `Float32`, the precision graphics cards calculate in, for a `Shader`. It does everything a `Color` does, and holds the same bytes, so `Color32(color)` makes one from a `Color`, and `Color(color)` turns it back, with nothing lost. |
| [`BlendMode`](blendmode.md) | How a shape, glyph, or image combines with what is already rendered. |
| [`ColorScheme`](colorscheme.md) | The colours widgets are drawn in, as pairs of roles: each colour a widget is filled with, and the `on_` colour for text and icons drawn on it, chosen to read well together. A program gives its scheme to the canvas with `canvas.set_color_scheme(scheme)`, which widgets are drawn in, and draws its own things in it too, such as `canvas.background(scheme.background)`. A style names a role with `ColorRole`, such as `Style(fill=ColorRole.PRIMARY)`, and `scheme[role]` is the colour the scheme gives it. |
| [`ColorRole`](colorrole.md) | A colour named by what it is for, such as `ColorRole.PRIMARY`, rather than by its channels: the colour scheme in use decides which colour it is. |
| [`OptionalColor`](optionalcolor.md) | A colour that may be left out: a `Color`, a `ColorRole` that the colour scheme turns into a colour, or `None`. |
