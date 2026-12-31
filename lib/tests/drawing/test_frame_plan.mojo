"""What the GPU draws for a frame, with no graphics driver involved.

`FramePlanner` decides which commands share a draw call, what each texture is
given, and where a frame has to be cut into segments, all without calling a
graphics API. So it is asserted here against the plan itself: a program's frame
is recorded as the loops record it and planned, and nothing is drawn.
"""
from create import *
from create._native import Slot
from create.app._driver import _Driver, _Host
from create.app._step import first_step, step
from create.drawing._frame_plan import (
    ATLAS_TEXTURE,
    RAMP_TEXTURE,
    Segment,
    StencilUse,
)
from create.drawing._frame_planner import ATLAS_SIZE, FramePlanner
from create.drawing.canvas import _PersistentCanvasState
from std.testing import TestSuite, assert_equal, assert_true

comptime _FLOATS = 10
"""Mirrors `_tessellate._VERTEX_FLOATS`."""


struct _Plan(Movable):
    """The plan of a program's last frame, planned on a 100 x 100 frame."""

    var segments: List[Segment]
    var pauses: Int
    """How many times the planner stopped for the frame's pixels."""
    var released: List[Int]

    def __init__(out self):
        self.segments = List[Segment]()
        self.pauses = 0
        self.released = List[Int]()

    def draw_calls(self) -> Int:
        var count = 0
        for i in range(len(self.segments)):
            count += len(self.segments[i].draws)
        return count


def _plan[P: Program](frames: Int = 1) raises -> _Plan:
    """The plan of frame `frames` of `P`, with the frames before it planned by
    the same planner. A filter is handed black pixels."""
    var planner = FramePlanner()
    var state = _PersistentCanvasState()
    var app = App()
    app.window.set_design_size(100, 100)
    app.window._set_viewport(state, 100, 100)
    var host = Slot(_Host[P]())
    var program = _Driver.of[P](host.address())
    first_step(program, app, state)
    app.time._start(0)
    var plan = _Plan()
    for i in range(frames):
        if i > 0:
            app.time._tick(16_000_000)
            state = step(program, app, state^)
        plan = _Plan()
        ref backend = state._backend[]
        planner.begin(100, 100, state._view.scale, grid=1)
        var pixels = Optional[List[UInt8]]()
        while not planner.advance(
            backend.buffer.commands,
            backend.buffer.clips,
            backend.resources.images,
            backend.resources.text[],
            pixels^,
        ):
            plan.pauses += 1
            pixels = List[UInt8](length=100 * 100 * 4, fill=0)
        plan.segments = planner.take_segments()
        plan.released = planner.released.copy()
        planner.released.clear()
        backend.buffer.commands.clear()
        backend.buffer.clips.clear()
    _ = state^
    _ = program^
    _ = host^
    return plan^


def _corners(
    segment: Segment, draw: Int
) -> Tuple[Float32, Float32, Float32, Float32]:
    """The box `segment`'s draw `draw` covers, as `(x0, y0, x1, y1)`."""
    ref d = segment.draws[draw]
    var x0 = Float32.max
    var y0 = Float32.max
    var x1 = -Float32.max
    var y1 = -Float32.max
    for i in range(d.first_index, d.first_index + d.index_count):
        var at = Int(segment.indices[i]) * _FLOATS
        x0 = min(x0, segment.vertices[at])
        x1 = max(x1, segment.vertices[at])
        y0 = min(y0, segment.vertices[at + 1])
        y1 = max(y1, segment.vertices[at + 1])
    return (x0, y0, x1, y1)


struct BlurredShapes[shadows: Bool](Program):
    """One of each analytically blurred kind, with or without its shadow."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var st = Style(fill=Color.RED, stroke=Color.WHITE, stroke_thickness=3)
        st = st.with(shadow_enabled=Self.shadows, shadow_blur=8.0)
        with canvas.style(st):
            canvas.rectangle((-20.0, 20.0), 20.0, 14.0)
            canvas.circle((20.0, 20.0), 8.0)
            canvas.triangle((-30.0, -30.0), (-10.0, -30.0), (-20.0, -10.0))
            canvas.line((10.0, -30.0), (30.0, -10.0))


struct BlurredText[shadows: Bool](Program):
    """A line of text, with or without a blurred shadow."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var st = Style(text_color=Color.WHITE, font_size=20)
        st = st.with(shadow_enabled=Self.shadows, shadow_blur=8.0)
        with canvas.style(st):
            canvas.text("shadow", (0.0, 0.0))


struct BlurredImage[shadows: Bool](Program):
    """One image, with or without a blurred shadow."""

    var image: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.solid(20, 20, Color(255, 0, 0))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var st = Style()
        st = st.with(shadow_enabled=Self.shadows, shadow_blur=8.0)
        with canvas.style(st):
            canvas.image(self.image, (0.0, 0.0), 20, 20)


struct HugeShadows(Program):
    """An image, moving 300 units a frame, and a polygon, each far larger
    than the frame."""

    var image: Image
    var x: Float64

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.solid(20, 20, Color(255, 0, 0))
        self.x = 0.0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        with canvas.style(shadow_enabled=True, shadow_blur=8.0):
            canvas.image(self.image, (self.x, 0.0), 10000, 10000)
            canvas.polygon(
                [
                    Point(-5000, -5000),
                    Point(5000, -5000),
                    Point(5000, 5000),
                    Point(-5000, 5000),
                ]
            )
        self.x += 300.0


struct HugeImageTwice(Program):
    """Two copies of an image far larger than the frame, side by side, their
    seam in the middle of the frame."""

    var image: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.solid(20, 20, Color(255, 0, 0))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        with canvas.style(shadow_enabled=True, shadow_blur=8.0):
            canvas.image(self.image, (-5000, 0), 10000, 10000)
            canvas.image(self.image, (5000, 0), 10000, 10000)


struct RectsAround[bezier: Bool, shadow: Bool = False](Program):
    """Two rects, with a Bézier between them when `bezier` is set, with a
    blurred shadow when `shadow` is."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color.RED)
        canvas.rectangle((-30.0, 0.0), 20.0, 20.0)
        comptime if Self.bezier:
            with canvas.style(shadow_enabled=Self.shadow, shadow_blur=8.0):
                canvas.bezier((-30, -30), (-10, 30), (10, -30), (30, 30))
        canvas.rectangle((30.0, 0.0), 20.0, 20.0)


struct GradientsAmongSolids[gradients: Bool](Program):
    """A row of rects, every other one with its own gradient fill when
    `gradients` is set and solid otherwise."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        for i in range(8):
            comptime if Self.gradients:
                if i % 2 == 1:
                    canvas.fill(
                        Gradient.linear(Color(UInt8(i * 30), 0, 0), Color.BLUE)
                    )
                else:
                    canvas.fill(Color.RED)
            else:
                canvas.fill(Color.RED)
            canvas.rectangle((Float64(i) * 12.0 - 42.0, 0.0), 10.0, 40.0)


struct SolidTextAndImage(Program):
    """A square, text, an image, and a square over them."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.rectangle((-30, 0), 20, 20)
        canvas.text("Hi", (0, 0))
        canvas.image(Image.solid(2, 2, Color.RED), (30, 0), 16, 16)
        canvas.rectangle((30, 0), 8, 8)


struct BlendedBetween(Program):
    """A square blended by `ADD` between two others."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.rectangle((-30, 0), 20, 20)
        with canvas.style(blend_mode=BlendMode.ADD):
            canvas.rectangle((0, 0), 20, 20)
        canvas.rectangle((30, 0), 20, 20)


struct ClippedBetween(Program):
    """A square under a clip between two others."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.rectangle((-30, 0), 20, 20)
        with canvas.clip(Rectangle((0, 0), 10, 10)):
            canvas.rectangle((0, 0), 20, 20)
        canvas.rectangle((30, 0), 20, 20)


struct ManyImages[count: Int](Program):
    """`count` different images."""

    var images: List[Image]

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.images = List[Image]()
        for i in range(Self.count):
            self.images.append(Image.solid(2, 2, Color(UInt8(i), 0, 0)))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        for ref image in self.images:
            canvas.image(image, (0, 0), 8, 8)


struct ManyGradients(Program):
    """More distinct gradients than the ramp texture has rows."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_stroke()
        for i in range(300):
            canvas.fill(
                Gradient.linear(
                    Color(UInt8(i % 256), UInt8(i // 256), 0), Color.BLUE
                )
            )
            canvas.rectangle((0, 0), 8, 8)


struct ManyBlurs(Program):
    """Text shadows at more blurs than the glyph atlas holds."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        for i in range(80):
            with canvas.style(font_size=40, shadow_blur=Float64(i + 1)):
                canvas.text("Text casts its letters", (0, 0))


@fieldwise_init
struct Invert(Shader):
    def color(self, pixel: Pixel) -> Color32:
        var c = pixel.color
        return Color32(255 - c.red, 255 - c.green, 255 - c.blue, c.alpha)


struct FilteredBetween(Program):
    """A square, a filter, and a square."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        canvas.rectangle((-30, 0), 20, 20)
        canvas.filter(Invert())
        canvas.rectangle((30, 0), 20, 20)


struct Unseen[clipped: Bool](Program):
    """One of each kind of command where none can be seen: right of the frame,
    or on it but outside the clip."""

    var image: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.solid(20, 20, Color(255, 0, 0))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        comptime if Self.clipped:
            with canvas.clip(Rectangle((-40, 0), 10, 10)):
                self._draw(canvas, 20)
        else:
            self._draw(canvas, 100)

    def _draw(self, mut canvas: Canvas, x: Float64) raises:
        for inset in [False, True]:
            with canvas.style(
                shadow_enabled=True, shadow_blur=6, shadow_inset=inset
            ):
                canvas.rectangle((x, 0), 20, 20)
                canvas.image(self.image, (x, 0), 20, 20)
                canvas.text("Off", (x + 10, 0))
                canvas.polygon((x, 0), (x + 20, 0), (x, 20))
                canvas.fill(Gradient.linear(Color.RED, Color.BLUE))
                canvas.circle((x, 0), 10)


struct FilterInClip[seen: Bool](Program):
    """A filter through a clip, on the frame or off it."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        with canvas.clip(Rectangle((20 if Self.seen else 200, 0), 20, 10)):
            canvas.filter(Invert())


struct ClearAfterDrawing(Program):
    """An opaque clear, a square, and an opaque clear."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        canvas.rectangle((0, 0), 20, 20)
        canvas.background(Color.BLUE)


struct ClippedStrokeFarFromASquare(Program):
    """Under a clip of the whole frame, a square at the left, then a
    translucent stroke at the right that doubles back over itself."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        with canvas.clip(Rectangle((0, 0), 100, 100)):
            canvas.rectangle((-40, 0), 10, 10)
            canvas.disable_fill()
            canvas.stroke(Color(255, 0, 0, 128), thickness=4)
            canvas.bezier((20, 0), (45, 0), (15, 0), (40, 0))


def test_solids_text_and_images_share_a_draw() raises -> None:
    var plan = _plan[SolidTextAndImage]()
    assert_equal(len(plan.segments), 1)
    assert_equal(plan.draw_calls(), 1)
    ref draw = plan.segments[0].draws[0]
    assert_equal(draw.first_index, 0)
    assert_equal(draw.index_count, len(plan.segments[0].indices))
    assert_equal(len(draw.images), 1)


def test_shadows_curves_and_gradients_add_no_draw() raises -> None:
    # Blurred shape shadows are quads in the shapes' own batch, blurred glyphs
    # are packed beside the sharp ones, and a blurred image's or curve's shadow
    # samples a mask on an image slot of its own. A Bézier is solid quads, and
    # gradients sample one ramp texture.
    assert_equal(_plan[BlurredShapes[True]]().draw_calls(), 1, "shapes")
    assert_equal(_plan[BlurredText[True]]().draw_calls(), 1, "text")
    assert_equal(_plan[BlurredImage[True]]().draw_calls(), 1, "image")
    assert_equal(_plan[RectsAround[True]]().draw_calls(), 1, "bezier")
    assert_equal(
        _plan[RectsAround[True, True]]().draw_calls(), 1, "blurred bezier"
    )
    assert_equal(_plan[GradientsAmongSolids[True]]().draw_calls(), 1, "ramps")


def test_a_blend_mode_change_splits_a_draw() raises -> None:
    var plan = _plan[BlendedBetween]()
    assert_equal(len(plan.segments), 1)
    ref draws = plan.segments[0].draws
    assert_equal(len(draws), 3)
    assert_true(draws[0].state.blend_mode == BlendMode.NORMAL)
    assert_true(draws[1].state.blend_mode == BlendMode.ADD)
    assert_true(draws[2].state.blend_mode == BlendMode.NORMAL)
    # The draws take the segment's indices one after another.
    assert_equal(draws[1].first_index, draws[0].index_count)
    assert_equal(
        draws[2].first_index + draws[2].index_count,
        len(plan.segments[0].indices),
    )


def test_a_clip_change_splits_a_draw() raises -> None:
    var plan = _plan[ClippedBetween]()
    assert_equal(len(plan.segments), 1)
    ref draws = plan.segments[0].draws
    var uses = [
        StencilUse.NONE,
        StencilUse.RAISE,
        StencilUse.INSIDE,
        StencilUse.NONE,
    ]
    assert_equal(len(draws), len(uses))
    for i in range(len(uses)):
        assert_true(draws[i].state.stencil == uses[i], String("draw ", i))
    assert_equal(draws[2].reference, 1, "the clip's depth")


def test_an_image_past_the_last_slot_splits_a_draw() raises -> None:
    assert_equal(_plan[ManyImages[12]]().draw_calls(), 1)
    var plan = _plan[ManyImages[13]]()
    assert_equal(len(plan.segments), 1)
    assert_equal(plan.draw_calls(), 2)
    assert_equal(len(plan.segments[0].draws[1].images), 1)


def test_a_full_ramp_texture_starts_a_segment() raises -> None:
    var plan = _plan[ManyGradients]()
    assert_equal(len(plan.segments), 2)
    assert_equal(len(plan.segments[0].uploads), 256)
    assert_equal(len(plan.segments[1].uploads), 300 - 256)
    ref first = plan.segments[1].uploads[0]
    assert_equal(first.texture, RAMP_TEXTURE)
    assert_equal(first.y, 0, "the first row again")


def test_a_full_glyph_atlas_starts_a_segment() raises -> None:
    var plan = _plan[ManyBlurs]()
    assert_true(len(plan.segments) > 1, "the atlas never filled")
    for i in range(len(plan.segments)):
        ref segment = plan.segments[i]
        assert_true(len(segment.draws) > 0, "a segment without a draw")
        for k in range(len(segment.uploads)):
            ref upload = segment.uploads[k]
            assert_equal(upload.texture, ATLAS_TEXTURE)
            # Only the segment's first upload blanks what others packed.
            assert_equal(
                upload.width == ATLAS_SIZE,
                i > 0 and k == 0,
                String("segment ", i, ", upload ", k),
            )


def test_a_filter_waits_for_the_frame() raises -> None:
    var plan = _plan[FilteredBetween]()
    assert_equal(plan.pauses, 1)
    assert_equal(len(plan.segments), 2)
    assert_equal(len(plan.segments[0].draws), 1, "before the filter")
    ref after = plan.segments[1]
    assert_true(not after.clear_color)
    assert_equal(len(after.draws), 2)
    assert_true(after.draws[0].state.replaces, "the filter")
    assert_true(not after.draws[1].state.replaces, "the square after it")


def test_what_cannot_be_seen_is_not_planned() raises -> None:
    var off = _plan[Unseen[False]]()
    assert_equal(off.draw_calls(), 0)
    var outside = _plan[Unseen[True]]()
    for i in range(len(off.segments)):
        assert_equal(len(off.segments[i].uploads), 0)
    for i in range(len(outside.segments)):
        ref segment = outside.segments[i]
        assert_equal(len(segment.uploads), 0)
        for k in range(len(segment.draws)):
            assert_true(
                segment.draws[k].state.stencil != StencilUse.INSIDE,
                "drew in the clip",
            )


def test_a_filter_shades_only_its_clips_box() raises -> None:
    var plan = _plan[FilterInClip[True]]()
    assert_equal(plan.pauses, 1)
    var found = False
    for k in range(len(plan.segments)):
        ref segment = plan.segments[k]
        for i in range(len(segment.draws)):
            if segment.draws[i].state.replaces:
                found = True
                var box = _corners(segment, i)
                assert_true(box[0] <= 60 and box[2] >= 80, "the clip's columns")
                assert_true(box[1] <= 45 and box[3] >= 55, "the clip's rows")
                assert_true(box[2] - box[0] <= 30, "too wide")
                assert_true(box[3] - box[1] <= 20, "too tall")
    assert_true(found, "no filter")
    # One that nothing shows of doesn't read the frame back.
    assert_equal(_plan[FilterInClip[False]]().pauses, 0)


def test_only_a_clear_before_any_draw_is_the_segments_own() raises -> None:
    var plan = _plan[ClearAfterDrawing]()
    assert_equal(len(plan.segments), 1)
    ref segment = plan.segments[0]
    assert_equal(segment.clear_color.value(), Color.RED)
    assert_equal(len(segment.draws), 1)
    var box = _corners(segment, 0)
    assert_equal(box[2] - box[0], 100, "the second clear is a quad")


def test_a_strokes_marks_are_cleared_where_it_is() raises -> None:
    # The clear covers the stroke, not the square planned before it.
    var plan = _plan[ClippedStrokeFarFromASquare]()
    ref segment = plan.segments[0]
    var found = False
    for i in range(len(segment.draws)):
        if segment.draws[i].state.stencil == StencilUse.CLEAR_MARKS:
            found = True
            assert_true(_corners(segment, i)[0] > 50, "reaches the square")
    assert_true(found, "the marks are never cleared")


def test_a_texture_is_uploaded_once() raises -> None:
    # An image kept by the program and its glyphs stay for the next frame; a
    # curve's shadow is made for one.
    assert_equal(len(_plan[ManyImages[3]](1).segments[0].uploads), 3)
    assert_equal(len(_plan[ManyImages[3]](2).segments[0].uploads), 0)
    assert_true(len(_plan[BlurredText[False]](1).segments[0].uploads) > 0)
    assert_equal(len(_plan[BlurredText[False]](2).segments[0].uploads), 0)
    var plan = _plan[RectsAround[True, True]](2)
    assert_equal(len(plan.segments[0].uploads), 1)
    assert_equal(len(plan.released), 1)
    assert_equal(plan.released[0], plan.segments[0].uploads[0].texture)


def test_a_huge_shadows_texture_is_the_frames_size() raises -> None:
    # Each frame's image has moved past the part of its shadow the last one
    # kept, so the third makes another texture and releases the first's, with
    # the polygon's, made for the frame alone.
    var plan = _plan[HugeShadows](3)
    var made = 0
    for i in range(len(plan.segments[0].uploads)):
        ref upload = plan.segments[0].uploads[i]
        assert_true(upload.width < 400 and upload.height < 400)
        made += 1
    assert_equal(made, 2)
    assert_equal(len(plan.released), 2)


def test_a_huge_image_drawn_twice_keeps_both_shadows() raises -> None:
    # The image itself and a part of its shadow for each copy, all of which
    # the second frame draws again.
    assert_equal(len(_plan[HugeImageTwice](1).segments[0].uploads), 3)
    var plan = _plan[HugeImageTwice](2)
    assert_equal(len(plan.segments[0].uploads), 0)
    assert_equal(len(plan.released), 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
