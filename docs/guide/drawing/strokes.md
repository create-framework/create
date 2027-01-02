# Strokes

The stroke is the line drawn along a shape's edge. A line or curve has no edge of its own, so its
stroke is drawn along the line itself. This page covers its colour and thickness, where it sits
against a shape's edge, how its ends and corners look and how to break it into dashes.

## Colour and thickness

`canvas.stroke(color, thickness)` sets the stroke's colour and thickness, in units, and switches it
on. `canvas.stroke(thickness=3)` changes the thickness alone and keeps the colour.
`disable_stroke()` switches the stroke off while remembering both, and `enable_stroke()` switches it
back on. The stroke starts in the colour scheme's `ColorRole.ON_SURFACE` and 1 unit thick. In
`Style` and `canvas.style(...)` the keywords are `stroke=` and `stroke_thickness=`.

**A stroke is never thinner than a pixel.** One that would be, such as a stroke 1 unit thick in a
window half the design's size, is drawn one pixel thick, so thin lines stay visible.

The stroke has four more settings: where it sits (`stroke_alignment`), how its ends look
(`stroke_cap`), how it turns a corner (`stroke_join`) and whether it is broken into dashes
(`stroke_dash`). [lib/examples/strokes](../../../lib/examples/strokes/main.mojo) shows each of them
on a tab of its own.

## Where the stroke sits

**`stroke_alignment(...)`** decides where a shape's stroke sits against its edge: inside it
(`StrokeAlign.INSIDE`, the default), centred on it (`StrokeAlign.CENTER`) or outside it
(`StrokeAlign.OUTSIDE`). Processing always centres the stroke, so a shape stroked there is larger
than its numbers say by half the stroke's thickness. With `INSIDE`, a shape is exactly as big as its
numbers say, however thick the stroke.

The fill always stops where the stroke starts, so with `OUTSIDE` the fill covers the whole shape.

- Alignment applies only to shapes, which have an inside: rectangles, circles, ellipses, capsules,
  triangles, sectors, and polygons. Lines and curves have no inside, so their stroke is always
  centred. A self-crossing polygon's seams, the edges that run through its inside, stay centred
  under every alignment.
- With `INSIDE`, nothing is drawn outside the shape, so what you see is exactly what `contains`,
  `intersects`, and `clip` use.
- A stroke thick enough to reach the middle of a shape leaves no room for the fill, so it covers the
  whole shape in the stroke's colour.
- A flat shape, such as a rectangle 0 high or a capsule with no radius, has no inside, so an
  `INSIDE` stroke draws nothing. A centred or outside stroke still runs along its outline.
- Shadows and a gradient fill follow the shape, not the stroke, so a gradient spans the true shape
  whatever the alignment.

## How the ends look

**`stroke_cap(...)`** sets how an open stroke ends: the stroke of a `Line`, `Arc`, `Bezier`, `Path`,
or open `Spline`:

| Cap | End |
|---|---|
| `StrokeCap.FLAT` | Stops flush at the end point (the default) |
| `StrokeCap.ROUND` | Adds a half disc round the end point |
| `StrokeCap.SQUARE` | Reaches half the thickness past the end point, square |

- A closed curve and a shape's stroke have no ends, unless they are dashed: then every dash has two.
- A line of zero length draws nothing with `FLAT`, a dot with `ROUND`, and an upright square with
  `SQUARE`. `canvas.point` draws a dot whatever the cap, round unless it is `SQUARE`.
- The caps are blended onto the frame together with the stroke, as one, whether it is translucent or
  not, and are part of its shadow. So segments drawn end to end with `ROUND` caps meet without
  notches.

## How the corners look

**`stroke_join(...)`** sets how a stroke turns a corner, such as the points of a star or a triangle:

| Join | Corner |
|---|---|
| `StrokeJoin.MITER` | The two edges carried on until they meet, in a point (the default) |
| `StrokeJoin.ROUND` | Rounded, by a circle as wide as the stroke |
| `StrokeJoin.BEVEL` | Cut off straight across the corner |

```mojo
# In `update`: a thick outline round a star, with round corners.
canvas.stroke(Color.BLACK, 12)
canvas.stroke_join(StrokeJoin.ROUND)
canvas.draw(Polygon.star((0, 0), 100, 40, 5))
```

- **The sharper the corner, the longer the mitre.** So a corner whose point would reach more than
  twice the stroke's thickness past it is bevelled even under `MITER`, rather than shooting a long
  spike out past the shape. That is any corner sharper than about 29°. The limit is SVG's default;
  HTML canvas and Processing allow a longer point, so they bevel only corners sharper than about
  11.5°.
- **The join shapes the outside of the turn.** The inside of a turn is always a sharp point, where
  the two edges cross.
- **An `INSIDE` stroke keeps a shape's convex corners sharp.** Its outer edge is the shape's own, so
  the join shows only on its inner edge, at the corners that point inwards, such as a star's inner
  points or the notch of an L. Move the stroke out with `StrokeAlign.CENTER` or `OUTSIDE` to see the
  join on every corner.
- **Where an outline turns straight back**, as at each end of a flat shape, a `ROUND` join turns a
  half disc round the end, and `MITER` and `BEVEL` stop the stroke square there, since a mitre that
  long is always bevelled. A capsule with no radius keeps its ends round whatever the join, as at
  any radius.
- **A rounded corner stays as it is.** `corner_radius` rounds the shape itself, fill and stroke, and
  a rounded corner has no sharp turn for the join to change.
- **A curve turns too gently for the join to show**, except at a cusp, where it turns sharply. A
  circle or an ellipse has no corners at all.
- **A shadow's spread follows the join too**, so a mitred shape's shadow keeps its sharp corners,
  and a round-joined one's corners are rounded.

## Dashes

**`stroke_dash(...)`** breaks a stroke into dashes, on every kind of shape. The presets scale with
the stroke's thickness, so they look the same on a thin stroke and a thick one. `StrokeDash(...)`
takes exact lengths instead, in the same units as the thickness:

| Value | Stroke |
|---|---|
| `StrokeDash.SOLID` | Unbroken (the default) |
| `StrokeDash.DASHED` | Dashes 3 thicknesses long, about 2 apart |
| `StrokeDash.DOTTED` | Round dots as wide as the stroke, about 2 thicknesses apart |
| `StrokeDash(12, 6)` | Dashes 12 long, 6 apart |
| `StrokeDash(12, 4, 2, 4)` | Up to four pairs of dash and gap lengths, repeated (dash-dot here) |

```mojo
# In `update`: marching ants round a selection.
var ants = StrokeDash(6, 6).with(offset=app.time.elapsed * 20)
with canvas.style(stroke=Color.BLACK, fill_enabled=False, stroke_dash=ants):
    canvas.draw(self.selection)
```

**The presets fit the stroke.** `DASHED` and `DOTTED` widen or narrow their gaps a little so the
dashes come out even: a whole number of them round a closed outline, with one centred where the
pattern starts, and one at each end of a line or a curve. A dash keeps its length and a dot its
size; only the gaps change. A line too short for a dash at each end is drawn solid. The lengths
given to `StrokeDash(...)` are exact, and never stretched.

**Each dash is a stroke of its own.** `stroke_cap` finishes both its ends, and a dash that runs
round a corner turns it as `stroke_join` says. A dot is a dash of no length, so `StrokeDash(0, 8)`
draws dots under `ROUND`, squares under `SQUARE`, and nothing under `FLAT`; `DOTTED` is round
whatever the cap. Caps that reach into each other overlap, which shows on a translucent stroke.

**Where the pattern starts** depends on the shape, and from there it runs along the outline:

- a line from its start, and a curve from its first point;
- a polygon or triangle from its first vertex, through the others in their order;
- a rectangle from its top-left corner, and a circle or ellipse from its right-most point, both
  counter-clockwise;
- a sector from its tip, out along its start radius.

`with(offset=...)` starts the pattern that far into it, so raising the offset a little every frame
moves the dashes back along the stroke, as the marching ants above do. On a closed outline, a dash
that runs past the start is one dash with the dash there. Exact lengths aren't stretched to fit, so
where they come round to the start, a dash can meet a shorter one; the presets always fit.

A few more details:

- **Lengths are measured along the middle of the stroke**, after `stroke_alignment` has placed it.
  The fill still meets the stroke's inner edge, so a gap shows what is behind the shape; with
  `OUTSIDE` the fill lies under the gaps.
- **A dash never leaves the solid stroke.** Each covers what the solid stroke would there, so on a
  shape thinner than the stroke, the dashes stop at its far edge, as the solid stroke does.
- **Shadows:** a stroke alone casts its dashes, while a filled shape casts its whole silhouette,
  gaps included.
- A pattern that repeats in less than a pixel on the screen couldn't be seen, so it is drawn solid.
