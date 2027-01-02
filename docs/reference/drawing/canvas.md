# Canvas

```mojo
struct Canvas
```

One frame: the geometry and the rendering API.

This is the object a program is handed to render a frame with. `width`/`height`
are the screen extent and `left`/`right`/`bottom`/`top` its edges: use
those rather than width arithmetic, since the origin is centred and two of
them are negative. `scale` is the autoscale factor. These are in screen space, which the
camera doesn't move: `canvas.camera` changes where the world is drawn,
not the geometry of the screen.

A `mut` parameter because the program renders on it, and the recording it
appends to is the frame's whole output. What it does *not* carry is a
setting, the clock, or input: everything that outlives a frame is in
`App`, handed to `update` beside it. A `Canvas` that carried a dial would be offering to
change something it is not around to see the effect of.

The canvas the loop hands to `__init__` and `update` is built fresh each
frame and dropped before the frame is presented, so don't keep it in a
field.

`Canvas(width, height)` builds an *offscreen* canvas instead: a program's
own, drawn into with the same calls and read back with `color_at` and
`snapshot`, which may be kept as a field across frames. It starts
transparent, and has no frames to present: each read replays what has
been drawn since the last one onto its own pixels, so drawing after a
read lands on what is already there.

**It takes no parameters, and holds no `Surface`.** A `Canvas` touches no
pixels: it records, and the backend replays onto a `Surface` the canvas
never sees. So no origin parameter ties it to a framebuffer, which would
appear in every `Program.update` signature and stop an existing `Canvas`
from being pointed at a new framebuffer. Don't add a `Surface` field or a
parameter to hold one.

Its extent comes from the `Viewport` rather than from a framebuffer. The
two can disagree for one frame after a resize, which is harmless here: the
extent is only used for coordinate arithmetic, and the replay clips against
the real surface it is handed.

A render call touches no pixels: it appends a `RenderCommand` to the backend's
recording, and the backend replays the whole frame afterwards. So a
`Canvas` is a recorder, and the geometry it records is *local* (the shape
as the program asked for it, paired with the current transform), never
device pixels. A style is resolved at record time, so a later `fill(...)`
cannot reach back and change what an earlier command paints.

Every pixel write blends source-over, so a fill, stroke, image, glyph, or
`background` with `a < 255` composites with what is already there,
unless `blend_mode` picks another way to combine them.

Implements `Deinitable`, `Movable`.

## Fields

- `camera: Camera`: The camera the canvas draws through: which part of world space the canvas shows. Move it, and what is drawn after moves with it, in the same frame. It lasts from one frame to the next, like the autoclear and the colour scheme, so a camera set up in `__init__` holds until the program moves it. `canvas.overlay()` suspends it for a block.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    width: Number,
    height: Number,
    *,
    pixel_scale: Number = 1,
    antialiasing: Antialiasing = Antialiasing.MEDIUM,
    color_scheme: Optional[ColorScheme] = None,
) raises
```

An offscreen canvas of `width` by `height` screen units, with `pixel_scale` pixels to the unit: `pixel_scale=canvas.pixel_scale()` matches the window's density. The program stops unless `width`, `height`, and `pixel_scale` are each more than 0.

Screen space as on the frame canvas: origin centred, y up. Always
rasterised on the CPU, whatever backend the program runs on; what
comes out of it is an `Image`, which any canvas can draw.

Its colour roles and starting style come from a scheme of its own,
`color_scheme`, or `ColorScheme.light()` when none is given, whatever
the frame canvas's is. To draw in the frame's, pass
`color_scheme=canvas.color_scheme()`.

## Methods

### `width`

```mojo
def width(self) -> Float64
```

The width in screen units, `right() - left()`: the design width under `Autoscale.FIT`, more under `EXTEND` as the window grows (by a fraction of a unit too, as the window's pixels divide out), the window's pixels under `OFF`. Rebuilt every frame.

### `height`

```mojo
def height(self) -> Float64
```

The height in screen units, `top() - bottom()`; see `width`.

### `bounds`

```mojo
def bounds(self) -> Rectangle
```

The screen as a rectangle in screen space, `left()` to `right()` and `bottom()` to `top()`: centred on the origin, `width()` by `height()`. What `snapshot` and `clip` take, and what `contains` asks whether something is on the screen.

```mojo
def bounds(self, text: Text) -> Rectangle
```

The rectangle `text` covers when drawn in the current style: as wide as its widest line and as tall as `text_height` measures it, placed where `text_alignment` anchors it on `text.position`.

```mojo
# In `update`, with a `caption: Text` field: a plate behind it.
var plate = canvas.bounds(self.caption).inset(-8)
with canvas.style(fill=Color.BLACK, text_color=Color.WHITE):
    canvas.draw(plate)
    canvas.draw(self.caption)
```

It is in the space the text is drawn in, as a shape's `bounds` is,
and measured at the current transform's scale, so it matches what
`canvas.draw(text)` draws there.

```mojo
def bounds(mut self, text: Text, *, style: Style) -> Rectangle
```

The rectangle `text` covers when drawn in `style`, applied over the current style as `canvas.draw(text, style=style)` applies it.

### `pixel_scale`

```mojo
def pixel_scale(self) -> Float64
```

Pixels per screen unit: what font size, stroke thickness, and image size are scaled by. On the window's canvas, the frame's pixel density times the design's scale under autoscale.

### `left`

```mojo
def left(self) -> Float64
```

Screen x of the left edge: negative, since the origin is centred.

### `right`

```mojo
def right(self) -> Float64
```

Screen x of the right edge: positive, since the origin is centred.

### `bottom`

```mojo
def bottom(self) -> Float64
```

Screen y of the bottom edge: negative, since y grows upward.

### `top`

```mojo
def top(self) -> Float64
```

Screen y of the top edge: positive, since y grows upward.

### `translate`

```mojo
def translate(mut self, delta: Vector)
```

Move everything drawn after this, until the end of the frame, by `delta`, as Processing's `translate` does.

It applies inside whatever transform is already current, so a
`rotate` after it turns about the point it moved to. Wrap the
drawing in `with canvas.transform():` to undo it when the block
ends.

```mojo
with canvas.transform():
    canvas.translate(Vector(100, 0))
    canvas.rotate(PI / 4)
    canvas.rectangle((0, 0), 40, 40)  # turned about (100, 0)
```

### `rotate`

```mojo
def rotate(mut self, angle: Number, *, about: Point = Point(Number(0), Number(0)))
```

Turn everything drawn after this, until the end of the frame, counter-clockwise by `angle` radians about the point `about`: the current origin unless given, as Processing's `rotate` does. See `translate`.

### `scale`

```mojo
def scale(mut self, factor: Number, *, about: Point = Point(Number(0), Number(0)))
```

Make everything drawn after this, until the end of the frame, `factor` times as big about the point `about`, which stays where it is: the current origin unless given, as Processing's `scale` does. See `translate`.

```mojo
def scale(
    mut self,
    horizontal: Number,
    vertical: Number,
    *,
    about: Point = Point(Number(0), Number(0)),
)
```

Stretch everything drawn after this, until the end of the frame, by `horizontal` across and `vertical` up and down about the point `about`, which stays where it is: the current origin unless given. A negative value mirrors. See `translate`.

### `transform`

```mojo
def transform(mut self) -> _TransformGuard[origin_of(self)]
```

Keep the current transform for a `with` block, and restore it when the block ends, as Processing's `pushMatrix` and `popMatrix` do.

`translate`, `rotate`, and `scale` inside the block are undone at its
end, so a helper that draws with them doesn't change what its
caller draws next.

```mojo
with canvas.transform():
    canvas.translate(Vector(self.position))
    canvas.rotate(self.angle)
    canvas.rectangle((0, 0), 40, 40)
```

```mojo
def transform(mut self, transform: Transform) -> _TransformGuard[origin_of(self)]
```

Apply `transform` to everything drawn inside a `with` block, on top of the current transform, and restore the current transform when the block ends.

```mojo
with canvas.transform(Transform(translation=Vector(50, 50))):
    canvas.rectangle((0, 0), 100, 100)
```

The block restores the transform on exit, including on an early
return or a raise.

### `style`

```mojo
def style(
    mut self,
    *,
    fill: OptionalFill = None,
    fill_enabled: Optional[Bool] = None,
    stroke: OptionalColor = None,
    stroke_thickness: OptionalNumber = None,
    stroke_enabled: Optional[Bool] = None,
    stroke_alignment: Optional[StrokeAlign] = None,
    stroke_cap: Optional[StrokeCap] = None,
    stroke_join: Optional[StrokeJoin] = None,
    stroke_dash: Optional[StrokeDash] = None,
    corner_radius: OptionalNumber = None,
    text_color: OptionalColor = None,
    font: Optional[Font] = None,
    font_size: OptionalNumber = None,
    font_weight: Optional[FontWeight] = None,
    italic: Optional[Bool] = None,
    line_spacing: OptionalNumber = None,
    text_alignment: Optional[TextAlign] = None,
    tint: OptionalColor = None,
    opacity: OptionalNumber = None,
    blend_mode: Optional[BlendMode] = None,
    shadow: OptionalColor = None,
    shadow_offset: Optional[Vector] = None,
    shadow_blur: OptionalNumber = None,
    shadow_spread: OptionalNumber = None,
    shadow_inset: Optional[Bool] = None,
    shadow_follows_transform: Optional[Bool] = None,
    shadow_enabled: Optional[Bool] = None,
) -> _StyleGuard[origin_of(self)]
```

Scope style changes to a `with` block, restoring the previous style on exit.

Each keyword applied does what the style call named after it does:
`fill=` what `fill(...)` does, `fill_enabled=` what `fill_enabled(...)`
does, and a keyword for one detail of a part, such as `shadow_blur=`,
what that keyword of the part's call does, `shadow(blur=...)`. The rest
of the style is kept. `fill=` takes a colour, a role, a `Gradient`, a
`Pattern`, an `Image`, or a `Shader`, as `fill(...)` does. With no keywords it only scopes: for helpers that
set style before rendering, where without it a callee's
`disable_stroke()` silently applies to whatever the caller renders
next.

```mojo
with canvas.style(fill=Color.RED, stroke_enabled=False):
    canvas.circle(position, 10)
```

```mojo
def style(mut self, style: Style) -> _StyleGuard[origin_of(self)]
```

Apply the parts `style` sets for a `with` block, then restore the whole style as it was.

Each part does what the style call named after it does, and a part
`style` leaves unset keeps its current value. Applied as soon as this is called, like
`transform(m)`, so outside a `with` it holds for the rest of the
frame.

```mojo
with canvas.style(self.label_style):
    canvas.text("Score", (0, canvas.top() - 20))
```

### `to_screen`

```mojo
def to_screen(self, local: Point) -> Point
```

A point in the current transform's frame, in screen space: through the transform, then the camera (none inside `overlay`). Where something drawn at `local` lands on screen.

For its position in world space, ask the camera:
`canvas.camera.to_world(canvas.to_screen(local))`.

### `clip`

```mojo
def clip[S: Region](
    mut self,
    shape: S,
    *,
    invert: Bool = False,
) -> _ClipGuard[origin_of(self)]
```

Render only inside `shape` for a `with` block, or, with `invert`, only outside it. `shape` is any `Region`: a `Rectangle`, `Circle`, `Triangle`, `Sector`, `Polygon`, or `Shape`, rounded by its own `corner_radius`; a polygon's inside is by the nonzero rule, and a path's by its `fill_rule`.

```mojo
with canvas.clip(Rectangle((0, 0), 200, 120)):
    canvas.image(self.photo, (0, 0))
```

`shape` is placed by the transform and camera current here, and
stays there for the block: a `transform` or `overlay` inside it moves
what is rendered, not the clip. A clip inside another keeps only what
both keep. Every render call is clipped, its shadow and `background()`
included; the letterbox is not. The clip's edge is the edge
`canvas.draw(shape)` would have.

Closes on exit, including on an early return or a raise. It works
only as a `with` block: a bare `canvas.clip(shape)` doesn't compile.

### `view`

```mojo
def view(self) -> Rectangle
```

The part of world space the canvas shows through its camera, as a rectangle: centred on the camera's position, the screen's size divided by the zoom, and turned with the camera. Test what to draw against it to skip what is off screen.

It answers in world space whatever transform is current. Inside
`overlay`, which suspends the camera, it is the screen, `bounds()`.

```mojo
# In `update`:
for tree in self.trees:
    if canvas.view().intersects(tree.bounds()):
        canvas.draw(tree)
```

### `to_local`

```mojo
def to_local(self, screen: Point) -> Point
```

A screen-space point (`app.input.mouse_position`, say) in the current transform's frame: back through the camera (none inside `overlay`), then the transform. So `canvas.to_local(app.input.mouse_position)` picks in the frame a shape is drawn in, with or without a camera.

A transform that can't be undone, such as `canvas.scale(0)`, squashes
every local point onto a line or a point, so no local point answers
for `screen`: the result is then `Point(nan, nan)`, which no shape
contains.

### `parallax`

```mojo
def parallax(mut self, factor: Number) -> _ParallaxGuard[origin_of(self)]
```

Draw a `with` block as a layer `factor` times as far as the camera moves: a factor of 0 stays put, as a sky does, 0.5 moves half as far, as distant hills do, 1 is the camera itself, and more than 1 moves further, as a foreground does. The camera's position and shake are scaled by `factor`, its zoom is raised to the power `factor`, and its rotation is kept.

Restores the camera on exit, including on an early return or a raise,
so a change to `canvas.camera` inside the block doesn't last. It
works only as a `with` block: a bare `canvas.parallax(0.5)` doesn't
compile. A negative factor stops the program.

```mojo
# In `update`:
with canvas.parallax(0):
    canvas.image(self.sky, (0, 0), canvas.width(), canvas.height())
with canvas.parallax(0.5):
    canvas.image(self.hills, (0, -100))
canvas.image(self.level, (0, 0))  # the world, through the camera
with canvas.parallax(1.5):
    canvas.image(self.leaves, (0, -200))
```

### `overlay`

```mojo
def overlay(mut self) -> _OverlayGuard[origin_of(self)]
```

Suspend the camera and any active transform for a `with` block, so what's rendered inside lands in screen space regardless of where the camera looks: for a HUD or other UI that must stay put.

Pops back to whatever camera and transform were active on exit,
including on an early return or a raise. It works only as a `with`
block: a bare `canvas.overlay()` doesn't compile.

### `fill`

```mojo
def fill(mut self, color: Color)
```

Paint the inside of shapes with `color`, switching the fill on. It replaces any gradient, pattern, or shader. The fill is *off* by default, so shapes have none until a `fill` call or `enable_fill()` switches it on.

Holds until changed or until the frame ends. Called in `__init__`,
it holds in every frame: each frame starts from the style `__init__`
left, so what `update` sets never leaks into the next one.

```mojo
def fill(mut self, role: ColorRole)
```

Paint the inside of shapes in the colour scheme's colour for `role`, such as `ColorRole.PRIMARY`, switching the fill on, as `fill(color)` does. The colour follows the canvas's scheme, `color_scheme()`: a later `set_color_scheme` changes it for what is drawn after it, not for what was drawn before.

```mojo
def fill(mut self, gradient: Gradient)
```

Paint the inside of shapes with `gradient`, switching the fill on. It spans each shape's own bounding box, so it moves and turns with the shape; see `Gradient`. Only fills take one: strokes, text, and shadows keep their colours.

Holds until another `fill` replaces it or the frame ends. The fill
colour is kept meanwhile, so `fill(color)` alone brings a solid back.

```mojo
def fill[S: Shader](mut self, shader: S)
```

Paint the inside of shapes with `shader`, a program's own per-pixel effect, switching the fill on. Each pixel of a shape takes the colour `shader.color` gives it; see `Shader` and `Pixel`.

A fill's `Pixel` has its `position` in the coordinates the shape
was drawn in, so the shader moves and turns with the shape, and its
`local` across the shape's own bounding box, as a `Gradient` spans
it. A fill has no source: `pixel.color` and `pixel.sample` are
`Color.TRANSPARENT`. Tint and opacity multiply the colours it gives.
Only fills take one: strokes, text, and shadows keep their colours.

The shader is copied, so changing it afterwards changes nothing
already set: build a new one with new settings and call `fill`
again. Holds until another `fill` replaces it or the frame ends.

```mojo
# In `update`:
canvas.fill(Ripple(Float32(app.time.elapsed), (0, 0)))
canvas.circle((0, 0), 120)
```

```mojo
def fill(mut self, pattern: Pattern)
```

Paint the inside of shapes with `pattern`, its image repeated from the origin, switching the fill on. The tiles follow the transform, and two shapes side by side line up; see `Pattern`. Only fills take one: strokes, text, and shadows keep their colours.

Holds until another `fill` replaces it or the frame ends. The fill
colour is kept meanwhile, so `fill(color)` alone brings a solid back.

```mojo
def fill(mut self, image: Image)
```

Paint the inside of shapes with `image`, switching the fill on: a photo in a circle. The image covers each shape's bounding box, the box a `Gradient` spans: scaled to reach both of its edges, keeping its proportions, centred, and cropped where it overhangs. It moves and turns with the shape. To repeat an image instead, fill with a `Pattern`.

It is tinted and faded by the style's `tint` and `opacity`, and holds
as `fill(pattern)` does. An image with no pixels fills nothing.

### `stroke`

```mojo
def stroke(mut self, color: Color, thickness: OptionalNumber = None)
```

Stroke shapes with `color`, switching the stroke on. A `thickness` left unset keeps the current one. The stroke is *on* by default, in the colour scheme's `ColorRole.ON_SURFACE`, 1 unit thick, so a shape drawn without `disable_stroke()` has one.

Thickness is in world units, scaled by autoscale like every other
coordinate. A thickness of 0 or less draws no stroke. A positive
thickness rounds to whole pixels once scaled, with a minimum of one.

```mojo
def stroke(mut self, role: ColorRole, thickness: OptionalNumber = None)
```

Stroke shapes in the colour scheme's colour for `role`, such as `ColorRole.OUTLINE`, switching the stroke on, as `stroke(color)` does. The colour follows the canvas's scheme, as `fill(role)`'s does.

```mojo
def stroke(mut self, *, thickness: Number)
```

Stroke shapes `thickness` world units thick, switching the stroke on and keeping its colour. A thickness of 0 or less draws no stroke.

### `enable_fill`

```mojo
def enable_fill(mut self)
```

Switch the fill back on, with the colour, gradient, pattern, or shader it had: the colour scheme's `ColorRole.PRIMARY` if none was set. `fill(...)` switches it on too.

### `disable_fill`

```mojo
def disable_fill(mut self)
```

Switch the fill off, so shapes are drawn without one. Its colour and any gradient, pattern, or shader are kept, so `enable_fill()` brings the same fill back.

### `fill_enabled`

```mojo
def fill_enabled(mut self, enabled: Bool)
```

Switch the fill on or off as `enabled` says, for a condition such as `canvas.fill_enabled(selected)`. For a fixed choice, `enable_fill()` and `disable_fill()` read better.

### `enable_stroke`

```mojo
def enable_stroke(mut self)
```

Switch the stroke back on, with the colour and thickness it had. `stroke(...)` switches it on too.

### `disable_stroke`

```mojo
def disable_stroke(mut self)
```

Switch the stroke off, so shapes are drawn without an outline. Its colour and thickness are kept, so `enable_stroke()` brings the same stroke back.

### `stroke_enabled`

```mojo
def stroke_enabled(mut self, enabled: Bool)
```

Switch the stroke on or off as `enabled` says, for a condition. For a fixed choice, `enable_stroke()` and `disable_stroke()` read better.

### `stroke_alignment`

```mojo
def stroke_alignment(mut self, alignment: StrokeAlign)
```

Place the stroke of every region inside its edge (`StrokeAlign.INSIDE`, the default), centred on it (`CENTER`) or around it (`OUTSIDE`). The fill meets the stroke's inner edge. Lines and curves have no inside and are always stroked centred, so it changes nothing there. Doesn't switch the stroke on.

### `stroke_cap`

```mojo
def stroke_cap(mut self, cap: StrokeCap)
```

Finish the open ends of lines and curves with `cap`: `StrokeCap.FLAT` (the default) flush with the end point, `ROUND` a half disc, `SQUARE` pushed out by half the thickness. A region's stroke and a closed curve have no ends, so it changes nothing there unless the stroke is dashed, when it finishes every dash. Doesn't switch the stroke on.

### `stroke_join`

```mojo
def stroke_join(mut self, join: StrokeJoin)
```

Turn every corner a stroke makes with `join`: `StrokeJoin.MITER` (the default) in a point, bevelled once its point would reach more than twice the thickness past it (sharper than about 29°), `ROUND` with an arc, `BEVEL` with a straight cut. A region's stroke sits inside its edge by default, so its convex corners stay sharp there; see `StrokeJoin`. Doesn't switch the stroke on.

### `stroke_dash`

```mojo
def stroke_dash(mut self, dash: StrokeDash)
```

Break every stroke into dashes: `StrokeDash.DASHED` or `DOTTED`, scaled to the stroke's thickness, or exact lengths in world units such as `StrokeDash(12, 6)`. `StrokeDash.SOLID` (the default) draws it unbroken again. Each dash's ends take `stroke_cap`, a region's too; see `StrokeDash` for where a pattern starts. Doesn't switch the stroke on.

### `corner_radius`

```mojo
def corner_radius(mut self, radius: Number)
```

Round the shapes built from numbers by `rectangle`, `triangle`, `polygon`, and `sector`, in world units, unless a call names its own `corner_radius`. A shape value carries its own radius, so `draw(shape)` and `clip(shape)` ignore this one: what is drawn from a shape is what its `contains` tests. Clamped per shape as the shape describes.

### `clear`

```mojo
def clear(mut self)
```

Discard everything drawn so far, back to how the canvas started.

An offscreen canvas is transparent again. The frame canvas starts
the frame over: opened with the clear to the colour scheme's
background while the autoclear is on, or from the last frame's pixels while it is off.
Style, transform, camera, and settings are untouched (this undoes
drawing, not state), and inside a `clip` block the clip still
applies to what is drawn next. To paint over what is there instead,
use `background()`.

### `background`

```mojo
def background(mut self, color: Color)
```

Paint the whole framebuffer: the usual first call in `update`.

A translucent colour blends instead of clearing, which is how motion
trails are rendered: `canvas.background(Color(0x11, 0x11, 0x11, 24))`
fades the previous frame a little further each time. Trails need
`canvas.disable_autoclear()` called in `__init__`, or the frame's own clear wipes
what they were fading.

An opaque colour replaces the autoclear rather than
stacking on it, so opening `update` with this costs one clear, not two.

```mojo
def background(mut self, role: ColorRole)
```

Paint the whole framebuffer in the colour scheme's colour for `role`, as `background(color)` paints it in a colour: `canvas.background(ColorRole.SURFACE_CONTAINER)`.

The frame already opens cleared to the scheme's background, so
`ColorRole.BACKGROUND` is needed only to paint over what was drawn,
such as after the autoclear was switched off.

```mojo
def background(mut self, gradient: Gradient)
```

Paint the whole framebuffer with `gradient`: a sky, a vignette.

It spans the screen, `left()` to `right()` and `bottom()` to
`top()`, whatever the camera is doing; under `EXTEND` that is the
whole window. Where `FIT` leaves letterbox bars, the bars are painted
over it as usual.

Like a colour, it replaces the autoclear if every stop
is opaque, and blends over what is there otherwise.

```mojo
def background(mut self, pattern: Pattern)
```

Paint the whole framebuffer with `pattern`: a tiled floor, a starry sky.

Its tiles start at the screen's centre and ignore the camera, as
`background(gradient)` does; to scroll a pattern with the world,
fill a rectangle with it instead. It blends over what is there,
including the autoclear, even where the image is opaque.

```mojo
def background(mut self, image: Image)
```

Paint the whole framebuffer with `image`, covering the screen, `left()` to `right()` and `bottom()` to `top()`, as `fill(image)` covers a shape: its proportions kept, centred, and cropped where it overhangs. It ignores the camera, and blends over what is there as `background(pattern)` does. An image with no pixels paints nothing.

```mojo
def background[S: Shader](mut self, shader: S)
```

Paint the whole framebuffer with `shader`: a backdrop worked out pixel by pixel, such as a field of noise.

Its `Pixel`'s `position` is in the canvas's coordinates without the
camera, and its `local` spans the screen, `left()` to `right()` and
`bottom()` to `top()`, as a gradient background does. It has no
source, so `pixel.color` and `pixel.sample` are `Color.TRANSPARENT`.
It blends over what is there, since its colours are known only once
it is drawn, so it never replaces the autoclear.

### `filter`

```mojo
def filter[S: Shader](mut self, shader: S)
```

Shade everything drawn on this canvas so far with `shader`: each pixel is replaced by the colour `shader.color` gives it. A CRT's scan lines, a ripple, a glow, or a palette over the whole frame.

The `Pixel`'s source is the canvas as it was drawn just before this
call, so `pixel.color` is the pixel being replaced and
`pixel.sample` reads around it, from what was drawn, not from what
the filter has already shaded. Its `position` is in the canvas's
coordinates without the camera, and its `local` spans the screen,
`left()` to `right()` and `bottom()` to `top()`. Inside a
`canvas.clip`, only the pixels the clip keeps are replaced.

What is drawn after the call lands on top, unfiltered, and a second
filter shades what the first left. Each filter copies the whole frame
before shading it, so it costs more than a shader fill over the whole
canvas. It runs on the graphics card or the CPU as a fill does, as
`app.window.shader_backend()` says.

```mojo
# In `update`, after drawing the scene:
var mouse = Point32(app.input.mouse_position)
canvas.filter(Ripple(Float32(app.time.elapsed), mouse))
```

### `save_image`

```mojo
def save_image(
    mut self,
    path: Optional[String] = None,
    *,
    pixel_scale: OptionalNumber = None,
    transparent: Bool = False,
) raises
```

Save this frame as a PNG at the design size, times `pixel_scale`, which is 1 unless given.

Window-independent by construction: the size of the file is the space
the program renders in, never the size of the window, and the letterbox
bars are absent because they belong to a window this image is not of.
The same call under either backend produces the same image: the
capture is rasterised on the CPU from the recorded commands, so the
GPU path needs no readback. That is what makes this the export to use
for artwork, posters, and golden-image tests; use `save_screenshot` for
what the user actually saw.

`transparent` drops the frame's `background`, leaving alpha 0 wherever
nothing was rendered. `pixel_scale` multiplies the output resolution.
A scale that is not more than 0 stops the program.
`pixel_scale=2.0` gives a 2x export of the identical layout.

The file is written when this is called, and holds what the frame
has drawn so far, as `color_at` and `snapshot` read it: a shape drawn
after the call is not in it. So save at the end of `update` for the
whole frame, or earlier to leave out what is drawn after, such as a
HUD. With the autoclear off, it starts from the last frame's pixels,
as the frame did: those are the window's, sampled to the image's
size, so that part depends on the window and the backend. Every call writes a file, so one frame can be
saved several times, at different sizes or to different paths.

An offscreen canvas writes what it has drawn so far too. Its
pixels are already rasterised, so it writes them as they are, at its
own `pixel_scale()`, unless given another `pixel_scale`, which
resamples them, and `transparent` keeps
their alpha rather than dropping a `background` it has painted.

The save happens whole or not at all, as `Image.save`'s does, so a
crash or a full disk during it leaves an older file as it was. Any
missing folders in the path are created. A failure to write, such as
a full disk, raises here, so a `try` around the call can report it
and carry on.

Given a path, the file is saved there, replacing one already there.
With no path, it is saved as `image-0001.png`, `image-0002.png`, and
so on, numbered on from the highest already in the folder, so it
never replaces an earlier one. To number a path of your own, or to
know the name the file gets, pass `numbered_path("poster.png")`. A
path that doesn't end in `.png`, in any case, stops the program.

A relative `path` is resolved against the directory of the calling
source file, not the working directory, as `Image.load`'s is.

```mojo
def save_image(
    mut self,
    region: Rectangle,
    path: Optional[String] = None,
    *,
    pixel_scale: OptionalNumber = None,
    transparent: Bool = False,
) raises
```

Save what this frame has drawn inside `region` as a PNG of `region.width * pixel_scale` by `region.height * pixel_scale` pixels.

Everything the whole-frame `save_image` says applies, with the
region in place of the screen. `region` is in screen space, as
`snapshot`'s is, so it is always upright. A turned region, a scale
that is not more than 0, or a size that rounds to fewer than one
pixel on either side stops the program. Outside the screen the file
is transparent, or black unless `transparent` is set.

```mojo
# In `update`, once the frame is drawn: the top-left quarter.
var quarter = Rectangle(
    (canvas.left(), canvas.top()),
    canvas.width() / 2,
    canvas.height() / 2,
    anchor=Anchor.TOP_LEFT,
)
canvas.save_image(quarter, "quarter.png")
```

### `save_svg`

```mojo
def save_svg(
    mut self,
    path: Optional[String] = None,
    *,
    transparent: Bool = False,
) raises
```

Save this frame as an SVG at the design size.

An SVG describes the shapes rather than their pixels, so it stays
sharp at any size, and a drawing program such as Inkscape or
Illustrator can edit it. Use it for print, for a logo, or to carry on
drawing by hand, and `save_image` for pixels.

**The file looks like the frame.** Shapes and curves are written as
shapes and curves, with their gradients, patterns, strokes, dashes,
outer shadows, transforms, and clips. Text is written as its letters' outlines, so it
looks the same where the font isn't installed, but can't be edited as
text. An image keeps its own pixels. An SVG can't hold everything
Create draws, so the rest is embedded as an image, at two pixels to
the unit, in its place among the shapes. `canvas.filter`, `BlendMode.ADD`,
and `BlendMode.SUBTRACT` change what is already drawn in ways an SVG
can't, so everything drawn up to there becomes one image.

Like `save_image`, it saves the space the program draws in, whatever
the window's size, without the letterbox bars, and it writes the file
when it is called, holding what the frame has drawn so far. Only this
frame's shapes are in it: with the autoclear off, what earlier frames
left on the screen is embedded as an image underneath.

`transparent` leaves out the frame's `background`, and what earlier
frames left.

Given a path, the file is saved there, replacing one already there.
With no path, it is saved as `image-0001.svg`, `image-0002.svg`, and
so on, numbered as `save_image`'s files are. A path that doesn't end
in `.svg`, in any case, stops the program. A relative `path` is
resolved against the directory of the calling source file.

Any missing folders in the path are created, and the file is written
whole or not at all, as `save_image`'s is. A failure to write, such
as a full disk, raises. An offscreen canvas has already turned its shapes into pixels, so calling
this on one stops the program.

```mojo
# In `update`, once the frame is drawn:
if app.input.just_pressed(Key.S):
    canvas.save_svg("poster.svg")
```

```mojo
def save_svg(
    mut self,
    region: Rectangle,
    path: Optional[String] = None,
    *,
    transparent: Bool = False,
) raises
```

Save what this frame has drawn inside `region` as an SVG of its size.

Everything the whole-frame `save_svg` says applies, with the region in
place of the screen. `region` is in screen space, as `save_image`'s
is, so it is always upright: a turned region, or one whose width or
height isn't more than 0, stops the program. Outside the screen the
file is transparent.

```mojo
# In `update`, once the frame is drawn:
canvas.save_svg(Rectangle((0, 0), 300, 200), "logo.svg")
```

### `color_at`

```mojo
def color_at(mut self, position: Point) raises -> Color
```

The colour at `position` in what this frame has drawn so far.

`position` is in screen space, whatever the camera or transform
(a read is of the screen, not the scene), so
`canvas.color_at(app.input.mouse_position)` picks under the mouse as it is.
Outside the screen it is `Color.TRANSPARENT`.

Reads what is drawn *so far*: a render call after this one does not
change what it returned. The pixels are those `save_image` would
write at scale 1, on either backend, without the letterbox. Reading
replays the frame on the CPU once, and again only after something
more is drawn, so many reads in a row cost one replay.

With `canvas.disable_autoclear()`, a read starts from the last frame's
pixels, as the frame did. On the GPU backend the first such read in a
frame waits for the graphics card to hand them over.

On an offscreen canvas a read replays what was drawn since the last
one onto the canvas's own pixels, at its own `pixel_scale()`.

### `snapshot`

```mojo
def snapshot(mut self, *, pixel_scale: OptionalNumber = None) raises -> Image
```

What this frame has drawn so far, as an `Image` of the whole screen: `width * pixel_scale` by `height * pixel_scale` pixels, at a `pixel_scale` of 1 unless given.

Drawn back with `canvas.image(shot, (0, 0), canvas.width(),
canvas.height())` it lines up with the frame exactly: a feedback
effect is a snapshot kept as a field and drawn under the next frame.
`pixel_scale=canvas.pixel_scale()` gives the window's own resolution instead.
A scale that is not more than 0 or a size that rounds to zero pixels
on either side stops the program. Everything `color_at` says about what
is read applies.

On an offscreen canvas `pixel_scale` is the canvas's own unless
given, which reads its pixels as they are; any other value resamples
them, nearest pixel. An image is drawn a unit to each of its pixels,
so draw a snapshot of a canvas with a `pixel_scale` of 2 at the
canvas's size to have it as it was drawn:
`canvas.image(shot, (0, 0), layer.width(), layer.height())`.

```mojo
def snapshot(
    mut self,
    region: Rectangle,
    *,
    pixel_scale: OptionalNumber = None,
) raises -> Image
```

What this frame has drawn so far inside `region`, as an `Image` of `region.width * pixel_scale` by `region.height * pixel_scale` pixels.

`region` is in screen space, like `color_at`'s position, so it is always
upright. A turned region, a scale that is not more than 0, or a size
that rounds to fewer than one pixel on either side stops the program. Outside
the screen the image is transparent.

`pixel_scale` is 1 unless given, or on an offscreen canvas the
canvas's own, which reads its pixels as they are; any other value
resamples them, nearest pixel.

### `save_screenshot`

```mojo
def save_screenshot(mut self, path: Optional[String] = None) raises
```

Save this frame as a PNG at the framebuffer's own resolution.

The complement of `save_image`: this answers what the user *sees*, so
it is the size of the frame's pixels, letterbox bars included, in
the window's letterbox colour as the frame began. That makes it
deliberately machine-dependent: the window's size and pixel density
are in it, and two machines will not produce the same file. Right for
a bug report or for sharing a running sketch; use `save_image` for
anything that has to be reproducible.

It is rendered on the CPU from what has been recorded, under either
backend, so a GPU frame differs from it only along antialiased
edges.

As `save_image` does, it writes when it is called, holding what the
frame has drawn so far, and starting from the last frame's pixels
with the autoclear off. It creates any missing folders in the path
and writes the file whole or not at all, as `save_image` does, and a
failure to write raises here.

An offscreen canvas writes at once: its own pixels, at its own
density, alpha kept: it has no window to have been seen in.

With no path, it is saved as `screenshot-0001.png`,
`screenshot-0002.png`, and so on, numbered as `save_image`'s files
are. A path that doesn't end in `.png`, in any case, stops the
program.

A relative `path` is resolved against the directory of the calling
source file, as `save_image`'s is.

### `start_recording`

```mojo
def start_recording(
    mut self,
    path: Optional[String] = None,
    *,
    seconds: OptionalNumber = None,
    frames: Optional[Int] = None,
    fps: Number = 30,
    pixel_scale: Number = 1,
    dither: Bool = False,
    transparent: Bool = False,
) raises
```

Record the frames from this one on as an animated GIF at `path`.

Each frame is what `save_image` would save: the design size times
`pixel_scale`, no letterbox, replayed on the CPU, so either backend and
every machine records the same pixels, and a headless run records
deterministically. Recording starts with the frame this is called
in, captured whole however early in `update` it was called, and runs
until `seconds` of the run's time or `frames` frames, until
`stop_recording`, or until the run ends, which finishes the file;
`cancel_recording` ends it without one. A new `start_recording`
finishes the recording in progress first.

Until it finishes, the frames stream to a temporary file of its own
beside it, ending in `.partial`, which then replaces the file in one
step: a file already there is untouched until then, and stays if the
recording is cancelled. Any missing folders in the path are created.

The run's clock is sampled `fps` times a second, so the GIF plays at
the program's own speed whatever the display's rate: a window faster
than `fps` skips frames, and a slow frame stays on screen longer. A
GIF times frames in hundredths of a second, and many players slow
anything faster than 50 fps, so `fps` is at most 50.

Each frame gets a palette of its own: exact if it has 256 colours or
fewer, the nearest 256 otherwise. `dither` mixes neighbouring pixels
so smooth gradients don't band, at the cost of a grainier file. Only
what changed is stored: a frame after the first holds the rectangle
that changed, and an unchanged frame lengthens the one before.

`transparent` leaves the background out, as `save_image`'s does:
the frame's clears and `background` calls are dropped, and a pixel
under half alpha is transparent. A GIF pixel is either transparent
or opaque, so an antialiased edge comes out hard, though in its own
colour, with no fringe. Each frame replaces the last rather than
drawing over it, so nothing earlier shows through its holes. With
the autoclear off, it starts from nothing rather than the picture on
screen, which has the background in it.

Each recorded frame is drawn again as it is presented, so recording
a heavy scene slows it down. The frames are encoded and written on a
thread of their own. The program waits for it when frames come
faster than it can encode them, and when the recording finishes,
while it writes the last few.

So a failure to write while recording, such as a full disk or a
folder deleted while it runs, can't raise here. It
ends the recording and removes its `.partial` file instead, and
`is_recording` reads false. The next `start_recording`,
`stop_recording`, or `cancel_recording` raises it rather than doing
its own work, so a `try` around that call reports it. A failure no
call has reported by the time the run ends is raised as it ends.

With the autoclear off, the recording keeps what earlier frames
left, as the screen does: every frame is replayed into it, captured
or not, so ink drawn between two captured frames is kept, at the
cost of a CPU replay of every frame while it records. It starts from
the picture already on screen: its first frame is the window's own,
sampled to the recording's size, so that one frame, unlike the rest,
depends on the window and the backend. Whatever
starts the screen's picture over starts the recording's over too:
resizing the window, and on the GPU changing the antialiasing.

Recording on an offscreen canvas, a path without the `.gif` ending,
or giving both `seconds` and `frames` stops the program. Each of
`seconds`, `frames`, `fps`, and `pixel_scale` must be more than 0,
and `fps` must be at most 50. A failure to open the file raises.

With no path, it is saved as `recording-0001.gif`,
`recording-0002.gif`, and so on, numbered as `save_image`'s files
are.

A relative `path` is resolved against the directory of the calling
source file, as `save_image`'s is.

```mojo
def start_recording(
    mut self,
    region: Rectangle,
    path: Optional[String] = None,
    *,
    seconds: OptionalNumber = None,
    frames: Optional[Int] = None,
    fps: Number = 30,
    pixel_scale: Number = 1,
    dither: Bool = False,
    transparent: Bool = False,
) raises
```

Record what the frames from this one on draw inside `region` as an animated GIF at `path`, `region.width * pixel_scale` by `region.height * pixel_scale` pixels.

Everything the whole-screen `start_recording` says applies, with
the region in place of the screen. Each frame is what
`save_image(region)` would save. The region is the one given here
for the whole recording: it doesn't follow anything that moves.
Fewer pixels make a recording cheaper, so a small region slows a
heavy scene down less than the whole screen does.

`region` is in screen space, as `snapshot`'s is, so it is always
upright. A turned region, or a size that rounds to fewer than one
pixel on either side, stops the program. Outside the screen the
recording is transparent, or black unless `transparent` is set.

### `stop_recording`

```mojo
def stop_recording(mut self) raises
```

Finish the recording in progress now and save it: the file is complete when this returns, and the frame it is called in is not in it. `cancel_recording` ends one without saving. Nothing happens when nothing is being recorded.

A failure to finish the file raises here and removes it. So does a
failure that ended the last recording while it ran (see
`start_recording`), which is raised instead of stopping anything.
So calling this once `is_recording` turns false by itself, at the
recording's limit, tells whether the file was saved.

### `cancel_recording`

```mojo
def cancel_recording(mut self) raises
```

End the recording in progress without saving it: no file appears at its path, and a file already there is left as it was. Nothing happens when nothing is being recorded.

A failure to write the recording while it ran (see
`start_recording`) is raised here instead. Its unfinished file is
removed all the same.

### `is_recording`

```mojo
def is_recording(self) -> Bool
```

Whether a recording started by `start_recording` is in progress: false once it has finished, been cancelled, or failed to write.

### `rectangle`

```mojo
def rectangle(
    mut self,
    position: Point,
    width: Number,
    height: Number,
    *,
    anchor: Anchor = Anchor.CENTER,
    corner_radius: OptionalNumber = None,
    rotation: OptionalNumber = 0,
)
```

Draw the `width` by `height` rectangle with its `anchor` point, its centre by default, at `position`, its corners rounded by `corner_radius`, or by the style's when not given (clamped to half the shorter side), and turned about `position` by `rotation` radians counter-clockwise, as `Rectangle` describes it. A width, height, or corner radius below 0 draws as 0.

### `circle`

```mojo
def circle(mut self, position: Point, radius: Number)
```

Draw the circle centred on `position` with radius `radius`: a `Circle`. Its stroke is inset, inside the radius, unless the style's `stroke_alignment` says otherwise. A radius below 0 draws as 0.

### `ellipse`

```mojo
def ellipse(
    mut self,
    position: Point,
    width: Number,
    height: Number,
    *,
    rotation: OptionalNumber = 0,
)
```

Draw the ellipse centred on `position`, `width` wide and `height` high: an `Ellipse`, filling the rectangle `rectangle(position, width, height)` would draw, and turned with it about its centre by `rotation` radians counter-clockwise. A width or height below 0 draws as 0.

The stroke is inset, as a circle's is, and as thick all round: the
fill stops where it starts, and a translucent ellipse composites
once. It is drawn as a polygon, flattened as finely as a circle of
its larger radius, so filled it costs what a circle does and
stroked what a stroked `polygon` of its outline does, about three
times a circle's. A blurred drop shadow or an inset one costs what a
`bezier`'s blurred shadow does. With `width == height` it covers what
`circle(position, width / 2)` does, to within its flattening.

### `capsule`

```mojo
def capsule(mut self, start: Point, end: Point, radius: Number)
```

Draw the capsule round the segment from `start` to `end`: every point within `radius` of it, a `Capsule`, its ends half discs.

The stroke is inset, as a circle's is: the fill stops where it
starts, and a translucent capsule composites once. Unlike a
round-capped `line`, it has a fill and a stroke of its own. It is
drawn as a polygon, each end flattened as finely as a circle of
`radius`, so filled it costs what a circle does and stroked what a
stroked `polygon` of its outline does. A blurred drop shadow or an
inset one costs what a `bezier`'s blurred shadow does. A radius
of 0 or less draws nothing.

### `sector`

```mojo
def sector(
    mut self,
    position: Point,
    radius: Number,
    start_angle: Number,
    sweep_angle: Number,
    *,
    corner_radius: OptionalNumber = None,
)
```

Draw the pie slice of the circle around `position` with `radius`, from `start_angle` round by `sweep_angle`: a `Sector`, its tip at `position`.

Angles are radians, counter-clockwise from the +x axis (y is up); a
negative sweep runs clockwise, and a full turn or more is the whole
disc. The stroke is inset, as a circle's is: the fill stops where it
starts, and a translucent sector composites once. A blurred drop
shadow or an inset one costs what a `bezier`'s blurred shadow does.
A radius or corner radius below 0 draws as 0. A zero radius or
sweep draws nothing.

`corner_radius`, or the style's when not given, rounds the tip and
both ends of the arc, as `Sector` describes. A rounded sector is
drawn as a polygon, so it costs what a stroked `polygon` of its
flattened outline does.

### `polygon`

```mojo
def polygon(mut self, *vertices: Point, *, corner_radius: OptionalNumber = None)
```

Draw the polygon through `vertices`, closed back to the first.

Filled by the nonzero rule, so a self-crossing polygon fills every
area its edges wind round, whichever way they run. The stroke is
inset along the outside, as a sector's is, and centred on an edge
running through the inside (a pentagram's inner pentagon), so every
edge is stroked as thick; a translucent polygon composites once. A
blurred drop shadow or an inset one costs what a `bezier`'s blurred
shadow does. Fewer than three vertices draw nothing.

`corner_radius`, or the style's when not given, rounds every corner,
as `Polygon` describes. A radius below 0 leaves the corners sharp.
Each rounded corner adds vertices, and so cost. A `Polygon` value is drawn
with `draw`.

```mojo
def polygon(
    mut self,
    var vertices: List[Point],
    *,
    corner_radius: OptionalNumber = None,
)
```

Draw the polygon through `vertices`, a list built at run time: otherwise as the variadic `polygon`, and like `spline`'s `points`.

### `line`

```mojo
def line(mut self, start: Point, end: Point)
```

Stroke the line from `start` to `end` in the stroke colour and thickness, its ends finished as `stroke_cap` says. A line has no interior, so `fill` never applies; a line of no length is a dot under `StrokeCap.ROUND` or `SQUARE` and nothing under `FLAT`.

### `point`

```mojo
def point(mut self, position: Point)
```

Draw a dot at `position` in the stroke colour, as wide as the stroke is thick: round, or square under `StrokeCap.SQUARE`. A point is never dashed, and draws nothing while the stroke is off.

### `bezier`

```mojo
def bezier(mut self, start: Point, control1: Point, control2: Point, end: Point)
```

Stroke the cubic Bézier from `start` to `end`, shaped by the two controls, in the stroke colour and thickness.

A curve, like a line, has no interior: `fill` never applies, and with
the stroke off nothing is drawn. The curve is flattened at replay,
in device pixels, so it stays smooth under any camera zoom; its ends
are finished as `stroke_cap` says, like a line's, unless `end` is
`start`: then the curve closes on a mitred joint and has none. Joints
are mitred and caps share the end's edge, so a translucent stroke
composites once, except at a sharp cusp, where it may overlap slightly.

A blurred shadow is blurred afresh every frame (it cannot be cached
like an image's), and on the GPU uploaded as a texture each frame.

### `spline`

```mojo
def spline(
    mut self,
    var points: List[Point],
    *,
    alpha: Number = 0.5,
    closed: Bool = False,
)
```

Stroke a smooth curve through every one of `points`, in order, in the stroke colour and thickness: a `Spline`, which is Catmull-Rom.

`alpha` sets how the spacing of the points shapes the curve: 0 can
loop or cusp where points bunch up, 0.5 (centripetal) never does,
1 hugs the points more loosely still. With `closed`, the curve runs
on from the last point back to the first, and that joint is mitred
like the rest.

Drawn as one stroke, like `bezier`: no fill, nothing with the stroke
off, ends as `stroke_cap` says when open, and a translucent stroke
composites once. A blurred shadow costs what a `bezier`'s does. Fewer
than two distinct
points draw nothing.

### `arc`

```mojo
def arc(
    mut self,
    position: Point,
    radius: Number,
    start_angle: Number,
    sweep_angle: Number,
)
```

Stroke the arc of the circle around `position` with radius `radius`, from `start_angle` round by `sweep_angle`, in the stroke colour and thickness: an `Arc`.

Angles are radians, counter-clockwise from the +x axis (y is up); a
negative sweep runs clockwise, and a full turn or more is the whole
circle, closed on a mitred joint.

Drawn as one stroke, like `bezier`: no fill, nothing with the stroke
off, ends as `stroke_cap` says short of a whole turn, and a translucent
stroke composites once. A blurred shadow costs what a `bezier`'s does.
A radius of 0 or less, or a zero sweep, draws nothing.

### `triangle`

```mojo
def triangle(
    mut self,
    a: Point,
    b: Point,
    c: Point,
    *,
    corner_radius: OptionalNumber = None,
)
```

Draw the triangle through `a`, `b`, and `c`, its corners rounded by `corner_radius`, or by the style's when not given, as `Triangle` describes it. A radius below 0 leaves the corners sharp.

### `draw`

```mojo
def draw[G: Geometry](mut self, shape: G)
```

Draw `shape`, any shape or curve, in the current style and transform: `canvas.draw(Circle((0, 0), 20))` is `canvas.circle((0, 0), 20)`. A shape value carries its own `corner_radius`, so the style's doesn't round it.

```mojo
def draw[D: Drawable](mut self, drawable: D)
```

Draw a `Drawable` of the program's own: its `draw` method draws its parts, each in the current style and transform. `canvas.draw(player)` is `player.draw(canvas)`.

```mojo
def draw[G: Geometry](mut self, shape: G, *, style: Style)
```

Draw `shape` in `style`, applied over the current style for this call alone: the parts `style` sets are used, and the rest keep their current values. The style is as it was afterwards.

```mojo
# In `update`, with a `highlight: Style` field:
canvas.draw(Circle((0, 0), 20), style=self.highlight)
```

It reads best with a style you have named. A style written out in
the call reads better as a `with canvas.style(...)` block around it.

```mojo
def draw[D: Drawable](mut self, drawable: D, *, style: Style)
```

Draw a `Drawable` of the program's own in `style`, applied over the current style for this call alone. Its parts are drawn in it, and a part drawn with a style of its own applies that over it in turn.

```mojo
# In a `Drawable`'s `draw`, with an `accent: Style` field: the
# plate in the style around it, the disc in `accent` over that.
canvas.draw(self.plate)
canvas.draw(self.disc, style=self.accent)
```

```mojo
def draw(
    mut self,
    drawing: Drawing,
    position: Point,
    *,
    width: OptionalNumber = None,
    height: OptionalNumber = None,
    style: Optional[Style] = None,
)
```

Draw `drawing` centred on `position`, sized to `width` or `height`, the other kept in proportion; given both, it is stretched to them, and given neither, it is its own size. It is scaled as a whole, so it stays sharp, and its strokes thicken with it. A size of 0 or less draws nothing, and nor does one for a side the drawing has no length along, such as the height of a level line.

Given a `style`, it is drawn in it, applied over the current style
for this call alone. Each shape has the fill and stroke the file
gives it, so what shows is the rest, such as `opacity`, `tint`, and
the shadow.

```mojo
# In `update`, with a `logo: Drawing` field:
canvas.draw(self.logo, (0, 0), width=300)
canvas.draw(self.logo, (0, -200), width=80, style=Style(opacity=0.5))
```

### `image`

```mojo
def image(
    mut self,
    image: Image,
    position: Point,
    width: OptionalNumber = None,
    height: OptionalNumber = None,
    *,
    anchor: Anchor = Anchor.CENTER,
    flip_horizontal: Bool = False,
    flip_vertical: Bool = False,
)
```

Draw `image` centred on `position` at its own size, one unit for each of its pixels. It follows the transform, and is tinted and faded by the style's `tint` and `opacity`.

Given a `width` or a `height`, it is that size and the other side is
kept in proportion; given both, it is stretched to them. A width or
height of 0 or less draws nothing.

`anchor` names the point of the image that lands on `position`, as a
`Rectangle`'s does: `Anchor.BOTTOM` stands it on `position`.
`flip_horizontal` swaps its left and right, so a character drawn
facing right faces left, and `flip_vertical` its top and bottom. A
flipped image covers the same place, and its shadow still falls the
same way.

```mojo
# In `update`, with a `player: Image` field:
canvas.image(self.player, (0, 0), height=64)
canvas.image(self.player, (100, 0), height=64, flip_horizontal=True)
```

```mojo
def image(
    mut self,
    animator: Animator,
    position: Point,
    width: OptionalNumber = None,
    height: OptionalNumber = None,
    *,
    anchor: Anchor = Anchor.CENTER,
    flip_horizontal: Bool = False,
    flip_vertical: Bool = False,
)
```

Draw the animator's current frame, sized, placed, and flipped as an image is: a walk drawn facing right walks left with `flip_horizontal=True`.

### `text_color`

```mojo
def text_color(mut self, color: Color)
```

Paint glyphs in `color`. Separate from `fill`, so a shape colour and a label colour do not have to be set in turn; a fully transparent one skips the text entirely. The colour scheme's `ColorRole.ON_SURFACE` unless set.

```mojo
def text_color(mut self, role: ColorRole)
```

Paint glyphs in the colour scheme's colour for `role`, such as `ColorRole.ON_SURFACE`. The colour follows the canvas's scheme, as `fill(role)`'s does.

### `font_size`

```mojo
def font_size(mut self, size: Number)
```

Text height in world units, scaled by autoscale like a coordinate. Glyphs are rasterised at whole pixel sizes, so a fractional size rounds once scaled.

### `font_weight`

```mojo
def font_weight(mut self, weight: FontWeight)
```

Stroke weight of the face, a `FontWeight`. The packaged Noto faces are variable, so this interpolates rather than swapping files.

### `enable_italic`

```mojo
def enable_italic(mut self)
```

Draw text in the face's italic: the font's `italic_path` file where it has one (the packaged Noto Sans does), otherwise its own italic axis, otherwise its upright glyphs slanted.

### `disable_italic`

```mojo
def disable_italic(mut self)
```

Draw text upright again, as it is by default.

### `italic`

```mojo
def italic(mut self, enabled: Bool)
```

Draw text in the face's italic or upright as `enabled` says, for a condition such as `canvas.italic(is_quote)`. For a fixed choice, `enable_italic()` and `disable_italic()` read better.

### `line_spacing`

```mojo
def line_spacing(mut self, spacing: Number)
```

Set how far apart the lines of the next text are, as a multiple of the font's own line height: 1, the default, is the font's spacing, and 1.5 puts half a line of extra space between each pair. 0 draws every line over the first, as does a number below it.

### `tint`

```mojo
def tint(mut self, color: Color)
```

Multiply whatever is rendered next by `color`, channel by channel.

Reaches fill, gradient, stroke, text, image, and shadow alike, never
`background`. `Color.WHITE` (the default) leaves it untouched; a
colour recolours and darkens, and its alpha fades like `opacity`,
which it stacks with. Tints a whole look at once, where `fill`,
`stroke`, and `text_color` each set one part:

```mojo
with canvas.style(tint=Color(255, 90, 90)):
    self.player.draw(canvas)
```

Resolved at record time, like every other style setting.

```mojo
def tint(mut self, role: ColorRole)
```

Multiply whatever is rendered next by the colour scheme's colour for `role`, as `tint(color)` does. The colour follows the canvas's scheme, as `fill(role)`'s does.

### `opacity`

```mojo
def opacity(mut self, value: Number)
```

Fade whatever is rendered next: fill, gradient, stroke, text, image, and shadow alike, never `background`. `1.0` (the default) leaves it untouched; `0.0`, or NaN, renders nothing visible. Each shape composites once, so a translucent one is evenly translucent, stroke and fill included. Resolved at record time, like every other style setting: it cannot reach back and fade what was already rendered.

### `blend_mode`

```mojo
def blend_mode(mut self, mode: BlendMode)
```

Combine whatever is rendered next with what is already there by `mode` (`BlendMode.ADD` for glows, `MULTIPLY` for shadows), instead of painting over it. `BlendMode.NORMAL` (the default) paints over.

Applies to shapes, text, and images, never to `background`.

### `shadow`

```mojo
def shadow(
    mut self,
    color: OptionalColor = None,
    *,
    offset: Optional[Vector] = None,
    blur: OptionalNumber = None,
    spread: OptionalNumber = None,
    inset: Optional[Bool] = None,
    follows_transform: Optional[Bool] = None,
)
```

Cast a shadow behind what is rendered next, switching shadows on. Parts left unset keep their current values, so `shadow(blur=12)` changes only the blur, and `shadow()` with none switches the shadow on as it was; `enable_shadow()` says that more plainly. Shadows are off by default, and start at a translucent black, an offset of `(4, -4)` (down and right, since y is up), a blur of 8, and no spread. `color` is a `Color` or a `ColorRole`, whose colour follows the canvas's colour scheme, as `fill(role)`'s does.

Works like CSS `drop-shadow`: the shadow is the shape's whole
silhouette, fill and stroke together, cast once, so a translucent
fill shows its own shadow through it. Lines cast their stroke, text
its glyphs, and images their alpha. `blur` is the CSS blur radius,
twice the Gaussian's standard deviation; `spread` grows the
silhouette before blurring. Both are world units, scaled like a
coordinate.

`inset=True` paints the shadow inside the shape instead, over its
fill and within its stroke, as if the shape were a hole cut in a
surface: the band shows on the side the offset points away from.
A line's or a curve's inside is its stroke, and `spread` thins it;
text's is its letters and an image's its opaque pixels, which
`spread` leaves as they are.

The offset is fixed to the screen by default, as a light overhead
would cast it: a rotated shape's shadow still falls the same way.
Camera zoom and autoscale still scale it, so it stays in proportion.
`follows_transform=True` applies the offset in the shape's own frame,
before the transform, so it turns and shears with the shape, as a CSS
shadow does under a CSS transform. The shadow combines with what is
beneath it by the style's `blend_mode`, like the shape itself.

```mojo
canvas.shadow(Color(0, 0, 0, 96), offset=Vector(6, -6), blur=12)
canvas.rectangle((0, 0), 120, 80)
```

### `enable_shadow`

```mojo
def enable_shadow(mut self)
```

Switch shadows back on, with the colour, offset, blur, spread, and the rest they had. `shadow(...)` switches them on too. Off by default.

### `disable_shadow`

```mojo
def disable_shadow(mut self)
```

Switch shadows off. Their parts are kept, so `enable_shadow()` brings the same shadow back.

### `shadow_enabled`

```mojo
def shadow_enabled(mut self, enabled: Bool)
```

Switch shadows on or off as `enabled` says, for a condition. For a fixed choice, `enable_shadow()` and `disable_shadow()` read better.

### `text_alignment`

```mojo
def text_alignment(mut self, align: TextAlign)
```

Anchor the next text at one of the nine points of its box, or at its baseline.

One argument covers both axes: `TextAlign.CENTER` (the default) centres
the text on the position, like every other shape, and
`TextAlign.TOP_LEFT` hangs it below and to the right of it. The one-word constants name an edge's
midpoint: `TextAlign.TOP` is top-centre. These are edges of the text box,
which leaves room for an accent above and a tail below. `TextAlign.BASELINE`,
`BASELINE_LEFT`, and `BASELINE_RIGHT` put the line the first line's
letters stand on at the position instead, so pieces of text in
different sizes or fonts line up as one.

### `antialiasing`

```mojo
def antialiasing(self) -> Antialiasing
```

How smooth shape edges are: `run`'s `antialiasing` unless set.

### `set_antialiasing`

```mojo
def set_antialiasing(mut self, level: Antialiasing)
```

Smooth shape edges at `level`: `OFF` for hard pixels.

A frame-wide setting: both backends rasterise the frame when it is
presented, so the level covers every shape in this frame, including
those drawn before the call, and lasts until changed. `run`'s
`antialiasing` argument is the starting level; set it here, in
`__init__` or any frame, to change it. See `Antialiasing`.

### `is_autoclear_enabled`

```mojo
def is_autoclear_enabled(self) -> Bool
```

Whether frames open with the clear to the colour scheme's background. On unless set.

### `set_autoclear_enabled`

```mojo
def set_autoclear_enabled(mut self, enabled: Bool)
```

Switch the clear each frame opens with off or back on.

On by default, clearing to the colour scheme's background, so a
program that never calls `background()` is drawn on it. Off lets ink
accumulate across frames, on either backend.

A frame-wide setting: it applies to this whole frame, wherever in it
it is called (off takes this frame's opening clear back out, on puts
it back), and lasts until changed, so set it once in `__init__`. An
opaque `background()` already drawn this frame stays either way.

No effect on an offscreen canvas, which has no frames to open and
starts transparent; it is only read back. For a fixed choice,
`enable_autoclear()` and `disable_autoclear()` read better.

### `enable_autoclear`

```mojo
def enable_autoclear(mut self)
```

Open every frame cleared to the colour scheme's background again, as by default. A frame-wide setting, like `set_autoclear_enabled`.

### `disable_autoclear`

```mojo
def disable_autoclear(mut self)
```

Stop clearing each frame, so what was drawn stays and new ink accumulates over it. A frame-wide setting that lasts until changed, so call it once in `__init__`; see `set_autoclear_enabled`.

### `color_scheme`

```mojo
def color_scheme(self) -> ColorScheme
```

The colour scheme a style's colour roles are taken from, and the frame is cleared to. `ColorScheme.light()` unless set, here or with `run`'s `color_scheme`.

### `set_color_scheme`

```mojo
def set_color_scheme(mut self, scheme: ColorScheme)
```

Take a style's colour roles, such as `ColorRole.PRIMARY`, from `scheme` from now on, clear each frame to its background, and draw a `UI` and a widget in it unless they are given colours of their own.

The style a canvas starts with takes its colours by role: the
stroke and the text are `ColorRole.ON_SURFACE`, and the fill, off
until switched on, `ColorRole.PRIMARY`. So a program that sets no
colours of its own is drawn in the scheme, and this one call turns
all of it light or dark:

```mojo
# In `__init__`:
canvas.set_color_scheme(ColorScheme.light())

# In `update`:
canvas.enable_fill()
canvas.circle((0, 0), 40)  # the light scheme's primary, outlined
```

A colour set by role, in the style or in the style every frame
starts from, takes the new scheme's colour, so the order of this
call and the style calls in `__init__` doesn't matter. The frame's
opening clear takes the new background too, unless a `background()`
has replaced it. What was drawn before this call keeps its colours.
It lasts until changed, so set it once in `__init__`.

### `font`

```mojo
def font(mut self, font: Font)
```

Draw the next text in `font`, a face from `Font.load`.

Part of the style, like `fill`: set in `__init__`, it holds for
every frame; set in `update`, for the rest of the frame, or for a
`with canvas.style(font=...)` block. Each `text` call keeps the
face it was drawn with.

### `text_width`

```mojo
def text_width[T: Writable](self, text: T, *, width: OptionalNumber = None) -> Float64
```

How wide `text(text, ...)` would render under the current font, size, and weight, in the units the next render call is positioned in: the width of its widest line. Given a `width`, the text is wrapped at it first, as `text(text, ..., width=width)` wraps it, so the result is at most `width` unless a single glyph is wider.

Exact for any prefix of a line too, since glyphs sit advance to
advance with no kerning, so a caret after a line's first few
characters goes at the line's left edge plus the width of those
characters. With the default `TextAlign.CENTER`, that left edge is
`position.x - text_width(line) / 2`.

### `text_height`

```mojo
def text_height[T: Writable](self, text: T, *, width: OptionalNumber = None) -> Float64
```

How tall `text(text, ...)` would render under the current font and size, in the units the next render call is positioned in: from the font's ascent above the first line to its descent below the last, the box `text_alignment` anchors. Each line break adds `text_line_height()`. Given a `width`, the text is wrapped at it first, and every line it wraps onto is counted.

### `text_ascent`

```mojo
def text_ascent(self) -> Float64
```

How far the current font, at the current size, reaches above the baseline, in the units the next render call is positioned in: from the line the letters stand on to the top of the text's box. It is the font's own measure, room for an accented capital included, so it is the same whatever the text says.

### `text_descent`

```mojo
def text_descent(self) -> Float64
```

How far the current font, at the current size, reaches below the baseline, as `text_ascent` measures above it: the room for the tail of a "g" or a "y". It is 0 or more. One line's `text_height` is the ascent and the descent together.

### `text_line_height`

```mojo
def text_line_height(self) -> Float64
```

How far apart the baselines of two lines of text are in the current style, in the units the next render call is positioned in: the font's own line height times `line_spacing`. Use it to place a line of your own under text drawn with another call.

### `text`

```mojo
def text[T: Writable](
    mut self,
    text: T,
    position: Point,
    *,
    width: OptionalNumber = None,
)
```

Draw `text` at `position` in the current text style, anchored by `text_alignment`. `text` is a string, or anything else that can be printed, such as a number, which is drawn as `print` writes it.

A newline starts a new line, `text_line_height()` below; each line
is aligned on its own, and the alignment's top and bottom are those
of the whole block (see `text_height`).

Given a `width`, the text is wrapped onto as many lines as keep each
at most `width` units wide. A line breaks at its last space that
fits, the spaces dropped; a word wider than `width` alone breaks
between its letters. Newlines still break, and each line is aligned
on its own, so `text_alignment` both anchors the block and aligns its
lines: `TextAlign.TOP_LEFT` sets ragged right text hanging from
`position`. Measure the block with `text_width(text, width=...)` and
`text_height(text, width=...)`.

```mojo
# In `update`, with `score: Int` and `story: String` fields:
canvas.text(self.score, (0, 100))
canvas.text(self.story, (0, 0), width=300)
```
