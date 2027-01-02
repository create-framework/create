# `create.drawing` internals

`create.drawing` turns what a program draws into pixels. A `Canvas` render call records a command
and touches no pixels. When the frame is presented, a `Backend` replays the frame's commands, on the
CPU rasteriser or on the graphics card, through SDL's GPU API: Vulkan on Linux and Metal on macOS.
Pixel reads and captures replay on the CPU either way. This page is for working on the package: the
[user guide](../../../../docs/guide/README.md) covers using it, and
[ARCHITECTURE.md](../../../ARCHITECTURE.md) where it sits and the layering rules.

## Files

| File | Role |
|---|---|
| `canvas.mojo` | `Canvas` (records commands, touches no pixels), `_PersistentCanvasState`, the guards |
| `_command.mojo` | `RenderCommand`, its `RenderPayload` variant (one struct per kind) and their builders; `grow_region`, a region grown with its corners turned by the join; `_fill_box`, the box a fill gradient spans |
| `pattern.mojo` | The public `Pattern`: an image, its tile size, and whether it covers a shape instead (`fill(image)`) |
| `_image_fill.mojo` | `_ImageFill`, the image a recorded fill paints, its texel mapping in device pixels, and `_sample`, the sampling both replays follow (see [Image fills](#image-fills)) |
| `_shader_paint.mojo` | `_ShaderPaint`, a program's `Shader` carried into the replay: its heap cell and the C functions compiled into the program that shade a run of pixels and free the cell (see [Shaders](#shaders)) |
| `_shade.mojo` | A command's shader placed in device pixels (`placed_shader`), and a rectangle shaded with it, on the pool (`shade_rect`) for both replays, or on the graphics card (`shade_rect_on_gpu`) |
| `_gpu_shading.mojo` | Runs a function over the pixels of a rectangle on the graphics card: the device, the kernel, and the only import of `max` (see [Shaders](#shaders)) |
| `_paint.mojo` | `Paint`, what a command paints with (fill, stroke, shadow, blend mode), and `TextStyle`, what text is set in |
| `drawable.mojo` | `Drawable`, a program's own type that draws its parts onto a canvas |
| `drawing.mojo` | `Drawing`, vector art loaded from an SVG file: its loaders, which parse in the compiled library, and its shapes, frame, and verbs |
| `_svg.mojo` | `_DrawingPart`, one shape of a drawing with its paint and styles, and `_read_svg`, the walk from an SVG's XML to parts (see [Drawings](#drawings)) |
| `_svg_writer.mojo` | `frame_svg`, a frame's recorded commands as an SVG document: what `canvas.save_svg` writes (see [Saving an SVG](#saving-an-svg)) |
| `_svg_path.mojo` | Path data (`d`) and point lists to `_Subpath`s, elliptical arcs as Béziers |
| `_svg_values.mojo` | SVG's colours, lengths with units, and `transform` lists |
| `_svg_css.mojo` | A `<style>` sheet's rules, their simple selectors, and their declarations |
| `_svg_gradient.mojo` | `_SVGGradient`, an SVG gradient as a part keeps it, and `_fitted`, the `Gradient` that paints it over a shape's box |
| `_svg_scan.mojo` | `_Scanner`, the numbers, flags, and words every SVG parser reads |
| `_geometry_target.mojo` | `_GeometryTarget`, what takes one primitive per kind of shape, and `draw_geometry`, the one place a generic `Geometry` is matched to its kind |
| `_shape_command.mojo` | `shape_command` (one overload per kind) and `curves_command`: a shape as the command that records it, ellipses, capsules, and rounded polygons and sectors flattened; `RegionCapture`, the geometry target a clip draws its region into |
| `_backend.mojo` | `Backend`: the command buffer, reads, and captures, and the window's last frame the loop lends it during `update`; replays commands via `present` (CPU) or `present_gpu` (through the GPU loop's `GPURenderer`) |
| `_backend_handle.mojo` | `BackendHandle`: how `_PersistentCanvasState` holds its `Backend`: on the heap, built and dropped by the compiled library, reached through `handle[]` |
| `_resources.mojo` | `Resources`: the text renderer and the interned images, which every replay draws from |
| `_command_buffer.mojo` | `CommandBuffer`: the frame being recorded: its commands, its `canvas.clip` levels, the record count reads are cached against, and the opening clear `autoclear` switches |
| `_still_picture.mojo` | `_StillPicture`: what `__init__` drew in a program without an `update`, kept as commands and recorded again under a new window mapping |
| `_captures.mojo` | `Captures`: the recording's state (its recorder, slot timing) and a failure that stopped it; the backend does its replays |
| `_cpu_replay.mojo` | `CpuReplay`: commands rasterised onto a `Surface`: the CPU backend's presents and every capture and read; shadows, clips, and antialiasing around the rasterisers. Handed the images, clips, and antialiasing by `Backend.replay`, as `GPURenderer.render` is |
| `_raster.mojo` | CPU rasteriser over a `Surface`; called only from `_cpu_replay.mojo` |
| `_bounds.mojo` | `shape_box`, `shadow_box`, and `clip_boxes`, the device pixels a command, its shadow, and each clip can reach, for skipping what can't be seen (see [What can't be seen](#what-cant-be-seen)) |
| `_pool.mojo` | `_Pool`, the pthreads the CPU replay draws its tiles on; `thread_count` (`CREATE_THREADS`, or the cores) and `shared_pool`, the process's one pool, with its claim (`claim_shared_pool`) |
| `_surface.mojo` | `Surface`, the borrowed RGBA view the rasteriser writes, and `MemorySurface`, an owned buffer (headless runs, pixel reads, offscreen canvases); `run_headless` hands its pixels over as an `Image` |
| `_gif.mojo` | `GifWriter`, the file behind `canvas.start_recording`: header, each frame's delay and disposal, trailer, streamed to a temporary file renamed into place |
| `_gif_recorder.mojo` | `GifRecorder`, the thread that encodes a recording's frames and writes them through a `GifWriter` |
| `_gif_encoder.mojo` | `GifEncoder`, a GIF frame's bytes from its pixels: the rectangle that changed, quantising (exact up to 256 colours, else median cut, optional Floyd-Steinberg, optionally a transparent index for pixels under half alpha), and LZW |
| `_gpu.mojo` | `GPU`: a graphics device opened through SDL's GPU API, its functions, and the structs they take; `is_software_renderer` |
| `_gpu_renderer.mojo` | `GPURenderer`: carries a frame's segments out through SDL's GPU API: pipelines, textures, buffers, and the frame's targets; shows the frame in a window |
| `_vulkan.mojo` | `largest_texture`: the largest texture the graphics card takes, which Vulkan is asked, since SDL can't say |
| `_text.mojo` | `TextRenderer`: the glyph cache and layout both backends place text with; faces are `create.text.Font` |
| `_frame_planner.mojo` | `FramePlanner`: a frame's commands turned into segments of uploads and draws: batching, clips, the glyph atlas, ramps, and which texture holds what. Calls no graphics API |
| `_frame_plan.mojo` | How the GPU draws, as values: `DrawState`, how a batch blends and what it does with the stencil (`StencilUse`), `TextureUpload`, the pixels a texture is given, `Draw`, a draw call, and `Segment`, a part of a frame |
| `_tessellate.mojo` | `RenderCommand` to triangles for the GPU |
| `shaders/`, `_shaders.mojo` | The GPU's shaders for SDL's GPU API, in GLSL 450, and what `pixi run embed-shaders` compiles them to: SPIR-V for Vulkan and Metal's language, embedded in the library |
| `_texture_size.mojo` | Pixels averaged down to the largest texture the graphics card takes |
| `_stroke.mojo` | Stroke alignment for both replays: `stroke_offset` (how far a command grows) and `aligned_stroke` (the command grown so its inset ring lands where `stroke_alignment` says) |
| `stroke_cap.mojo` / `stroke_join.mojo` / `stroke_align.mojo` | The public `StrokeCap`, `StrokeJoin`, and `StrokeAlign` enums; `_MITER_LIMIT` |
| `_join.mojo` | `join_corner`, how every stroker turns the outside of a corner: a mitre's point, a bevel, or an arc; `mitred_corner`, the mitre's point alone where the join is drawn as one, asked first at every joint since it allocates nothing |
| `stroke_dash.mojo` | The public `StrokeDash`: its presets, patterns, and `_resolved`, a preset as lengths |
| `_dash.mojo` | Dashed strokes for both replays: the stroke's middle per kind, the pattern walked along it (`dash_path`), each dash a `stroke_pieces` strip (`dashed_stroke`) |
| `_shadow.mojo` | Shadow geometry shared by both backends: `shadow_command` (the hard silhouette as a command, offset matrix composed in), `BlurredSilhouette` (analytic Gaussian coverage for shapes), `InsetRegion` (a rectangle's or circle's inset interior and cut) |
| `_inset.mojo` | Inset shadows for both backends: `inset_uncovered` (how much of each interior pixel the silhouette leaves uncovered), `interior_pieces`, `inset_layer` (text or an image drawn with its shadow mixed in) |
| `_pieces.mojo` | `Pieces`, a shape as convex device pieces (fill and stroke, quads and polygons); `fill_pieces`, the CPU's one way to fill them; `pieces_mask` and `pieces_shadow_mask`, their mask, sharp and blurred |
| `_lower.mojo` | `shape_pieces`, the one lowering of every kind but rectangles and circles (lines, curves, sectors, polygons, triangles; and any dashed shape) to `Pieces`; `shape_shadow_mask`; `is_lowered`, `is_plain_triangle` |
| `_curve.mojo` | Bézier stroke geometry: flattening in device pixels, the quad strip with its caps and joins (`stroke_pieces`) |
| `_sector.mojo` | Sector fill and stroke tiled into device quads (`sector_quads`, returning `Pieces`) |
| `_polygon.mojo` | Polygon fill and stroke tiled into device quads (`polygon_quads`, returning `Pieces`) |
| `_triangle.mojo` | A rounded or stroked triangle as a convex fill and ring quads (`triangle_pieces`, returning `Pieces`) |
| `_coverage.mojo` | CPU antialiasing: `composite_coverage` turns a shape's runs recorded on a finer grid into per-pixel coverage, composited once |
| `_clip.mojo` | `_Clip` (one `canvas.clip` level: region command, invert, parent) and `_ClipRows`, the CPU replay's per-row runs of a clip, each with its coverage |
| `_blur.mojo` | Gaussian blur of an alpha mask, for text and image shadows, through the box passes in `image/_blur.mojo` that `Image.blur` shares; `PlacedMask`, a mask placed on the device; `ShadowPart`, how much of an image's silhouette is blurred and cached; the blurred-mask cache limit and key |
| `_shadow_cache.mojo` | `ShadowCache`, the blurred image shadows either backend keeps between frames |
| `_pixel_box.mojo` | `PixelBox`, a box of whole device pixels: the surface, and the part of a mask or a layer near it |
| `_transform.mojo` | Shared by both replay paths (split out to avoid an import cycle, so both agree on the numbers) |
| `_image_mapping.mojo` | Where an image lands, for both replays: `upright` (the plain blit's device rect, `upright_rect`) or not (`image_mapping`, the device-to-texel inverse; `image_corners`, the GPU's quad) |

Corner rounding's maths (the clamps, `corner_fillet`, `rounded_vertices`, `rounded_sector_vertices`)
lives in `create/geometry/_fillet.mojo`, so the geometry's `contains`/`intersects` and both replays
agree on it.

## Canvas, commands, and backends

A `Canvas` render call **records, never paints**: it appends a `RenderCommand` (local geometry,
transform at record time, style resolved now) to the `Backend`. Nothing rasterises until
`present`/`present_gpu` replays the frame, so later style calls can't reach back. Images are
interned into the backend at record time (the command carries an id); text is recorded as an owned
`String` and laid out at replay. Add a shape by adding a payload to `_command.mojo`'s
`RenderPayload` and lowering it in `_lower.mojo`'s `shape_pieces` (below), never by calling
`_raster.mojo` from `Canvas`.

**Every kind but two is lowered to pieces.** A line, a curve, a sector, a polygon, or a triangle
reaches both replays through `shape_pieces(c, m, scale)`, which gives convex device pieces for the
fill and the stroke, holding only what the paint shows. The CPU fills them with `fill_pieces`:
`fill_quad` for each quad, and `fill_convex` for each polygon, whose half-open rule composites a
shared edge once. The GPU pushes them with `emit_pieces`. A blurred shadow is the shadow command's
pieces, masked (`shape_shadow_mask`). So both replays draw the same pieces, and a new lowered kind
needs only a branch in `shape_pieces` and a tiler returning `Pieces`; no backend has to learn it.

Rectangles and circles are not lowered: each replay rasterises them from their equations
(`CpuReplay._rect`/`_circle`, `emit_rect`/`emit_circle`), which is where they are fast. Their
shadows blur analytically, unless their stroke is dashed (see Dashes). A plain triangle's fill, with
no rounding and no visible stroke (`is_plain_triangle`), isn't lowered either: it is one
`fill_triangle` pass on the CPU, or one triangle on the GPU.

**`drawing` decides how every shape is drawn; a shape knows nothing of drawing.**
`canvas.draw(shape)` calls `draw_geometry` (`_geometry_target.mojo`), which matches the shape's type
to its kind when the program is compiled and calls the target's primitive for it (`_rectangle`,
`_circle`, `_ellipse`, `_capsule`, `_triangle`, `_sector`, `_polygon`, `_line`, `_curves`); on
`Canvas`, each records `shape_command(shape, transform, style, scale)`. The targets are `Canvas` and
`RegionCapture`, each a `_GeometryTarget`. The named methods (`rectangle(position, width, height)`,
…) only build the shape, resolving `corner_radius` against the style, and call `draw`. A program's
own type is a `Drawable` (`drawable.mojo`), whose `draw(canvas)` draws its parts. A new shape kind
needs a geometry type, a branch in `draw_geometry`, a primitive on `_GeometryTarget`, and its
targets, a `shape_command` overload, and the payload above.

**A command is a header and a payload.** The header (`transform`, `paint`, `clip`, `stroke_grow`) is
every kind's; `payload` is a `Variant` of one struct per kind (`ClearPayload`, `RectPayload`,
`CirclePayload`, `LinePayload`, `TrianglePayload`, `ImagePayload`, `TextPayload`,
`LetterboxPayload`, `CurvesPayload`, `SectorPayload`, `PolygonPayload`), each naming its own fields.
Test the kind with `c.payload.isa[RectPayload]()` and read or change it through
`c.payload[RectPayload]` (bind it once with `ref rect = c.payload[RectPayload]`); `c.is_region()`
and `c.is_shape()` name the groups the replays dispatch on. Reading the wrong payload aborts rather
than reading another kind's numbers.

**A `Style` is a set of changes; the canvas holds a `_ResolvedStyle`.** The public `Style` has an
`Optional` field per part, and a part left unset changes nothing. The canvas's own style, the one
its style calls write and every command reads, is an internal `_ResolvedStyle` with every part
decided (`style.mojo`). `canvas.style(s)` applies `s` to it through `_ResolvedStyle.apply`, which
mirrors the style calls' rules and turns a colour given as a `ColorRole` (an `OptionalColor`) into
the colour `_PersistentCanvasState.color_scheme` gives it, and its guard restores the whole resolved
style; the keyword form makes the style calls directly, which measured faster than building a
`Style` to apply. `ui` resolves its widgets' looks the same way and draws them with
`canvas._with_style`. Below, "the style" is the resolved one.

**A colour set by role keeps its role.** Beside each of its colours (fill, stroke, text, tint, and
shadow) `_ResolvedStyle` holds the `ColorRole` it was taken from, if any: the `set_*` methods set
both, and a plain colour clears the role. `_resolve_roles(scheme)` takes each role's colour again,
and runs wherever the scheme may have changed since: in `set_color_scheme`, on the starting style
when a frame's `Canvas` is built, and on the style a `_StyleGuard` restores. Commands are recorded
with the colours alone, so what was drawn keeps them, and no draw call does more work.
`canvas._with_style` drops the roles of the look it installs (`_drop_roles`): `ui` resolved it
against a scheme of its own and may have faded its colours since, which a role taken again would
undo.

**A command keeps what it paints with, not the `Style`.** `paint` is a `Paint` (`_paint.mojo`): the
style's fill, stroke, shadow, and blend mode, field for field, from `style._paint()`, with tint and
opacity folded into its colours by `RenderCommand.__init__`. What only one kind reads rides on its
payload: a text command's face, size, weight, slant, alignment, and colour are a `TextStyle`
(`style._text_style()`), an image's tint is `ImagePayload.tint`. The `TextStyle` sits behind an
`ArcPointer`. A `Font` alone is 80 bytes, and a `Variant` is as large as its largest arm, so held
inline it made every command's payload as large as a text command's, and replay measurably slower.
Copies share it, so change it through `TextPayload.recolor`, which copies first. The builders still
take the resolved style. The visibility checks the replays gate on (`_fill_visible`,
`_stroke_visible`, `_shadow_visible`) are `Paint`'s.

**A canvas records in the program and replays in the compiled library** (see [The compiled
library](../../../ARCHITECTURE.md#the-compiled-library)). The recording calls stay source: they
build a command and append it through `self._state._backend[].buffer`, which compiles only the
command buffer. Every method that reaches a replay, the text renderer, or a capture (`color_at`,
`snapshot`, `save_image`, `save_svg`, `save_screenshot`, the recording calls, `text_width`, and
`text_height`, and interning an image) does its work in a `_here` twin, which the program reaches
through the library's entry point and the library calls directly. A new such method follows the same
pattern.

`Canvas` holds no `Surface`, and takes its geometry from the `Viewport` alone. Don't add a `Surface`
field or parameter, and don't import `_platform` from `canvas.mojo`. Two things survive the frame
boundary:

- `_PersistentCanvasState`: the `Backend` and the `Viewport`, which `_release` moves in and back
  out, the frame-wide settings a program sets on the canvas: `autoclear`, `color_scheme`, `camera`
  and, through the backend, `antialiasing`, and `style`, the style every frame's `Canvas` starts
  from. `first_step` sets it to the style `__init__` left; nothing writes a later frame's style
  back, so every frame starts the same way. The transforms and the clip are not kept: each
  `translate` builds on the last, so carried over they would pile up.
- `App`, in `app`, owned by the loop and home to `window`, `time`, and `input`. The window's
  settings that map the design onto the window reach `Canvas` as plain values, through
  `_set_viewport`, and its letterbox colour as an argument of `_render_letterbox`.

The transform stack and the frame's style deliberately don't survive it.

A frame-wide setting applies to the whole frame it is set in, because nothing is rasterised until
present: the loop calls `_render_letterbox` at the end of the frame, and both replays read
`antialiasing` when they run. `canvas.set_antialiasing` bumps `CommandBuffer.recorded` so a cached
read replays at the new level.

The camera is folded into `RenderCommand.transform`; nothing below `Canvas` knows it exists.
`canvas.camera` is a public field the program assigns without telling the canvas, so the canvas
keeps a copy of the camera it built `_transform` for, and `_check_camera`, which every reader of
`_transform` calls first, rebuilds the transform when the two differ. `_release` writes the camera
back into `_PersistentCanvasState`, the one setting it writes back, since the canvas holds the live
copy.

A camera that has been shaken depends on the run clock (`create.time._run_clock`) while its value
stays the same, so for such a camera the canvas also records the clock's time it built `_transform`
at, and `_check_camera` rebuilds the transform when the clock has moved; an offscreen canvas
outlives the frame. A camera that was never shaken never reads the clock. `canvas.parallax` and
`canvas.overlay` are guards that swap `camera` for a block, a scaled copy or the identity, and put
the saved one back on exit.

**The loop picks the replay, not the backend.** `run` branches on its `backend` argument once, into
the CPU loop or the GPU one (for `AUTO`, see [../app/README.md](../app/README.md)), and only the GPU
loops (`_run_gpu`, `_headless_gpu`) own a `GPURenderer`: built after their window or
`HeadlessVideo`, since a graphics device needs SDL's video running, and dropped before it. They pass
it to `Backend.present_gpu(renderer, …)`; the CPU loops call `present(surface, …)`. So a `Backend`
never holds GPU state, and there is no backend kind to get wrong. Everything a canvas needs,
whichever loop presents it, is on the `Backend`: recording, text measurement, images, reads, and
captures. Reads and captures replay on the CPU either way.

The autoclear is a recorded `ClearPayload`, so every path handles it: the GPU clears its target as
the render pass begins when nothing is drawn before it, an opaque `canvas.background()` replaces it
via `CommandBuffer.record_clear` (`_fill_is_opaque`), and a transparent `save_image` masks it out.
`Canvas`'s constructor records it through `CommandBuffer.open_with_clear`, which sets
`autoclear_head` when the clear is the frame's first command: the flag then says the first command
is still that clear. It is left unset when commands were recorded before it, as when a canvas is
built over a frame that wasn't presented. `canvas.set_autoclear_enabled(...)`, which
`enable_autoclear` and `disable_autoclear` call, calls `CommandBuffer.set_autoclear`. Switching the
autoclear off takes the clear back out, but only while `autoclear_head` holds: a `background()` that
replaced the clear stays. Switching it on inserts the clear at index 0. Either way, it bumps
`recorded`. `set_autoclear` asserts that the frame still opens with a clear while `autoclear_head`
holds, before taking it out.

**Whether a frame drew anything** is `Canvas._drew()`, which an on-demand loop reads to keep the
last image (see the [`app` README](../app/README.md)). The frame canvas's constructor sets
`CommandBuffer.opened_at` to `recorded` once the autoclear is in, so anything recorded after it is
the program's: a draw, a `background()`, `set_autoclear`, and `set_antialiasing` all bump
`recorded`. The loop's `_frame` counts a change of the window's letterbox colour as drawing too.
`step` reads it before `_render_letterbox`, which is the loop's own. A frame that drew nothing is
dropped with `Backend._keep_last_frame()`, which clears the commands and clips as a present does,
without replaying them and without expiring images, so the window's pixels, or the GPU renderer's
frame target, keep the last frame.

## Gradients

A fill gradient rides on the command's `Paint` (`fill_source`, which holds a gradient, an image, or
a shader); tint and opacity multiply its stops and its ramp at record time. Everything a replay
needs comes from three pieces in `create/drawing/gradient.mojo`, shared so the backends agree:
- **The ramp:** `_RAMP_SIZE` (256) colours sampled from the stops at construction, behind an
  `ArcPointer` with the stops, so copying a `Gradient` (and the `Style` or `Paint` holding one) is a
  refcount. `_tinted` multiplies the ramp's entries (`_tinted_ramp`) rather than sampling another
  from the tinted stops, which for a faded gradient cost far more than recording the shape.
- **The device mapping:** `_device_mapping(m.inverse(), center, half)`, with the box from
  `_fill_box(c)`. The parameter (linear) or the position whose length it is (radial) is **affine in
  device pixels**: the whole design rests on that.
- **The sample:** `_sample(t, x, y)` reads linearly between two ramp entries and adds the 4x4 Bayer
  threshold (`_BAYER`) before flooring to bytes. Exact ramp colours come out unchanged. It reads in
  fixed point, in 65536ths of a step (`_FRACTION_BITS`), which is what lets the CPU's vector loop
  give every pixel the same colour `_sample` does at a fraction of the cost.

**CPU:** the fill call sites pass a `FillPaint` (`_raster.mojo`) from `_fill_paint(c, m)`. A `Color`
converts to a `FillPaint` implicitly, so stroke and shadow calls are untouched. `fill_span`'s
`FillPaint` overload is the choke point: a solid goes to the colour loop, any paint that changes per
pixel to `_shade_span`. That places the paint for the run once, as a `_LaneSource` (`_GradientRun`,
`_ImageRun`, `_ShaderRun`, or `_SolidRun` under an inset shadow), and `_shade_groups` works four
pixels at a time: their colours as lanes (`color/_lanes.mojo`), the inset shadow laid over them
(`_InsetShade._lanes`, `_over_lanes`, which matches `Color.over` bit for bit), composited through
`_composite_lanes`, the colour loop's own four-pixel step, so the two can't disagree. Every pixel
gets the colour `FillPaint._at` gives it alone, which
`test_every_per_pixel_paint_matches_its_pixels` checks. Decide solid-or-shaded once per run (or per
rect, in `fill_pixels`), never per pixel; a solid `FillPaint` is a colour and four empty
`Optional`s. `shadow_command` clears the fill source, since a shadow is one colour.

**GPU:** the fill emitters take a `fill_slot`; after emitting a fill, `_shade_fill` rewrites that
run of vertices to `MODE_GRADIENT` with the mapping's value at each vertex, the same post-pass
`emit_inset_shadow` uses. So a fill's vertices must be one contiguous run (`emit_circle` emits its
fan, then its ring). The ramp texture (256x256 RGBA) holds one ramp per row, cached by
`_stops_key` + `_same_stops` across frames; full, it ends the segment and starts over. Linear
filtering along the row is the CPU's read between entries; the shader indexes `BAYER` by device
pixel counted from the top, as the CPU does.

**Background:** `background(gradient)` records a `ClearPayload` sized to the design area, with the
canvas's base matrix, so `_fill_box` and the mapping work as for a rect, and a capture's `pre` maps
it like any command. The CPU shades every row; the GPU draws a quad over the frame (never a clear,
which takes one colour).

Parity is checked per pixel, not just structurally: `test_gradient_fill.mojo` renders each scene on
both backends and compares away from edges within one level.

## Image fills

A `Pattern` in the style becomes an `_ImageFill` in the command's `Paint` (`fill_source`), built by
`_ResolvedStyle._fill_source`; tint and opacity fold into its `tint` at record time, as they fold
into a gradient's stops. `canvas.fill(image)` is a covering `Pattern` (`_cover`), so the style, the
paint, and both replays only ever handle one kind of image fill. `create/drawing/_image_fill.mojo`
holds what both replays share:
- **Where the image lies:** tiles from the shape's local origin, every `width` and `height`, top row
  towards +y; or one image over `_fill_box`, scaled to cover it and centred. `_device_mapping` turns
  that into texel coordinates **affine in device pixels**, as a gradient's parameter is.
- **The sample:** `_sample(u, v)` is bilinear between the four nearest texel centres, mixed
  premultiplied, the indices wrapped (tiles) or clamped (cover), then tinted. No mipmaps and no
  dither. Four pixels are sampled at once (`_lanes`, `_image_lanes`): their texel coordinates in
  `Float64`, since they grow with the distance from the shape's origin, and the mix in `Float32`
  lanes. `_sample` is lane 0 of four, so one pixel and a run agree exactly.

**Interning:** the GPU backend keys an image's texture by its backend id, so the image is interned
when the command is recorded, in `Canvas._record`, which every region and clear that can carry a
fill goes through. Interning on every record also keeps an image that is only a fill from being
dropped after `IMAGE_KEEP_FRAMES`. The CPU reads the pixels from the `Image` the fill holds, shared
rather than copied.

**CPU:** `_fill_paint` builds a `FillPaint` with an `_ImageShade` (the fill and its mapping), which
`_shade_span` places for each run as an `_ImageRun`, sampled four pixels at a time (`_image_lanes`).

**GPU:** `_fill_slot` binds the image on one of the image slots, as `canvas.image` does, so an image
fill breaks a batch only as an image does, and `_shade_fill` rewrites the fill's vertices to
`MODE_IMAGE_FILL`. A tiled fill's texel coordinates are counted from the tile under the shape's
centre, since a vertex's `Float32`s are too coarse for them far from the origin. The fragment
shader's `image_fill` does `_sample`'s sums with `texelFetch`, rather than through a repeating
sampler and `texture`: a slot has one sampler, and the same image may be drawn clamped by
`canvas.image` in the same batch. Parity is checked per pixel in `test_pattern_fill.mojo`, as for
gradients.

**Background:** `background(pattern)` and `background(image)` record a `ClearPayload` as a gradient
background does. An image clear never replaces the autoclear (`_fill_is_opaque`), since knowing
whether an image is opaque throughout costs a scan of its pixels.

## Shaders

A program's own `Shader` (`create/image/shader.mojo`) paints a fill or a background, as a gradient
does. The type exists only in the program, and the replay runs in the compiled library, so
`canvas.fill[S]` wraps the shader in a `_ShaderPaint` (`_shader_paint.mojo`) when it is set: a copy
of the shader moved into a heap cell, shared by every copy of the paint, and three C functions
compiled into the program: `_shade_row[S]`, which shades a run of pixels into a buffer on the CPU,
`_shade_on_gpu[S]`, which shades a rectangle of them on the graphics card, and `_drop_shader[S]`,
which frees the cell when the last share goes. The value is copied there, so two shapes drawn with
different settings of one shader keep their own.

**A shader calculates in `Float32`, and its fields are plain values,** so that every one can run on
a graphics card. `_check_fields` (`create/image/shader.mojo`) refuses any other field when the
program is compiled, such as a `Color`, whose `Float32` form is `Color32`. It is called both where
`_ShaderPaint.of` wraps a shader and in `Image.filter`. A shader's source is always as large as what
it shades, so `pixel.color` is the source's pixel in the same column and row. Working it out from
`position` could give the pixel beside it, since a `Point32` is rounded.

**From a pixel's column and row to the colour its shader gives, nothing uses `Float64`,** so all of
it, `Pixel` and `_Source` included, can be compiled for a graphics card that has none. A command's
transforms are combined and inverted as `Transform`s, and only the finished ones are rounded, once,
to the `_Transform32`s (`create/math/_transform32.mojo`) that place each pixel. So a shape far from
the origin, with the camera there too, still gets a precise `local`. The style's tint is applied
after the shader, and does use `Float64`.

- **It rides on `Paint` as `fill_source`,** where a gradient or an image does, so a fill has one of
  the three. Tint and opacity can't be folded into colours not yet known, so
  `RenderCommand.__init__` keeps them as the `tint` of its `_ShaderFill`, which multiplies each
  colour the shader gives. A shader fill counts as visible unless that tint hides it, and a shader
  clear never counts as opaque, so it never replaces the autoclear.
- **`_shade.mojo` places it in device pixels** for a command mapped by `m`: `placed_shader(c, m)`
  gives a `_PlacedShader` (`_raster.mojo`) whose `to_position` is `m.inverse()`, the command's own
  coordinates, and whose `to_local` maps `_fill_box(c)` onto 0 to 1, y up (`box_to_local`).
  `shade_rect` shades a rectangle of device pixels with it into an RGBA buffer, in tiles of rows on
  the pool when it is large.
- **CPU:** `_fill_paint` gives a `FillPaint` with the placed shader, and `fill_span`'s per-pixel arm
  sends it to `_shade_shader`, which asks for a chunk of the run at a time (`_SHADE_CHUNK`) and
  hands it to `_shade_groups` as a `_ShaderRun`, as every other per-pixel fill is composited. An
  antialiased edge reads one pixel at a time through `FillPaint._at`. The shader runs on the pool's
  threads with everything else in the tile.
- **GPU:** SDL's pipelines can't run the program's code, so the backend draws the shader's colours
  as a texture. `FramePlanner._shader_fill` emits the fill as a white one, inset to the stroke's
  inner edge (`emit_fill`), and `_shade_vertices` finds the device box its vertices cover, clamped
  to the frame, shades it with `_shaded`, uploads it as a texture for this frame (`_frame_texture`),
  and turns the vertices to `MODE_TEXTURE` on its slot, their `uv` the position in the box, so each
  texel lands on its device pixel and nearest sampling reads it exactly. The stroke follows as its
  own emit, around the fill. A shader background is a quad over the frame, shaded the same way. Each
  shader fill costs a texture upload of its box a frame, so many small ones batch less well than
  solid fills. `test_gpu_shader_fill.mojo` checks the two backends per pixel away from edges.

**A kernel shades all but the tiniest.** `FramePlanner._shaded` calls `shade_rect_on_gpu` for a box
of `_GPU_SHADED_PIXELS` or more, and `shade_rect` for the rest:

- **`_gpu_shading.shade[body]` runs a function over every pixel of a rectangle** through Modular's
  `max`, which reaches the card through CUDA, HIP, or Metal, apart from SDL's Vulkan or Metal
  device. It knows neither `Shader` nor `Pixel`: `_shader_paint` gives it `_gpu_pixel[S]`, which
  builds the `Pixel` and calls `color`. The shader's bytes and the `_ShadeRect`'s are copied to the
  card, with the source's pixels if it has one, and the shaded pixels back, so they cross the bus
  twice: down for the program, and up again as SDL's texture. Mojo has no way to share the memory
  with SDL's device.
- **The kernel is the program's.** Only the program knows the shader's type, so the compiled library
  holds no kernel and opens no device: it calls the program's `_shade_on_gpu[S]`. A program with no
  shader compiles none of this.
- **The device opens at the first box a kernel shades,** in about 0.2 s, and a small probe checks
  that the card calculates right. It is one `_Global` for the process, so the builds `create watch`
  loads one after another share it.
- **The CPU is always the fallback.** `_HAS_TARGET` is `False` in a program built where there is no
  card, or one that Mojo has no target for, and there are 0 devices where it runs on one. A kernel
  built for another kind of card raises. Any of these turns `FramePlanner.shades_on_gpu` off for the
  rest of the run, or until newer code takes over, and `Window.shader_backend` follows it after the
  frame.
- **A crashed card can't be opened again.** After a kernel reads a bad address, CUDA fails every
  call of the process, and opening a new `DeviceContext` ends the program. So when a kernel fails,
  the probe runs again, and if that fails too, `has_device()` is `False` for the rest of the
  process.
- **An `Array`'s bounds aren't checked in a kernel,** unless the program is built with `-D
  ASSERT=all`: Mojo leaves the check out of code for a card otherwise.
- **A filter's source is copied to the card,** into a buffer kept between calls as the output is.
  The `_Source` in the `_ShadeRect` holds an address in main memory, so `_gpu_pixel[S]` puts the
  buffer's in its place, and `Pixel.color` and `Pixel.sample` read it as they do on the CPU.
- **The host's buffers are plain `List`s.** Copying a 1080p frame into pinned memory takes 0.66 ms
  rather than 1.0, but the first pinned buffer takes about 800 ms to make, and its pixels have to be
  copied on.
- **The tint is applied on the CPU,** on the pool, since it multiplies in `Float64`. Offscreen
  canvases and the frames a capture or `color_at` replays are shaded on the CPU too.

A whole 1920x1080 frame, headless, on an RTX 2070 and 12 threads:

| Scene | On the card | On the CPU |
|---|---|---|
| A cheap shader over the background (a `sin` and a `distance` a pixel) | 3.6 ms | 7.1 ms |
| 40 circles of radius 60 filled with it | 2.1 ms | 5.3 ms |
| A cheap filter over the canvas | 9.0 ms | 14.8 ms |
| A heavy shader over the background (240 `sin` and `cos` calls a pixel) | 3.8 ms | 360 ms |
| The heavy one as a filter | 9.7 ms | 364 ms |

**A filter is a barrier.** `canvas.filter` records a `FilterPayload` with the shader as its paint
and the canvas's base matrix, so its `position` is in screen space and its `local` spans the design
area. It reads pixels drawn anywhere before it, which may lie in another tile, so `CpuReplay.replay`
draws the commands before it in full (`_draw_range`, in tiles or not), then `_filter` copies the
surface as the shader's source (a `_Source` whose `to_texel` is the command's device mapping),
shades the surface with `shade_rect`, or inside a `canvas.clip` only the clip's box (see [What can't
be seen](#what-cant-be-seen)), and writes the colours back in place of what was there: straight, or
mixed by the clip's cover inside a `canvas.clip`. Then the commands after it are drawn. `_draw`
skips a filter, so a frame drawn as windows of rows, as `test_tiled_replay.mojo` draws them, can't
hold one.

On the GPU backend, `FramePlanner.advance` stops at a filter. `GPURenderer` draws what is planned so
far and reads the frame back, and `FramePlanner._filter` shades the frame, or its clip's box, from
it with `_shaded`, on the card where a fill would be, uploads the result for this frame, and draws
it as one quad (`emit_silhouette_mask`, `MODE_TEXTURE`) with blending off, so the pixels the
stencil's clip keeps are replaced. The readback stalls the GPU until everything before it is drawn,
and the upload costs a frame's worth of pixels, so a filter costs more there than a fill. Of the 9
ms a cheap one takes at 1920x1080, 2.8 are the wait and the download, 1.0 copying the frame out of
SDL's buffer, 2.3 the kernel with its copies to the card and back, and the rest mostly the upload.
`test_gpu_shader_filter.mojo` checks it against the CPU. `pixi run benchmark gpu --scene shaders`
draws 40 shader circles and a filter at 1920x1080. Headless, such a frame takes about 11 ms on an
RTX 2070.

A shader fill's texture goes on an image slot, and binding it must not flush the batch between
emitting the fill's vertices and turning them, or they would be drawn white: `_shader_fill` frees a
slot first when the batch samples every one.

Costs (`pixi run benchmark raster`, on 6 cores and 12 threads), a cheap shader (a `sin` and a
`distance` a pixel) over the whole frame, or a filter reading a neighbour through `sample`:

| Frame | 1920×1080 | 2560×1440 |
|---|---|---|
| Shader background, one thread against tiles on 12 | 30.3 → 5.9 ms (×5.1) | 53.5 → 8.4 ms (×6.4) |
| A filter over a frame of 20 stroked circles, on the pool | +11.2 ms | |

On the CPU, each pixel costs a call of the program's `color`, a `Pixel` built for it, and a `blend`,
about 15 ns on one thread. A shader that costs more per pixel, such as raymarching, is best drawn on
a smaller offscreen canvas and scaled up.

## Curves

A `CurvesPayload` records a **chain** of cubic Béziers as control points in `points`: 3n+1 for n
curves, each ending where the next starts (`bezier_command` records a chain of one,
`bezier_chain_command` any). Each replay maps them through the command's transform (a Bézier is
affine-invariant), flattens each curve in device pixels (`FLATTEN_TOLERANCE_PX`) so it stays smooth
under any zoom, and joins the pieces into one polyline. `stroke_pieces` turns that into a strip of
quads meeting at each joint, which the CPU fills with `fill_quad` and the GPU pushes as vertices.
The quads leave no gap and don't overlap, so a translucent stroke composites once, across the joints
between curves too. Ends follow `stroke_cap` (below); a polyline whose last point is its first is a
ring instead, its closing joint turned like any other.

**Folds.** On the inside of a bend tighter than half the width, each quad's inner edge would run
backwards and overlap its neighbours: the band's inner edge is a loop that crosses itself. `_unfold`
finds where the loop starts, the first point where the edge before the bend meets the edge after it,
and moves the inner corners of every vertex in between there, so those quads become triangles fanned
from it.

**A stroke that overlaps itself is painted once.** Where two parts of a stroke overlap without such
a loop, such as where the path crosses itself or comes back on itself, its pieces overlap, and no
change to their shape can help. So each replay paints such a command's pixels once, when painting
twice would show (`strokes_over_itself`: a curve's or a dashed stroke that is translucent or doesn't
blend `NORMAL`). The CPU's antialiased replay always merges a shape's coverage before blending; the
CPU merges such a command's coverage on a grid of 1 without antialiasing too, rather than filling
its pieces straight onto the frame. The GPU draws its pieces in a batch of their own through the
stencil (`FramePlanner._once`): a sample is painted only if it isn't marked yet, and marks it. Under
a clip the mark is the stencil's top bit, cleared after each stroke. Without one, each stroke marks
with a value of its own, from 1 to 255, so the marks need clearing only when the values run out,
rather than a clear of the whole stencil for every stroke. An opaque `NORMAL` stroke painted twice
looks the same, so it batches with everything else.

**Joins.** At each joint the neighbouring quads meet on the inside of the turn in the one point
where their edges cross, and the outside is turned by `stroke_join` through `join_corner`
(`_join.mojo`): a mitre is one point both quads share, and a round or bevelled join a convex polygon
from the inside point round from one quad's outer corner to the other's, so it shares both edges
exactly. A mitre longer than `_MITER_LIMIT` half-widths (twice the width, so a corner sharper than
about 29°) is bevelled, as SVG's default limit does; HTML canvas and Java2D default to 10, about
11.5°. A turn so slight that the join would lie within `FLATTEN_TOLERANCE_PX` of the mitre's point
is mitred, so a flattened curve adds no pieces at its many points and only a cusp shows the join. At
a turn so sharp that the inside crossing lies more than `_MITER_LIMIT` half-widths from the joint,
both quads end square on their own segment's edges instead, and the join piece starts from the joint
itself. They overlap on the inside of the turn, and `stroke_pieces` builds a joint the same way
wherever the folds would otherwise leave a quad crossing itself, so every quad is convex. The
polygon tiler's offsets and a dash's middle line turn their corners through the same function, so
every kind agrees.

`stroke_pieces(points, width, cap, join, x_axis)` returns the strip as `quads` plus convex
`polygons`, the caps and the joins. `SQUARE` pushes both end points out by half the width along the
end tangent, so it is quads only. `ROUND` adds a half disc per open end whose first and last
vertices are exactly the end quad's corners, so the shared edge composites once: the CPU fills it
with `fill_convex` (edges walked as `fill_quad` walks them), the GPU fans it. A ring gets no caps. A
zero-length path gives one disc (`ROUND`), one square lined up with the local x axis (`SQUARE`) or
nothing. A `LinePayload` strokes through the same function, a two-point path, so lines and curves
cap alike.

`canvas.spline` converts its `Spline` (Catmull-Rom) to Béziers **at record time, in local space**,
and records one chain. The conversion is exact, and doing it before the transform matters: the
centripetal knot spacing depends on distances, which a non-uniform scale would change, so a spline
converted after it would change shape rather than just stretch. Separate commands per curve would
meet on their ends (flat, or overlapping round caps) and double-blend a translucent joint; one chain
doesn't.

## Dashes

A dashed stroke (`paint._stroke_dashed()`: a visible stroke whose `stroke_dash` isn't solid) is
lowered on **every** kind, so `is_lowered` is true for a dashed rectangle or circle too, and both
replays test it before their analytic rect and circle paths. `shape_pieces` hands it to
`_dashed_pieces`: the fill the solid stroke would leave (a lowered kind's own tiler with its stroke
dropped, or a rectangle's or circle's outline eroded by the thickness, one convex polygon) plus
`dashed_stroke`'s dashes as the stroke.

`dashed_stroke` finds the stroke's **middle** in device space: a line's or curve's path, or a
region's outline moved in by half the thickness. `dash_path` then walks the pattern along it,
stroking each dash with `stroke_pieces`, so a dash's ends take `stroke_cap` and a dash round a
corner is one strip, turned by `stroke_join`. A rectangle's, circle's, and triangle's middle comes
from their own numbers, so rounding stays exact (a round-joined or bevelled grow has already made a
sharp one rounded, or a polygon). A sector's and a polygon's is their outline with every edge moved
in (`_inset`), less their `grow`, so an alignment's or a shadow's spread moves it back out; where
the moved edges part, `join_corner` turns the corner, so a dash's outer edge follows the solid
stroke's. Beside a sharp corner, an edge shorter than the inset would fold, so `_inset` drops the
smoother vertex of any edge that runs backwards. Known limitation: a rounded polygon whose fillets
are tighter than half the stroke is only approximately inset.

**Only the dashes that can be seen are cut.** `shape_pieces` takes the box of pixels its pieces are
drawn on (`within`), and a dash that can't reach it is not stroked. On a segment out of sight,
`_dash_path` jumps a whole number of the pattern's periods at a time, which leaves it at the same
place in the pattern, so a line far longer than the frame costs little more than the part on it.

**A preset becomes lengths at record time** (`StrokeDash._resolved`, from `Style._paint`), scaled by
the style's thickness, and `DOTTED` sets the cap to `ROUND` there. So a shadow, whose ring thickens
the stroke by the spread, keeps the shape's pattern. Lengths reach device pixels by `pixel_scale`,
as the thickness does. A cut that falls on a vertex snaps to it (`_SNAP_PX`): a point a rounding
error away would leave a segment of no direction for the next joint to mitre. A period under a
device pixel, or more than `_MAX_DASHES` dashes, draws the path solid.

**A resolved preset fits the path** (`_fit`, set by `_resolved`; a constructor's lengths never are).
`dash_path` measures the path, and `_fitted` changes only the gap, by at most half a period shared
among the gaps: a whole number of periods round a closed path, with the pattern started half a dash
early so a dash is centred on the start, or a dash at each end of an open one. A fitted gap that
isn't positive draws the path solid. On a closed path, a dash that is on at the start is held back
and joined to the last one when the walk comes round, so a dash across the seam is one strip,
mitred, rather than two capped ends meeting.

**Shadows** decide on the shadow command, not the shape: a stroke-only shadow keeps the dashes and
is lowered and masked (`blurs_analytically` is false for a dashed stroke), while a filled shape's
shadow is its solid silhouette, which still blurs analytically.

## Sectors

A `SectorPayload` (`center`, `r`, `start_angle`, `sweep_angle`, and a `grow`) is tiled at replay by
`sector_quads` into convex device quads. Both backends draw the same quads, so they agree the way
curves do: the CPU fills them with `fill_quad`, whose half-open rule composites shared edges once,
and the GPU pushes them as vertices. The tiling walks the sweep in thin wedges about the tip, and
along each ray the sector is one stretch from the tip: fill in the middle, stroke either side. The
stroke is an inset ring, as a circle's is: the fill is the sector eroded by the stroke thickness
(alignment grows the sector first; see Strokes). The quads are built in local space and mapped per
corner, so a non-uniform transform gives an elliptical sector.

`grow` is 0 for a render call. A shadow adds its spread, and the tiling first grows (or shrinks) the
sector by exactly that, round the tip and the arc's ends and into the missing wedge. It doesn't lean
on a corner radius, since a `SectorPayload` has none. The walk turns every corner round, so under a
mitred or bevelled join, wherever a corner turns (any corner of a grown sector, or the notch of one
wider than a half turn, shrunk or stroked), `sector_quads` tiles the polygon through the sector's
outline instead (`_as_polygon`), whose offsets take the join. A stroke-only sector's shadow ring is
the grown sector's stroke band, thickened by twice the spread.

A **rounded** sector never reaches `sector_quads`: its `shape_command` records it as a
`PolygonPayload` through its outline (`rounded_sector_vertices`, each curve flattened as finely as a
circle of its radius is drawn), via `rounded_sector_command`, which keeps the sector's circle in its
`gradient_box` so `_fill_box` spans the circle as for a sharp sector.

`canvas.arc` needs none of this: it records a `CurvesPayload` chain.

## Polygons

A `PolygonPayload` (`vertices`, a `grow`, and `loop_ends` and `even_odd` for a region of several
loops and its fill rule) is tiled at replay by `polygon_quads` into the same kind of shared convex
device quads as a sector, in local space and mapped per corner. A dashed stroke dashes each loop on
its own, a hole's middle moved away from the hole. A line with nothing inside on either side, such
as a flat polygon or a spike, is dashed along both sides, or once along the line itself when the
stroke is centred on it, where dashes there and back would fill each other's gaps.

**The sweep.** The polygon is cut into **horizontal slabs**: every y where an edge ends or two edges
cross, so within a slab no edges cross, the edges sort by x, and a walk from the left keeps a
winding count per *layer*. The slabs come from a sweep upwards: each runs to the next edge's start
or end, cut down to the lowest crossing between neighbours in its middle's order until none cross.
Only neighbours need searching, because any crossing inside a slab flips some neighbouring pair.
Each stretch between neighbouring edges is classified fill, stroke, or nothing (`_Rule.classify`),
and runs of one class merge.

**Tiles.** A run between the same two edges, slab after slab, is one trapezoid, so a polygon costs
quads for its corners and crossings rather than for every edge level with one. `_Tiles` carries the
open ones up through the slabs, finding each again by its left edge. Every x is taken from the
edge's lower end, so quads that share a side compute the same corners on it, and they must share
*all* of them: a side with a corner on one quad and none on its neighbour could leave a gap or paint
a pixel twice, since the GPU rounds each vertex. So where a tile beside another begins or ends
partway up the side they share, the other gets a corner there too (`_share`), and is cut into a quad
per step up its sides (`_Tiles._emit`). Where one side has fewer corners, the steps left are
triangles to a single point of it. That point is at the tile's wider end, because a tile often
narrows to a point on one of its own sides, and triangles to there would have no width but for
rounding.

**Which way it is swept.** An area chart is wide in edges and short in rows: a slab across y meets
nearly every one of them. `_is_wide` compares how many edges a slab meets on average each way, and
where it is far fewer across x, the sweep swaps the axes. Otherwise it goes up y, since quads with
long rows fill faster.

**The rim, the seams, and bare lines.** `_pieces`, in the geometry package, cuts the edges at every
crossing into the **rim** (outside along one side), the **seams** (inside on both), and **bare**
lines, which a loop runs along there and back with the outside on both sides, as along a spike, out
of the shape or into a hole. Three things keep the pieces' ends meeting exactly, so that the rim
always closes:

- A crossing is found along the lower-indexed of its two edges, so both are cut at the same point.
- Cuts within rounding of each other or of a corner are made the same point (`_join_cuts`), since
  where three edges meet in one place, each two of them give a point of their own.
- An edge within rounding of another runs along it. A shape's outlines often share an edge, and
  turning the shape moves its two copies apart by a rounding error.

Where two loops that each enclose something cancel out along a shared edge, there is no piece, so no
stroke crosses the open mouth of a U made from two rectangles.

**The layers.** Layer 0 is the polygon, read by its fill rule. The outer edge (offset by `grow`) and
the inner one (`grow - t`) are each a layer when the offset isn't zero, and the last is the seams'
band: a rectangle along each seam and a polygonised disc at each end, of radius `t/2`. Fill is the
inner offset off the seams, stroke the rest of the outer offset, so a seam is stroked centred and as
thick as the rim. `grow` is 0 for a render call and the spread for a shadow; a stroke-only shadow's
thickness `t + 2·spread` grows the seams' band by the spread too, so the ring is the stroke grown.

**Offsets.** `_add_offset` writes the outline of a polygon moved out or in by `d`, and a point is
inside the offset polygon exactly where that outline winds round it more than zero times. The
outline may cross itself, fold, or run backwards, and none of that has to be found or repaired. This
is why it holds:

- The offset polygon is the polygon with a **strip** `d` wide along each piece of the rim, and a
  **wedge** at each corner where the moved pieces part, added to it or taken from it. A wedge is
  closed by the stroke join (`join_corner`), so every offset, the stroke's inner edge, an alignment,
  and a spread, turns its corners as the stroke does.
- The rim winds once round the inside. Each strip and wedge is a loop of its own, wound so that a
  point in it counts one more when moving out, and one less when moving in. The outline is all of
  them added together, with the sides that two share left out, since those cancel.
- So the count is above zero in the polygon and all its strips, or in the polygon but for them.

Where two moved pieces meet rather than part, both strips are cut along the line from the corner to
where they meet, and share that side. The part a strip loses is nearer to the other piece, so it is
in the other strip, provided the other piece is long enough to reach there. If it isn't, the strip
stays whole and the outline goes back to the corner. How long is long enough (`_reach`) depends on
the join. What is cut off past the other piece's end is nearer to that end, so a round or mitred
wedge further along holds it, and the other piece need only reach to where the two meet. A bevelled
wedge may not hold it, so once any corner is bevelled, the other piece has to reach along all that
is cut off. That leaves more strips whole, so a curve tighter than the offset takes longer to tile
in a polygon with a bevelled corner: up to about four times as long. Where the lines at a piece's
two ends cross before reaching `d`, the strip is a triangle and its moved piece vanishes: along an
inside curve tighter than the offset, the outline is then a few short steps rather than many long
ones that all cross.

Which piece follows which round a corner is told by what lies between them, so where a polygon
touches itself at a point, each empty wedge and each filled one gets a corner of its own (`_Rim`). A
polygon of one loop that doesn't meet itself is its own rim (`_simple_rim`), and its edges needn't
be cut, which is most polygons and saves most of the time. Edges within rounding of each other count
as meeting there too, so that a loop that runs along itself is cut however it is turned.

The time goes on the slabs times the edges spanning each. Cutting the edges reads, for every edge,
only the ones near it, sorted into bands across y by `_Bands`, so a polygon of many short edges
costs about linear time there rather than quadratic.

Tiling alone (`polygon_quads`, on a Ryzen 5 2600X), stroked:

| Polygon | Time | Quads |
|---|---|---|
| A 5-tip star | 12 µs | 45 |
| A 40-tip star | 0.25 ms | 430 |
| A pentagram, most of it cutting its edges | 0.11 ms | 110 |
| A circle of 256 points | 0.19 ms | 1000 |
| A jagged area chart of 1000 points | 2.7 ms | 3800 |
| A scribble of 50 points, crossing itself everywhere | 15 ms | 4100 |

A **rounded** polygon (`Polygon.corner_radius`) is flattened by its `shape_command` when recorded,
through `rounded_vertices`, each fillet as finely as a circle of that radius is drawn at the current
transform, so every replay, shadow, and clip sees an ordinary polygon. Its fillets add vertices and
so slabs.

A free-form **shape** (`Shape`) is flattened by its `shape_command` when recorded too: each curved
segment within `FLATTEN_TOLERANCE_PX` at the current transform, each outline one loop of the
`PolygonPayload`, and the shape's `fill_rule` its rule. Its gradient spans the shape's exact bounds.
Its stroke, dashes, shadows, and clip are a polygon's of several loops. An open `Path` never reaches
`shape_command`: `draw_geometry` hands it to `_curves` as its Béziers, so the curve stroker draws
it, caps and dashes included, as it draws a `Spline`. Stroked, tiling a blob of 100 curves (806
edges) takes ~7.5 ms, nearly all of it the sweep, and filled only, ~0.3 ms.

**A curved shape's command keeps the shape.** A polygon flattened for one size shows its corners
when it is enlarged, so `shape_command` keeps the ellipse, capsule, rounded sector or polygon, or
`Shape` in `PolygonPayload.outline`, in a clip's region too, and `flatten_again` flattens it for
another device matrix. Two places draw a frame at another size than it was recorded for:
- **A capture or a read.** `Backend.replay` flattens copies of the commands and clips when its `pre`
  changes the scale, as for `save_image(pixel_scale=8)`, a recording, or `color_at` in a window
  larger than the design. So what they give doesn't depend on the window's size. A frame's present
  has no `pre`, and draws the polygons as they were recorded.
- **A still picture.** `_StillPicture.record` flattens each shape for the window's new mapping. It
  also gives a gradient, image, or shader background, and a filter, the new screen's size.
  `keep_images` keeps the images it draws and those it only fills with from expiring.

Keeping the shape costs under 1% of a frame of 2000 ellipses, and flattening them again about 1.7
ms.

An **ellipse** has no command of its own: its `shape_command` records a `PolygonPayload` through
`Ellipse._vertices`, as many as `circle_segments` gives its larger radius at the current transform,
rounded up to a multiple of four so a vertex lands on each end of both axes and `_fill_box` (the
vertices' bounds) is the ellipse's. Its stroke, alignment, shadows, and clip are a polygon's, so it
is as thick all round, which a ring between two concentric ellipses is not. A flat one records the
zero-size `RectPayload` it is. A turned one records the upright ellipse at the origin under its
translation and rotation, composed onto the current transform, as a turned rectangle does, so its
`_fill_box`, gradient box, and stroke turn with it rather than spanning its axis-aligned `bounds()`.
Stroked, at `MEDIUM` on the CPU, 2000 small ellipses cost ~3x as much as the same number of circles
(~93 against ~33 ms), and 20 of radius 200 by 100 cost ~5x (~44 against ~9 ms). Filled only, they
cost the same as circles. A dedicated kind with its inset ring tiled like `triangle_pieces` would
close that, at the cost of every replay, shadow, and clip path learning it.

A **capsule** is recorded the same way, through `Capsule._vertices`: each half circle in half the
`circle_segments` of `radius`. Its chords fall short of its bounds, so it records through
`framed_polygon_command`, which sets `gradient_box` as a rounded sector does and `_fill_box` spans
the capsule's true bounds. A zero `radius` records a polygon of no vertices, which draws nothing.
Stroked, 2000 small capsules cost ~2.3x as much as the same number of circles (~80 against ~34 ms);
filled only, the same as circles.

## Clips

`canvas.clip(shape, invert)` records no command. It draws the `Region` into a `RegionCapture`, a
geometry target that keeps the region's `shape_command` in `clip_style()` instead of recording it,
so a clip and a fill of a shape are built by the same code. `_ClipGuard` calls
`CommandBuffer.push_clip`, which appends a `_Clip` to `CommandBuffer.clips` and makes it current
(`CommandBuffer.clip`). The clip holds the region as an ordinary `RenderCommand` in `clip_style()`
(an opaque white fill and nothing else), its parent and `invert`.
`CommandBuffer.record`/`record_clear` stamp the current id on every command (`RenderCommand.clip`, 0
for none), so no command builder knows about clips. The guard restores the previous id; `clips`
resets with the command buffer. A clipped clear never replaces the clear before it.

Each replay rasterises the region **with the code that draws that shape**, so a clip and a fill of
the same shape cover the same pixels:
- **CPU:** before any command, `CpuReplay._clip_rows` replays each region through `_one` onto a
  *recording* surface (`Surface._recording_into`) `grid` times finer, as `_shape` antialiases a
  shape. There `fill_span` appends `(row, lo, hi, key)` and writes nothing; `key` names the run's
  paint, which a clip ignores. `_ClipRows` merges those per sub-row, then counts each pixel's
  covered samples into runs of constant `cover` (0–255, rounded like `_mixed`, so a clip edge
  matches a fill of the same shape exactly), complements them for `invert` (`255 − cover`), and
  intersects with the parent's (covers multiply). A clipped command's surface carries its rows
  (`Surface._with_clip`). `fill_span`, `blend`, and `fill_all` cut to them and scale a partly kept
  run's alpha by its cover (`_kept`), and nothing else writes pixels, so no rasteriser knows about
  clips. With antialiasing off the grid is 1 and every cover is 255.
  - The clipped paths are out of line (`_fill_span_clipped`, `_shade_span_clipped`,
    `_blend_clipped`). Keep them there: a recursive or larger `fill_span` stops inlining and cost
    circles ~40%.
  - `blit_image`, `blit_alpha`, and their mapped versions walk the runs the clip keeps of each row
    (`_row_runs`), and composite a run four pixels at a time through `_composite_lanes`, as
    `fill_span` does, its alpha scaled by the run's cover. Testing the clip at each pixel instead
    made a clipped image several times slower to draw than an unclipped one.
  - Only the rows of the clip's box are replayed, and a clip that keeps nothing replays none.
  - The rows live in a local `List` that the surfaces point into untracked (`MutUntrackedOrigin`),
    built in full before the first command so it never reallocates under them.
- **GPU:** the stencil buffer. When `c.clip` differs from what the stencil holds,
  `FramePlanner._apply_clip` clears the stencil and draws the chain outermost first through `_one`
  with colour writes off. Every clear of the stencil within a frame is a quad over the box its
  writes since the last clear cover (`stencil_box`, grown by each batch drawn into it), rather than
  the whole frame. What each batch does with the stencil is a `StencilUse` (`_frame_plan.mojo`),
  which `_stencil` (`_gpu_renderer.mojo`) turns into a pipeline's settings. Level `d` increments the
  pixels at `d − 1` that its region covers. An inverted level increments everything at `d − 1` in
  its box, then decrements its region. Draws then test `EQUAL` to the depth. A render pass clears
  the whole frame, so a clipped opaque clear is a quad. The frame's target has 8 stencil bits. Under
  multisampling the stencil is per sample, so a GPU clip's edge is antialiased like a shape's, as
  the CPU's is by coverage. The levels use the stencil's low 7 bits: its top bit marks what a stroke
  that overlaps itself has painted (see Curves).
- Cost: on the GPU, a clip change is a flush plus one draw per level of its chain. On the CPU, each
  clip is one rasterisation of its region per frame (per capture too), plus an index lookup per
  span.

`test_clip.mojo` asserts samples on both backends and compares frames only where the CPU frame is
flat (a pixel and its eight neighbours one colour), with an allowance for shapes' own edges: a
rotated edge differs between the two rasterisers, as it does for a plain rotated rectangle, and a
GPU clip's rim is multisampled.

## Antialiasing

**GPU:** `GPURenderer.render(..., antialiasing)` draws into a `_Target` of its own: a colour texture
of one sample a pixel, a stencil, and, with antialiasing on, a multisampled texture that is drawn
into and resolved into the first as the last render pass ends. Every read, and the copy to the
window (`present`), use the resolved one. The target outlives the frame, so with the autoclear off a
frame starts from the last one's pixels; the multisampled texture keeps its samples for that too.
The target is made again, transparent, when the frame's size or the antialiasing changes
(`_fit_target`). So on the GPU, changing the antialiasing level loses the kept pixels, which the CPU
keeps.

A graphics card needn't have every sample count: Mesa's CPU driver has no count of 2. A level gets
the fewest samples the card has that are at least what it asks for, or else the most there are.
While the card has no room for the target, it gets the next fewer, down to one, so a window that
grows doesn't end the run. Pipelines are made for one sample count, so each level has its own.

**CPU:** `Backend.antialiasing` (an `Antialiasing`, seeded by the run loops and set by
`canvas.set_antialiasing`) applies to the CPU replay of the shape kinds (rect, circle, line, Bézier,
sector, polygon, triangle), through `CpuReplay._shape`. Clear, text, images, letterbox, and blurred
shadows are untouched; a hard shadow is a shape command, so it is antialiased like one. An inset
shadow is mixed into the shape's paint, so the grid antialiases it with the shape (see Shadows); a
silhouette rasterised from pieces is drawn on the grid by `pieces_mask`. The GPU's multisampling
doesn't reach a texture's contents, so `FramePlanner` builds its masks and layers on the CPU's grid
for the same level. An image that isn't upright has its edge antialiased on the same grid inside
`blit_image_mapped` (see Images).

- **Record at `grid`×.** `_shape` replays the command through the kind's own rasteriser
  (`_shape_pixels`) onto a recording surface `grid` times wider and taller, with
  `Transform(scale=grid)` in front of the device transform and `scale × grid` as the fallback pixel
  scale. So every rasteriser samples at sample centres instead of pixel centres, stroke thickness
  and curve flattening refine with it, and no rasteriser knows. A stroke thinner than a pixel of the
  frame is widened to one first (`widened_hairline`), since `stroke_thickness_px` would otherwise
  keep it only to a pixel of the grid. Each run is `(row, lo, hi, key)`, the key `_color_key(color)`
  or `GRADIENT_KEY`, so fill and stroke stay apart.
- **Composite once** (`composite_coverage`): runs are bucketed by pixel row; each adds its coverage
  changes (partial samples at either end, `grid` between) to a difference array per paint and notes
  the columns it touches. The sorted touched columns split the row into stretches of constant
  coverage: full ones go to `fill_span` as one run, partial ones mix their paints premultiplied by
  sample share and blend once. So fill and stroke crossing one pixel leave no seam, and a
  translucent shape stays one layer deep. A gradient's partial stretch samples per pixel.
- **Clip regions** take the same grid, recorded by `_clip_rows` itself (see Clips); `_shape` passes
  a recording surface straight to `_shape_pixels`.
- Hot loops index through pointers into `CoverageScratch` buffers kept between replays in a
  `_Scratch`, the working memory of one drawing thread: checked `List` access cost as much as the
  compositing did.

Cost (`pixi run benchmark raster`, 1920×1080, on one thread): 2000 small alpha circles ~4.9 ms off,
~17.6 ms `MEDIUM`; 20 stroked circles of radius 133 ~2.2 / 8.4 ms. Small shapes are nearly all edge,
so they pay most. Drawn in tiles on 12 threads (see [Tiles and threads](#tiles-and-threads)), the
same frames take ~2.1 / 6.3 ms and ~0.6 / 2.2 ms. These are the CPU's costs: the GPU's multisampling
costs it little.

## Reads

`canvas.color_at` and `canvas.snapshot` go through `Backend.read(width, height, scale, to_target,
seeded)`, antialiased as the frame is. It replays the commands recorded so far onto a
`MemorySurface`, skipping the letterbox, with `pre = to_target @ screen_inv`. `to_target` maps
screen space to the read's pixels; `screen_inv` is the window-pixel-to-screen mapping that
`Canvas.__init__` hands over through `begin_frame`. Like `present`, it moves the command buffer out
and back. Pixels whose centre is off the screen are made transparent afterwards, since a clear fills
the whole target.
- `read_frame` caches the full-screen read at design size in `frame_read`: `frame_w` x `frame_h`,
  the screen extent (`screen_w`, a `Float64`) rounded to whole units and centred on the screen, so
  `color_at` shares its grid. It stays current while `recorded` (bumped by every `record` and
  `record_clear`) is unchanged, and resets at present. `color_at` and a full-screen scale-1
  `snapshot` share it.
- `seeded` (autoclear off): the read starts from the window's last frame, which the loop lends
  (`_window_frame`, see [Captures](#captures)), sampled through `_seed` as `Image.resize` samples.
  That frame has the letterbox bars painted in, and their edges are rounded to whole pixels, so
  `_seed_from_window` keeps the samples to the pixels inside them (`Viewport.content`, which the
  bars are drawn from too). Only a screenshot, which has the bars, samples them. A frame that reads
  nothing pays nothing for it, on either backend.

**Offscreen canvas.** `Canvas(width, height, …)` builds its own CPU `Backend` with `target`, a
`MemorySurface` of `width*scale` × `height*scale`, set; `_offscreen()` is whether it is. It never
presents: `color_at`, `snapshot`, `save_image`, and `save_screenshot` call `bake(scale)`, which
replays the pending commands onto `target` (letterbox skipped), drops them and runs `expire_images`;
baking is its `present`. Reads then come from `target`: `_read_offscreen` copies it for the whole
canvas at its own density and otherwise resamples through `_seed`, which averages pixels where the
read has fewer, follows the style's `image_scaling` where it has more, and takes the source's
screen-to-pixel mapping (`_base` here, the inverse of `screen_inv` for the window's frame). `bake`
and `discard` (`canvas.clear`) clear `clips` only when no clip is open: a command recorded inside an
open `canvas.clip` names its level by index, which must stay valid. `autoclear` stays off on an
offscreen canvas: `set_autoclear` would insert a clear, which the next bake would paint in.

**The image cache** (`Resources.images`, `_resources.mojo`, beside the `TextRenderer`: what every
replay reads besides the commands) holds one entry per image, keyed by a backend id; `interned_ids`
maps `Image._id` to it. An image never changes, so `intern_image(source, pixels, …)` reuses the
entry whenever the identity matches. The entry holds the image's own `ArcPointer[List[UInt8]]`, not
a copy: interning costs no pixel copy, and the share keeps the pixels alive for a command replayed
after the `Image` is gone. `expire_images`, after each present (or offscreen bake), drops an entry
the frame didn't use once the cache's share is the only one left, since the program has then dropped
the image and can't draw it again. It drops one the program still holds after `IMAGE_KEEP_FRAMES`
frames without use. It returns their ids, which `present_gpu` passes to `GPURenderer.forget_images`
to delete their textures.

## Captures

A save is written when it is called, holding the frame drawn so far, as a read is; a recording lasts
across frames and is captured as each frame is presented. Both replay on the CPU under **both**
backends, since the glyph cache and the images live on `Backend`, not `GPURenderer`, so a GPU frame
needs no readback while the autoclear is on, and both backends capture the same pixels.
- `canvas.save_image(path, scale, transparent)`: what the program drew so far: design size ×
  `scale`, no letterbox. `Backend.capture` replays the commands recorded up to the call onto a
  buffer of the capture's size (`skip_clear` when transparent), and the canvas writes it there, so a
  failure to write raises from the call. Reproducible across machines.
- `canvas.save_screenshot(path)`: what the window shows so far: the frame's pixel size, through the
  frame's own mapping, with the bars. The letterbox is only recorded once `update` returns, so
  `capture` appends the bars the canvas builds (`Canvas._letterbox`) in the window's letterbox
  colour as the frame began (`_PersistentCanvasState.letterbox_color`, set by `App._new_canvas`).
- **With the autoclear off**, an opaque save starts from the last presented frame, as the frame
  does. The loops lend the `Backend` the window's last frame for the length of `step`
  (`lend_window`, the CPU window's or headless buffer's pixels; `lend_renderer`, the GPU renderer,
  whose frame target holds it), and `capture` samples it through `_seed`, as a read does. The GPU
  frame is read back only when a read or a save needs it, once a frame (`_WindowFrame.read_back`),
  and only while `GPURenderer.keeps_frame` says the frame being drawn starts from it. A present or
  `_keep_last_frame` takes the lend back. The lend is untracked, so nothing may read it once the
  frame is over.
- `canvas.start_recording(path, …)`: a `_Recording` on `Captures` that lasts across frames. Both
  presents service it through `Backend._record_frame`, by the CPU replay. `Captures.frame_due` says
  whether this frame's slot is due, the backend replays the frame onto the recording's own pixels
  (`_Recording.canvas`), and `Captures.add_frame` hands a copy of them to the recording's
  `GifRecorder`.
  - **A failure to write while presenting** can't reach the program, so `_record_frame` catches it:
    `Captures.fail` ends the recording, `GifWriter.discard` deletes the `.partial` file, and the
    message waits in `Captures.failure`. The next `start_recording`, `stop_recording`, or
    `cancel_recording` raises it first (`raise_failure`, in their entry points), and every loop
    raises one still waiting once the run ends. Every way a recording finishes goes through
    `GifRecorder.finish`, which discards the file on a failure before raising it.
  - **With the autoclear on**, a due frame is replayed onto those pixels cleared. **With it off**
    (`CommandBuffer.autoclear`), every frame is replayed onto them, due or not, so they hold what
    the screen holds. A change of the window's pixel size or of the GPU's sample count starts the
    screen over, and zeroes them too. The first frame with the autoclear off isn't replayed, since
    what earlier frames left has no commands to replay. It is sampled through `_seed` from the
    window's finished frame instead: a copy of the CPU surface, or one `GPURenderer.read_frame`,
    asked for only when `_needs_seed`.
  - **A `transparent` recording** replays with `skip_clear`, as a transparent `save_image` does. It
    is never seeded, since the window has the background in it. It writes each frame with a
    transparent index and `DISPOSE_BACKGROUND`, so each frame replaces the last.
  - **An opaque recording** keeps the last frame it added (`_Stream.previous`). It writes each later
    frame as the rectangle whose colours changed (`GifEncoder.encode_changes`), drawn over the last
    with `DISPOSE_KEEP`, with the unchanged pixels in it transparent. An unchanged frame writes
    nothing, so the delay of the frame waiting to be written runs on. A pixel that didn't change
    keeps the colour an earlier palette gave it.
  - **Frames are encoded and written on a thread of the recording's own** (`_gif_recorder.mojo`), so
    the program pays for the replay and a copy of the pixels. Up to three frames wait in its queue;
    past that `GifRecorder.add` waits, so no frame is dropped and the file is the same on every
    machine. `finish` waits for the frames left and `cancel` drops them, and both join the thread. A
    write that fails ends the thread, and the next `add`, `finish`, or `cancel` raises it, so a
    recording can stop a few frames after the failure. With one thread to use (`thread_count()`), or
    when none can be started, `add` encodes the frame itself.
  - **`GifEncoder` is written for speed**, since it runs while the program does. It keeps its tables
    and buffers from frame to frame. `_DitherRows` dithers four rows side by side, and `_CodeTable`
    finds a long run of one index at once instead of an index at a time. Neither changes a byte of
    the GIF: `lib/tests/drawing/test_gif.mojo` checks the first against dithering a pixel at a time.
  - The recording keeps the capture's own base matrix and composes it with each frame's
    `screen_inv`, so a resize mid-recording is undone like any frame's.
  - **Timing:** `first_step` and `step` set `Captures.clock` from `app.time.elapsed`, since render
    never sees `App`. The clock is cut into `1/fps` slots from the first present, and a frame is
    captured in each slot it enters. A captured frame waits in `pending` until the next one says how
    many slots it covered, since a GIF frame's delay precedes its pixels. Delays are differences of
    rounded slot times (`_centiseconds`), so they never drift. One past the 16 bits a GIF holds is
    split by `write_frame`, which writes the frame again for the rest.
  - Every loop calls `finish_recording` after its last frame. `GifWriter` (`_gif.mojo`) streams the
    file to a temporary file of its own beside `path` (`_partial_file`, as the other savers do), and
    at `finish` renames it into place (`_move_partial`). It doesn't wait for the disk to hold the
    file, as they do, since that could hold up the frame the recording ends in. `cancel_recording`
    deletes the temporary file instead.

See [lib/examples/capture/main.mojo](../../../examples/capture/main.mojo).

## Saving an SVG

`canvas.save_svg` writes the frame's commands as elements, through `frame_svg` (`_svg_writer.mojo`).
It is a third replay beside the CPU's and the GPU's, but one that rasterises nothing: it reads each
command's own geometry, so it works from the exact curves rather than the pieces a rasteriser cuts
them into (`_region_outlines`), and doesn't depend on the window's size.

**What SVG can't draw is replayed instead**, so no frame loses anything:

- **`_draws_as_vectors` decides for each command.** One it refuses is left waiting (`_wait`), and
  the commands waiting are replayed together by `Backend.replay` onto a transparent surface, two
  pixels to the unit, cropped to what they cover, and embedded in their place (`_embed`). It must
  refuse whatever the elements wouldn't match, so when a style gains a feature, refuse it there
  first and write it as elements afterwards.
- **`_reads_below` finds what is drawn from the pixels under it**: a filter, `ADD`, `SUBTRACT`, and
  a `MULTIPLY` or `SCREEN` that no element matches. The last of these and everything before it
  become one image, and the commands after it are written as elements.

**A command's elements are placed by `_Placing`.** Under an even, unturned scale the coordinates are
written in the document's units. Under any other transform they stay local, with a `transform` on
the element, so that a stroke stretches with its shape as Create's does. A line, a curve, and a dash
are stroked in pixels whatever the transform, so they are always mapped first.

**A stroke lies inside its shape's edge by default, where SVG centres it.** A rectangle's or a
circle's becomes a centred stroke on a smaller one (`_BoxStroke`). Any other shape gets a stroke
twice as thick, clipped to its inside or masked to its outside. A stroke that runs through a shape's
inside (`_has_one_inside`) has no such form, and is embedded.

**A stroke is at least a unit thick** (`_thicken_hairline`), as `stroke_thickness_px` keeps a
frame's to a pixel, so a drawing under a small scale keeps its lines.

**Text in a bitmap font is embedded** (`_is_outlined`), since it has no outlines to write. Its
glyphs have the same pixels at any scale, so its image has one pixel to the unit.

**Definitions are written once.** `_define` keeps each gradient, clip, mask, pattern, and blur by
its text, and an equal one gets the same `url(…)`. An image is kept by its backend id and tint.

**A clip is a group.** Each level of `canvas.clip` opens a `<g clip-path>` in its parent's
(`_enter`), rather than a clip path clipped by another, which librsvg doesn't draw. `MULTIPLY` and
`SCREEN` are `mix-blend-mode`, and a clipped group is blended as a whole, so a blended command under
a clip gets groups of its own.

## Text

A `TextPayload` carries its string and its `TextStyle`, which carries the face (`style[].font`,
`None` for the packaged default): the `Font`'s `ArcPointer` keeps the face open until replay, so
nothing is interned. Faces live in `create.text`; `TextRenderer` lays out and caches.
- **One layout, two backends:** `layout` returns `PlacedGlyph`s (cache key and device position); the
  CPU blits each mask, the GPU packs it into the atlas. Neither re-derives a pen position.
- **Turned text:** under a transform that isn't `text_upright` (rotation, shear, mirror, a
  non-uniform scale), `layout` runs around the origin at `pixel_scale` (√|det|, so a zoomed, turned
  string is rasterised at the density it lands at) and each glyph's rect is mapped through
  `glyph_transform`. The CPU reads the mask bilinearly (`blit_alpha_mapped`, zero outside, so the
  edge needs no antialiasing of its own); the GPU draws the four mapped corners, grown half a texel
  into the atlas gutter to match the CPU's reach. Every glyph has a blank texel all round it, and
  the first shelf starts at `_FIRST_SHELF_Y` to keep the white texel's row out of reach. A text
  shadow's blur is quantised at `pixel_scale` too, on both backends.
- **Quarter-pixel placement:** `layout` rounds its anchor to the nearest `1 / _SUBPIXELS` of a pixel
  (`_subpixel_offset`, floored so negative positions step alike), lays out from the whole pixel, and
  rasterises every glyph moved by the fraction (`FT_Set_Transform`'s delta, set for the one load).
  So text moving less than a pixel a frame glides, and rows of text keep their spacing at a pixel
  scale that makes it fractional. An offset moves no advance, so it changes no line.
- **The glyph cache** (`_glyphs`) is keyed by one `Int`: codepoint 21 bits, size 12, weight 10, blur
  9, font slot 7, subpixel offset 4 (2 bits for x, 2 for y). Size, weight, and blur are clamped into
  theirs (`_MAX_SIZE` 4095 px, `_MAX_WEIGHT`, `_MAX_BLUR` 511 px) where they enter. A slot is handed
  to each face on first sight (`_slot`, by `Font._id`); the renderer holds the face while its slot
  is live.
- **Italic is a face, not a key bit:** `_face(style)` swaps in `Font._italic()`, the same font
  drawing its italic `_Face` under an id of its own, so it takes a slot like any other font and the
  key has no italic field. The italic `_Face` is opened on first use and shared by every copy
  (`_FontFaces` in `create.text`).
- **Never stale by switching:** a key names its face, so switching fonts keeps every face's masks
  and the GPU atlas. Only running out of `_FONT_SLOTS` (128) starts over: glyphs and slots are
  cleared and `atlas_generation` is bumped, which the atlas watches. The GPU atlas starts over too
  when a glyph no longer fits (`FramePlanner._pack`): it ends the segment, which still reads the old
  glyphs, blanks every texel (`_reset_atlas`) and packs again from the top. A blurred text shadow
  fills it fastest, since each blur gives each glyph a mask of its own: a blur slider dragged across
  fills it in a few dozen frames. A glyph too large for an empty atlas, about 1000 pixels, gets a
  texture of its own on an image slot (`FramePlanner._large_glyph`), at most `_LARGE_GLYPH_LIMIT` of
  them kept.
- **Aging the glyph cache:** a frame that ends with `_GLYPH_CACHE_LIMIT` masks or more cached ages
  the cache (`end_frame`, `_age`): the masks move to `_aged_glyphs`, a mask used again moves back,
  and those still there when the cache is next aged are dropped. So text that needs more masks than
  the limit in every frame keeps them all, rather than being rasterised again each frame. A program
  that measures text without ending a frame ages the cache at `_GLYPH_FRAME_LIMIT`, as the next
  string is measured, never partway through one, since a layout reads every key it measured back
  from the cache.
- **Lines:** `_measure` caches a string's glyphs and breaks it into `_Line`s at each newline (a
  carriage return takes no glyph) and, given a wrap width in pixels, greedily before the last run of
  spaces that fits, or between glyphs in a word wider than the wrap. `layout` aligns each line on
  its own and steps the baseline by the face's line height; `Align`'s top and bottom are the whole
  block's, from the first line's ascent to the last line's descent, which `height` measures. `width`
  is the widest line.
- **Wrapping is decided at replay**, like the rest of the layout: `TextPayload.wrap` is in local
  units (`NO_WRAP` for none), and each replay converts it at the scale it lays the text out at
  (`wrap_pixels`, `pixel_scale`). `canvas.text_width`/`text_height` measure at that same scale, so a
  measured string breaks where the drawn one does. A line may pass the wrap width by
  `_WRAP_TOLERANCE`, a hundredth of a pixel, since a measured width loses a rounding error on its
  way through the program's units and back.
- **Metrics:** the layout reads them through `Font._vertical_metrics(size)` (ascent, descent, and
  line height), which scales the face to that size first. With every glyph cached, nothing else
  would have scaled it.
- The fallback face is consulted per glyph, by `has_glyph` on the style's face; its masks are keyed
  under the style's face's slot, since that face decided to fall back. Italic text falls back to the
  fallback's italic.

## Strokes

A rectangle's or triangle's rounding is its shape's `corner_radius`, carried on
`RectPayload.corner_radius`/`TrianglePayload.corner_radius`; a shadow's spread grows it. A
rectangle's is clamped at replay, and a triangle's when it is recorded: a triangle's bound is half
an edge for each corner, which the arcs of a grown obtuse triangle rightly pass, so clamping it
again once grown would leave its round joins as spikes.

**Every region draws its stroke as an inset ring** inside its edge, the fill inside that.
`stroke_alignment` is then one grow: `aligned_stroke` (`_stroke.mojo`) grows the command by `o =
fraction × t` (0, ½, or 1 of `local_stroke_thickness`, the stroke as rasterised, in local units)
before anything draws it, through `grow_region` (a rectangle's `w` and `h` by `2o`, a circle's `r`
by `o`, a triangle through `_grow_triangle`, and a sector's and polygon's `grow`), so the inset ring
of the grown shape lands inside, centred, or outside. A shadow's spread grows through the same
function. A rounded corner's radius grows by `o` too. A sharp one is turned by `stroke_join`: it
stays sharp under `MITER`, gets a radius of `o` under `ROUND`, and under `BEVEL` (or a triangle's
mitre past the limit) the rectangle or triangle becomes the `PolygonPayload` through its corners,
grown by its `grow`, since neither kind can hold a bevel. That polygon's vertices are the shape's
own, so `_fill_box` spans the shape with nothing to take back out. Only an outward grow turns a
corner: a rectangle's or triangle's corners are all convex, so an inward one leaves them sharp. It
is applied once per backend, at its choke point (the CPU's `CpuReplay._one`, the GPU's
`FramePlanner._command`), so the shape, its hard, blurred, and inset shadows, pixel reads, and
captures all see the same geometry, and no rasteriser takes a new parameter. A clip's region has its
stroke off and is never grown. The grow is kept in `RenderCommand.stroke_grow`, and `_fill_box`
takes it back out, so a gradient spans the true shape under every alignment.

**Every kind composites once.** Fill and stroke never overlap, and neither do pieces of either, so a
translucent shape or a non-`NORMAL` blend mode is as translucent everywhere.
`test_translucency.mojo` draws every kind at opacity 0.5, and again white under a half-transparent
red tint, on both backends and fails on any pixel deeper than one layer. A new shape or path must
keep this:
- **Rectangles:** the fill is inset by the stroke. The CPU's axis-aligned paths split each row into
  stroke, fill, stroke: four bands when sharp, `_rounded_box_row` when rounded. On the GPU a rounded
  ring is four bands and a quarter ring at each corner, or, once the stroke is as thick as the
  radius, four trapezoids and a fan from each corner of its sharp inner edge (`_rounded_rect_ring`).
  Rotated and stretched rectangles take the general affine path, which samples pixel **centres**, as
  every path must (it once sampled corners and drew a 40-pixel rectangle 41 wide).
- **Triangles:** a rounded or stroked triangle is `triangle_pieces`, the same pieces on both
  backends.
  - **Sharp:** the ring is one quad per edge between the triangle's own edge and the inner edge,
    which is the triangle scaled about its incentre by `(inradius − t) / inradius`.
  - **Rounded:** one quad per arc segment between concentric arcs of radius `r` and `r − t`, and one
    per edge. Once `t ≥ r` the inner edge is sharp, and each corner is a fan from its inner vertex.
  - **Fill:** the inner edge as one convex polygon. The CPU fills it with `fill_convex`, which walks
    edges exactly as `fill_quad` does (slope precomputed from the lower end), so a shared edge gives
    bit-identical crossings. The GPU fans it.
  - A plain unstroked sharp triangle keeps its single-pass fill.
  - Built in local space, with `t` the device thickness divided by the pixel scale, and mapped per
    point, so a sheared rounded corner stays an ellipse arc.

## Shadows

Both replays handle a command's shadow around the command itself, in the command's blend mode:
- **Outer** (`casts_outer_shadow`), *before* the command. Blur is quantised to whole device pixels
  (`Int(shadow_blur * pixel_scale + 0.5)`) by both backends identically; 0 replays
  `shadow_command(c, scale)` through the normal dispatch. Otherwise shapes and lines evaluate
  `BlurredSilhouette` coverage analytically (CPU four pixels at a time over the reach, a `SIMD` lane
  each; GPU one quad in `MODE_SHADOW_BOX`/`MODE_SHADOW_EDGES`), and text and images blur a mask
  (`_blur.mojo`): glyph masks are keyed by blur in the glyph cache and packed into the atlas; image
  masks are cached per `shadow_mask_key` in `CpuReplay.shadow_masks` (CPU) and
  `FramePlanner.shadow_textures` (GPU), both dropped whole at `SHADOW_MASK_LIMIT`. On the CPU every
  mask and inset layer a frame needs is built before its first command is drawn
  (`CpuReplay._prepare`), and the frame holds a share of each cached mask, so emptying the cache
  part-way through a frame loses none of them. **A mask holds only what can reach the surface**, or
  the box of the command's clip, so a shape or an image far larger than the frame costs no more than
  one that fills it: what is blurred is first cut to that box grown by the blur's reach
  (`blur_source_box`), which leaves every pixel of the box as the whole mask would. A cached image
  mask is made for the surface rather than the clip, and keeps half a surface more on each side
  (`ShadowPart`), so an image that moves a little is still served by it, and another is made once
  the image has moved past that. A silhouette whose mask is no larger than such a part's is kept
  whole. The cache (`ShadowCache`) keeps the parts that this frame or the last drew, so a huge image
  drawn at several places in a frame is not blurred again for each. That caching holds while the
  image is upright. Under a rotation, shear, or mirror the mask depends on the whole transform, so
  `image_shadow_mask` builds it each frame, uncached like a Bézier's (below). A line's silhouette is
  its box, lengthened by half the thickness at each end for `SQUARE`, and a capsule (radius half the
  thickness) for `ROUND`, blurred by `capsule_coverage`: the core's box exactly, each cap a 16-node
  integral across it (`MODE_SHADOW_CAPSULE` on the GPU). Circles and rounded rectangles use an
  approximation instead (`RoundedRectBlur`, and `rounded_box_coverage` in the shader): their shadows
  are large, and the integral costs a dozen-odd `exp` a pixel. It takes both sides of the shape into
  account, so a shape smaller than its blur casts a faint shadow, and its alpha is within 0.11 of
  the true one, worst at the ends of a pill about two sigma thick. A Bézier's, sector's, or
  polygon's pieces are rasterised into a mask and blurred too (`shape_shadow_mask`, through
  `pieces_shadow_mask`), but **uncached**: they have no stable id to key by, so each blurred Bézier,
  sector, or polygon shadow costs one blur per frame, and on the GPU one texture upload; the
  textures are deleted after the frame's last draw.
- **Inset** (`casts_inset_shadow`), *with* the command: the shadow colour wherever the silhouette
  (the interior moved by the shadow transform, shrunk by the spread, and blurred) leaves the
  interior uncovered. It is composited in the same pass as the command, never over the finished
  pixels: over an antialiased edge pixel, the interior's share would then show the command's own
  colour through the shadow. `_inset.mojo` describes the scheme.
  - **CPU, regions and curves:** `CpuReplay._with_inset_shadow` draws the command with the shadow
    mixed into the paint of its interior, a region's fill or a curve's stroke (`FillPaint.inset`),
    from `inset_uncovered`, a mask of how much of each pixel the silhouette leaves uncovered. A
    hidden fill is drawn transparent so its interior still takes the shadow. A rectangle's or
    circle's silhouette (`insets_analytically`) is its `InsetRegion` shrunk, evaluated at pixel
    centres; every other one is its interior's pieces (`interior_pieces`) under the shadow
    transform, rasterised and blurred.
  - **GPU, regions and curves:** a rectangle or a circle tessellates its interior with the fill
    emitters and sets each vertex's silhouette parameters from its device position
    (`MODE_INSET_BOX`); a hard one uses a steep sigma (1/64 px), not a step. Every other region or
    curve draws its interior pieces again over itself, sampling the same `inset_uncovered` mask as a
    texture (`emit_masked_pieces`), so multisampling covers each sample once. A triangle is masked
    rather than analytic: its silhouette's corners are rounded, and the GPU's analytic modes see a
    triangle only as its three edges, which would cut them sharp.
  - **Text and images, both backends:** `inset_layer` draws the command on its own onto transparent
    pixels, glyphs laid out as `CpuReplay._text` lays them out or the image blitted as
    `CpuReplay._image` blits it, and mixes the shadow into each pixel's interior share (the white
    silhouette's alpha). The CPU blits the layer and the GPU draws it as a texture, in place of the
    command. Neither has a spread, as for its drop shadow.
  - Every mask and layer is cut to the surface, or the box of the command's clip, and a silhouette
    to that grown by the blur's reach, as an outer shadow's is.
  - A line's or a curve's interior is its stroke, and its silhouette the stroke thinned by twice the
    spread. Every mask and layer is uncached, built once a frame, as a blurred Bézier's shadow is.

The offset is one transform (`shadow_transform`). A screen-fixed offset composes a device
translation after the command transform; one that follows the transform composes
`Transform(translation=offset)` before it.

Parity (`test_gpu_parity.mojo`) needed no extra tolerance for blurred cases: both backends evaluate
the same coverage formulas at pixel centres.

## Images

An image follows the transform like every render call. An upright image (`upright`: an axis-aligned
scale on either axis, unmirrored) is a device rect, `upright_rect`, blitted row by row
(`blit_image`). Each edge of the rect is rounded to a pixel on its own, so tiles laid edge to edge
meet, whatever their size; one whose size isn't a whole number of pixels may be a pixel wider in one
place than in another. Otherwise the CPU fills the mapped parallelogram's bounding box through the
inverse mapping (`blit_image_mapped`, the texel coordinate stepped per column) and the GPU draws one
quad through the four mapped corners, multisampled. On the CPU a pixel whose footprint (stepped like
the texel coordinate) lies inside the image is painted whole; one on the edge counts its
`grid`×`grid` sample centres inside, as a shape's edge does, and scales the centre's texel alpha by
that share. A blurred shadow's mask (`image_shadow_mask`) samples centres only, on both backends, so
they blur the same mask.

**How an image is sampled** along an axis that enlarges it is the command's `ImageScaling`. Under
`SMOOTH`, both backends mix the four texels around a pixel's centre, premultiplied so a transparent
texel's colour doesn't darken the image's edge (`_bilinear` in `image/_resample.mojo`, `image_fill`
in the shader). Under `SHARP`, each takes the texel under the centre, decided for each of the
image's axes alone (`_enlarges`). The GPU moves the texel coordinate to that texel's centre
(`snapped`), where the mix is that texel alone, since a slot has one sampler and the same image may
be drawn both ways in one batch; the axes are bits of the vertex's `s1` (`_snap_bits`). Image fills
sample by the same rules on both backends, through `_ImageFill._snaps`.

Drawn smaller along either device axis, on the CPU each pixel averages the texels whose centres fall
in its footprint, weighting colour by alpha (`_footprints` upright, `_footprint` mapped, both
through `_averaged`; `Image.resize` resamples through `_footprints` and `_averaged` too, which are
in `image/_resample.mojo`), so a fine detail or a faded rim blends instead of being skipped. An axis
enlarged smoothly beside one made smaller mixes two such averages (`_sampled`). The GPU still mixes
four texels, without mipmaps, so a minified image's fine detail may differ, as its rim may.

## Drawings

A `Drawing` is an SVG file read into a flat list of `_DrawingPart`s, each a shape and how it is
painted. `_read_svg` walks the file's XML once, in document order:

1. **First, the whole document is searched** for every gradient, by its `id`, and every `<style>`
   sheet's rules (`_collect_gradients`, `_collect_stylesheets`), since an element can name a
   gradient defined after it. Every walk recurses, so this first one raises if the elements are
   nested deeper than `_MAX_DEPTH`.
2. **The root `<svg>` sets the frame.** Its view box, or its `width` and `height`, is the drawing's
   frame, and `_Reader.to_create` maps the document's coordinates into Create's: the frame's centre
   to the origin, y flipped. Without either, the frame is the box round the parts, found once they
   are read (`_centred`).
3. **Each element's properties cascade** as CSS's do (`_declared`): presentation attributes, then
   the sheet's matching rules by specificity and order, then the `style` attribute, then the
   `!important` declarations. A `_State` passes the inherited ones down, with the transform to the
   document's coordinates, the groups' opacity multiplied, and the ids around the element.
4. **A group is read through** (`walk`); a nested `<svg>` is a group placed at its `x` and `y`.
   Elements that hold no shape to draw, such as `<defs>`, text, and filters, are skipped with what
   is inside them.
5. **A shape becomes subpaths** in its own coordinates (`geometry`): path data through
   `_parse_path_data`, and the basic shapes built with the same `_PathBuilder`, so every shape is
   read one way. `add` maps them through the element's transform and `to_create`, and fills them as
   one `Shape` by the fill rule. When any subpath is open, the stroke follows each subpath alone,
   the closed ones built into shapes here rather than every frame. Opacities fold into the colours'
   alpha, and the stroke's thickness and dashes scale by the transform's average stretch.

**A part keeps its paint as the file gives it** (colours, thickness, cap, join, dash, gradient) and
builds its `Style`s from it in `restyle`: one with fill and stroke, and the fill alone and stroke
alone for a part with an open subpath. Each style sets every part a file decides, so the canvas's
own style shows through only where the file has no say: opacity, tint, blend mode, and shadow.
Moving a drawing (`Drawing._mapped`) maps every part's geometry and calls `restyle` again when a
length scales or the part has a gradient.

**A gradient is fitted to its shape's box** (`_svg_gradient.mojo`). An `_SVGGradient` keeps the
SVG's points in the gradient's own space and `to_world`, from that space to the drawing's
coordinates, so moving a part composes with `to_world`. `_fitted` works out the `Gradient` for the
part's box: for a linear gradient, the direction its offset grows fastest, and the SVG's colours at
the box's two farthest corners along it as the end stops, which matches the SVG exactly; for a
radial one, the centre in the box's units and its stops scaled by how its rings' size compares with
the box's, which matches when the rings have the box's proportions.

**Parsing happens in the compiled library.** `Drawing.load` resolves its path and calls
`create_drawing_load`, as `XML.load` calls `create_xml_load`; the walk and all its parsers are
compiled into `libcreate` alone. Drawing a drawing records each part's shapes and paths from the
program, as any program drawing a `Shape` does.

## CPU rasteriser

Compute each row's covered run analytically and hand `(start, count)` to `fill_span` once; never
test every pixel in a bounding box. `fill_span` owns the opaque-store and vectorised compositing.
`blend` is only for genuinely per-pixel alpha (glyph coverage, image texels).

**`blend` and `fill_span` are the only writers of pixels**, and they keep to the surface's window of
rows (`Surface._within_rows`, see [Tiles and threads](#tiles-and-threads)): `fill_span` cuts its run
to the window, and `blend` drops a pixel outside it. A rasteriser also clamps its own rows to the
window, so a tile's thread doesn't walk rows it can't write. A per-pixel loop that has clamped its
rows passes `blend[windowed=False]`, since testing the window per pixel doubled an upscaled image
blit. A new rasteriser writes through the two as well, so a tiled replay can't write outside its
tile.

The command's `BlendMode` rides on the `Surface` (`_with_blend_mode`, set once in `CpuReplay._one`),
as does its clip (see Clips), so no raster loop threads either; `blend` and `fill_span` read it and
share `_blend_lanes` for every mode but `NORMAL`. A new mode goes there and in `_blending`
(`_gpu_renderer.mojo`). It must be one blend equation of a graphics card's, which is why there is no
`DIFFERENCE`.

## What can't be seen

A program often draws more than its frame shows: a world wider than the screen, or a list longer
than the panel it scrolls in. Both replays skip what can't be seen before they cut, blur, or upload
anything for it, from boxes of device pixels worked out in `_bounds.mojo`:

- **A command's box** (`shape_box`) is its local box mapped onto the device, widened by `BOX_MARGIN`
  for an antialiased edge and a bilinear sample. A line's or a curve's stroke is widened by its
  reach in device pixels, so a transform that squashes the path flat keeps its thickness. So is a
  dashed rectangle's or circle's, whose dashes can reach past its outline. An outer shadow has a box
  of its own (`shadow_box`), since it can show when its shape doesn't. A box may hold more than the
  command paints, which costs drawing something unseen, but never less.
- **A clip's box** (`clip_boxes`) is its region's box cut to its parent's, so what it keeps lies
  inside. An inverted level keeps what is around its region, so its box is its parent's.
- **The check** (`meets`) is against the surface, or the box of the command's clip.
  `CpuReplay._prepare_one` and `FramePlanner._command` each make it once for the shadow and once for
  the command. What does show is then built only for that box: masks, inset layers, a filter's or a
  shader's colours, and dashes.
- **A command with no box** is never skipped by it: a clear, a filter, and the letterbox. Text is
  laid out first, since only its glyphs bound it. The CPU then checks the box round them
  (`_glyph_box`), and the GPU each glyph, so one that can't be seen takes no room in the atlas. A
  box with a NaN in it is no box.

`test_tiled_replay.mojo` moves every kind of command off each side of a surface until one row or
column of its pixels is left, which must still be drawn, and compares a scene drawn through a clip
with the same scene drawn without it.

## Tiles and threads

The CPU replay draws a large frame on several cores at once. It splits the frame into tiles of
`_TILE_ROWS` (32) rows across its whole width, and draws each tile on its own thread. Every tile
replays the frame's commands in order, but writes only its own rows, so the tiles never touch each
other's pixels and together give exactly the pixels one thread would. `test_tiled_replay.mojo`
checks that, pixel for pixel, for every kind of command.

- **The window.** A `Surface` carries a window of rows, `[_row_lo, _row_hi)`, and `_within_rows`
  narrows it. `blend` and `fill_span` keep to it (see [CPU rasteriser](#cpu-rasteriser)). An
  antialiased shape's recording surface is `grid` times taller, so its window is the tile's rows
  times `grid`.
- **Prepare, then draw.** `CpuReplay.replay` runs in two steps. `_prepare`, on the calling thread,
  builds everything the frame's commands are drawn from beside their own fields, as a `_Frame`: each
  clip's rows (`_ClipRows`), and for each command a `_Prepared` holding its laid-out glyphs, its
  blurred shadow masks, its inset layer, and the pieces a shape is cut into (`shape_pieces`), which
  for a polygon of many edges cost far more to cut than to fill. A cached image shadow mask is held
  as a share of the cache's `ArcPointer`, so emptying the cache part-way through a frame loses none.
  Then `_draw` draws a window of rows from the `_Frame`. It changes nothing but the window's pixels
  and a `_Scratch`, the working memory of one thread, so the tiles share the glyph cache, the
  images, the masks, and the clip rows read-only, and each thread has a scratch of its own, kept on
  `CpuReplay` between frames. A new feature that builds or caches something keeps it in `_prepare`,
  not in `_draw`.
- **Binning.** `_prepare` also gives each command the rows it can write, and `_draw` skips a command
  whose rows miss the tile's (`_Prepared.misses`). They are the rows of the command's box and its
  shadow's, cut to its clip's box (see [What can't be seen](#what-cant-be-seen)). A kind with no
  box, such as a clear, is drawn in every tile its clip's box reaches. The rows may be more than the
  command paints, which costs a tile a command it draws nothing of, but never fewer.
- **The pool.** `_Pool` starts its threads (pthreads, through `external_call`) once and keeps them.
  `run` wakes them, and every thread, the caller's included, takes tiles from a shared counter until
  none are left, so a fast thread takes more tiles. A tile can't raise through C, so the pool keeps
  the first error and raises it once every tile is drawn. `shared_pool()` is the process's one pool,
  started on the first tiled replay with `thread_count()` threads: `CREATE_THREADS` when it is a
  whole number of 1 or more, otherwise the processor's hardware threads (the performance cores', on
  a processor with two kinds), at most `MAX_THREADS` (16), past which drawing is limited by the
  memory's speed. On Linux the count is no more than the process may run on (`sched_getaffinity`)
  and its cgroup's CPU quota allows, so a container or a CI runner limited to 2 CPUs draws on 2. A
  pool starts as many workers as `pthread_create` allows and never fails, so a process at its thread
  limit or in a sandbox draws on the calling thread alone. Each worker has an 8 MB stack, as a
  thread has on Linux, so a tile runs alike on macOS.
- **One replay at a time.** `run` isn't reentrant, so a replay claims the pool first
  (`claim_shared_pool`, an atomic flag) and releases it when its tiles are drawn. A replay on
  another thread that finds the pool claimed, such as one of two offscreen canvases drawn at once,
  draws on its own thread instead.
- **When to tile.** Waking the pool costs 25 to 40 µs, so `_draws_in_tiles` keeps a small frame on
  the calling thread, and a small frame never starts the pool. A frame draws in tiles when the pool
  has more than one thread and the frame has more than one tile of rows, and either has
  `_TILED_COMMANDS` (64) commands or more, or has at least two commands and `_TILED_PIXELS`
  (1280×720) pixels or more. Tiles of 16 rows draw as fast as 32, and 64 rows about 9% slower.

Costs (`pixi run benchmark raster`, on 6 cores and 12 threads, one thread against tiles on 12):

| Frame | 1920×1080 | 2560×1440 |
|---|---|---|
| 2000 alpha circles, `OFF` | 4.9 → 2.1 ms (×2.3) | 9.6 → 2.6 ms (×3.6) |
| 2000 alpha circles, `MEDIUM` | 17.6 → 6.3 ms (×2.8) | 25.9 → 7.2 ms (×3.6) |
| 2000 alpha triangles, `MEDIUM` | 27.1 → 8.0 ms (×3.4) | 40.5 → 9.1 ms (×4.5) |
| 20 stroked circles, `MEDIUM` | 8.4 → 2.2 ms (×3.8) | 13.1 → 2.9 ms (×4.6) |
| 200 gradient rectangles, `MEDIUM` | 39.5 → 8.1 ms (×4.9) | 64.0 → 9.8 ms (×6.5) |
| 60 lines of text, `OFF` | 1.2 → 0.7 ms (×1.7) | 2.8 → 0.9 ms (×3.0) |
| 200 shadowed rectangles, `OFF` | 85.4 → 14.1 ms (×6.1) | 143.5 → 23.2 ms (×6.2) |
| 200 shadowed round-capped lines, `OFF` | 266 → 44 ms (×6.1) | 457 → 73 ms (×6.3) |

A frame of many small, cheap commands gains least: every tile walks the whole command list, and
`_prepare` runs on one thread. A frame that is costly per pixel, such as gradients, gains most.

## GPU path

A frame is planned first and drawn second. `FramePlanner` (`_frame_planner.mojo`) reads the commands
and makes `Segment`s of them, calling no graphics API, so `test_frame_plan.mojo` checks what shares
a draw without a driver. `GPURenderer` (`_gpu_renderer.mojo`) carries the segments out through SDL's
GPU API. The two are apart because SDL allows no upload inside a render pass, and because a pipeline
fixes how a draw blends and uses the stencil.

**A segment is its uploads, then its draws:** one copy pass and one render pass. A frame is one
segment unless the glyph atlas or the ramp texture starts over, whose old texels the draws so far
still read, or a filter reads the frame. The renderer writes the vertices, indices, and pixels of
the segments it draws together into one staging buffer, copies them to the graphics card, and issues
a draw call for each `Draw`, a run of the segment's indices.

**Vertices.** `_tessellate.mojo` bakes each command's transform into its vertices (40 bytes: `x, y,
u, v` as `Float32`, the colour as four bytes the shader reads normalised, then `mode, s0, s1, s2,
s3` as `Float32`), so everything accumulates into one buffer. A quad is four vertices and six
indices, and a fan shares its centre and each point of its rim, so a circle of `n` segments is `n +
2` vertices rather than `3n`. `s0..s3` are per-mode shape parameters, zero where unused; they only
ever hold quantities affine across a triangle, so interpolation evaluates them exactly.

| Mode | Value | Fragment |
|---|---|---|
| `MODE_SOLID` | 0 | Vertex colour, no sampling |
| `MODE_MASK` | 1 | Glyph: atlas red scales alpha; `s0` 1 for an upright glyph, read texel by texel |
| `MODE_TEXTURE` | 2 | Image: sampled RGBA × colour; `s1` 1 for an image, its texels mixed premultiplied, plus `_snap_bits`, and 0 for pixels made for the frame, read one texel a pixel |
| `MODE_SILHOUETTE` | 3 | Image shadow: sampled alpha scales colour alpha; `s1` 1 for an upright glyph too large for the atlas, read texel by texel, or an image's `_snap_bits` |
| `MODE_SHADOW_BOX` | 4 | Blurred rect/rounded rect/circle/flat- or square-capped line shadow; `s3` a ring |
| `MODE_SHADOW_EDGES` | 5 | Blurred triangle shadow, three edge distances; `s3` a ring |
| `MODE_INSET_BOX` | 6 | 4 without ring, coverage inverted |
| `MODE_GRADIENT` | 8 | Gradient fill: `uv` the device mapping, `s0` radial, `s1` ramp row; samples the ramps, dithers |
| `MODE_SHADOW_CAPSULE` | 9 | Blurred round-capped line shadow: `s0` the core's half-length, `s1` the radius |
| `MODE_IMAGE_FILL` | 10 | Image fill: `uv` the texel coordinate, `s0` the image slot, `s1` 1 to clamp (cover) or 0 to wrap (tiles), plus `_snap_bits`, `s2, s3` the image's size; samples bilinearly with `texelFetch`, times the colour (the tint) |

A batch breaks only on more distinct image textures than there are image slots (`_IMAGE_SLOTS`, 12),
a `BlendMode` change, a clip change (see Clips), or the end of a segment. Blending and clips are
both part of the batch's `DrawState` (`_frame_plan.mojo`), which `_draw_with` sets. The shader has a
sampler for the glyph atlas, one for the gradient ramps, and one for each image slot. The atlas and
the ramps stay on theirs, so text and gradients batch with anything; refilling either starts a
segment. An image vertex names its slot in `s0`, and the shader picks the slot's sampler in a
branch, since an index into an array of samplers would have to be the same across a draw.

**A pipeline is made for each `DrawState` and sample count,** on first use (`_pipeline`), and kept.
There are few, since a `DrawState` holds one named use of the stencil (`StencilUse`) rather than any
combination of settings.

**Textures have ids of the planner's own,** counted up and never used again; `GPURenderer.textures`
maps each to its texture. Each batch lists the ids it samples, in slot order (`batch_images`), and
its draw binds them, so a slot `_bind` gives holds only until the next flush: set the batch's state
first, then claim the slot, then emit. A batch flushes for an image only when it already samples
twelve others. A slot no image is on has the ramps' texture, since SDL wants a texture on every one.
The pixels go to a texture as a `TextureUpload` (`_frame_plan.mojo`). Pixels over the largest
texture the card takes (`largest_texture`) are averaged down to it in `_new_texture`, and an image
fill's texel coordinates are scaled to match (`_shade_fill`). A blurred image shadow's mask, and a
blurred Bézier's, sector's, or polygon's, are textures on slots of their own like any image's.
Blurred text shadows live in the atlas.

**A texture nothing needs any more is kept for one more frame.** The planner puts its id on
`released`, and the renderer sets the texture aside by its size and format (`spare`), where the next
frame takes it rather than make another. A shadow's mask is made afresh each frame, mostly at the
size it had, and making a texture takes about 20 microseconds. One that no frame takes is released
after the next.

**SDL doesn't check what it is asked for.** A texture of no size, or one larger than the card takes,
can seem to work on one driver and crash on another, so check a size before asking for one. A frame
larger than the card takes raises in `_fit_target`, which makes `RenderBackend.AUTO` draw on the CPU
when the first frame is that large.

**Pixels go to the card 256 MB at a time.** They share one buffer (`staging`), and SDL can't count
past 4 GB in one. A frame that first draws more than 256 MB of images uploads them a part at a time
(`_upload_in_parts`), waiting for the card after each.

Before optimising: `pixi run benchmark frame` measures a busy frame of a few thousand shapes, and
`pixi run benchmark gpu --scene <scene>` what it leaves out. Both open a window. The same scenes
without one, at 1920x1080 and `MEDIUM` antialiasing on an RTX 2070, take:

| Scene | What it draws | ms a frame |
|---|---|---|
| `frame` | A few thousand shapes, two images, and a block of text | 2.4 |
| `sprites` | Image switches | 1.2 |
| `curves` | Translucent strokes that overlap themselves | 5.5 |
| `shadows` | Blurred and inset shadows, whose masks the CPU builds | 22 |
| `clips` | Many small clips | 1.3 |

Spreading tessellation over the thread pool measured slower than one thread (2.5 ms against 1.9 on
`frame`). `pixi run benchmark raster` measures CPU rasterisation headless.

**The shaders are compiled ahead of time.** They are written in GLSL (`shaders/frame.vert` and
`shaders/frame.frag`). `pixi run embed-shaders` compiles them to SPIR-V for Vulkan and to Metal's
language, and writes both into `_shaders.mojo`. Run it after changing a shader, and commit the
result: CI fails when it differs.

**`drawing` reaches SDL without `_platform`:** `_gpu.mojo` opens SDL itself. SDL's video subsystem
must be running before `GPU()` is constructed and until it is gone, though no window need be open.
The window a `GPURenderer` shows frames in is passed to `show_in` as its `Int` handle.

**FFI rules for `_gpu.mojo`:**
1. **What SDL reads by address is on the heap,** never a local variable. An address passed as a
   plain integer tells the compiler nothing about the read, so it may leave out the writes to a
   local. `GPU`'s methods copy each struct there for their call (`_on_heap`).
2. **A list that a struct points to is a `List` with a declared type,** kept alive past the call
   with `_ = attributes^`. A bare `[a, b]` is an array on the stack.
3. **Read C out-parameters from heap memory** too, since the optimiser may serve a local stale.
4. **A `String` whose pointer goes to C must end in a NUL byte and outlive the call.** A `String`
   doesn't end in one, so pass the `unsafe_ptr()` of `_bytes.cstr`'s NUL-terminated copy, and put
   `_ = copy^` after the call.
