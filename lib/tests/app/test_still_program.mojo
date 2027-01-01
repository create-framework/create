# A program without an `update` keeps what `__init__` drew on screen: every
# frame shows it, on both backends, at whatever size the window has.

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create._native import Slot
from create.app._driver import _Driver, _Host
from create.app._step import first_step, step
from create.drawing._surface import MemorySurface
from create.drawing.canvas import _PersistentCanvasState


struct Still(Program):
    """A red square at the centre, and a blue one left of it, clipped to its
    upper half."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0, 0), 20, 20)
        with canvas.clip(Rectangle((-30, 5), 10, 10)):
            canvas.fill(Color.BLUE)
            canvas.rectangle((-30, 0), 10, 20)


struct StillWithoutAutoclear(Program):
    """A translucent square, which would darken if it were drawn over
    itself."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.disable_stroke()
        canvas.fill(Color.RED.with(alpha=100))
        canvas.rectangle((0, 0), 20, 20)


struct StillImage(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.image(Image.solid(20, 20, Color.RED), (0, 0))


struct StillImageFill(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_stroke()
        canvas.fill(Pattern(Image.solid(4, 4, Color.RED), width=5))
        canvas.rectangle((0, 0), 20, 20)


struct ExtendsInInit(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        app.window.set_autoscale(Autoscale.EXTEND)
        canvas.background(Color.BLUE)


struct Empty(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass


@fieldwise_init
struct Stripes(Shader):
    var count: Float32

    def color(self, pixel: Pixel) -> Color32:
        return Color32.MAGENTA.lerp(
            Color32.CYAN, pixel.local.x * self.count % 1
        )


struct Everything[resized: Bool](Program):
    """One of each kind of drawing. If `resized`, it is drawn at one pixel to
    the unit, and scaled to the window from frame 2."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        comptime if Self.resized:
            app.window.set_autoscale(Autoscale.FIT)
        canvas.background(Color.WHITE)
        with canvas.transform():
            canvas.translate(Vector(-50, 40))
            canvas.rotate(0.4)
            canvas.fill(Gradient.linear(Color.RED, Color.YELLOW))
            canvas.stroke(Color.BLUE, thickness=4)
            canvas.rectangle((0, 0), 50, 30)
        canvas.fill(Stripes(3))
        canvas.circle((50, 40), 25)
        with canvas.style(fill=Color.GREEN):
            canvas.shadow(offset=Vector(4, -4), blur=6)
            canvas.circle((-50, -40), 18)
        with canvas.clip(Rectangle((50, -40), 30, 30)):
            canvas.image(Image.solid(8, 8, Color.MAGENTA), (40, -40), 40, 20)
        canvas.line((-90, 0), (90, 5))
        canvas.font_size(24)
        canvas.text("Still", (0, -10))


@fieldwise_init
struct Shade(Shader):
    """Darkens what is drawn from left to right, across the whole screen."""

    def color(self, pixel: Pixel) -> Color32:
        return pixel.color.lerp(Color32.BLACK, pixel.local.x * 0.5)


struct Papered[resized: Bool](Program):
    """An image covering the screen, under shapes filled with an image and
    with a pattern. If `resized`, it is 20 times larger from frame 2."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        comptime if Self.resized:
            app.window.set_design_size(16, 9)
        canvas.background(Image.solid(4, 4, Color.GREEN))
        canvas.disable_stroke()
        canvas.fill(Pattern(Image.solid(4, 4, Color.RED), width=2))
        canvas.draw(Ellipse((-4, 0), 5, 3, rotation=0.5))
        canvas.fill(Image.solid(4, 4, Color.BLUE))
        canvas.draw(Capsule((3, -1), (5, 1), 1))


struct Curved[resized: Bool](Program):
    """The shapes flattened as they are recorded, filled and as clips, over a
    gradient that spans the screen and under a filter that does. If
    `resized`, `__init__` sets the design size, so frame 1 records it at one
    pixel to the unit, and it is 20 times larger from frame 2."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        comptime if Self.resized:
            app.window.set_design_size(16, 9)
        canvas.background(Gradient.linear(Color.RED, Color.YELLOW))
        canvas.disable_stroke()
        canvas.fill(Color.BLUE)
        canvas.draw(Ellipse((-5, 2), 5, 3, rotation=0.5))
        canvas.draw(Capsule((-1, 2), (1, 3), 1))
        canvas.draw(Sector((5, 2), 2, 0.3, 4, corner_radius=0.4))
        canvas.draw(Polygon([(-7, -4), (-3, -4), (-5, -1)], corner_radius=0.8))
        canvas.draw(Shape(Circle((0, -2), 1.8)))
        with canvas.clip(Ellipse((5, -2), 5, 3)):
            canvas.background(Color.GREEN)
        canvas.filter(Shade())


def _differing(a: Image, b: Image) raises -> Int:
    """How many pixels of two images of the same size differ by more than
    rounding."""
    assert_equal(a.width(), b.width())
    assert_equal(a.height(), b.height())
    var differing = 0
    for y in range(a.height()):
        for x in range(a.width()):
            var p = a.pixel(x, y)
            var q = b.pixel(x, y)
            if (
                abs(Int(p.red) - Int(q.red)) > 2
                or abs(Int(p.green) - Int(q.green)) > 2
                or abs(Int(p.blue) - Int(q.blue)) > 2
            ):
                differing += 1
    return differing


def _check_curved(backend: RenderBackend) raises:
    """Curves are as smooth, and a background and a filter span the screen,
    as in the picture drawn at the final size to begin with."""
    var resized = run_headless[Curved[True]](
        width=320, height=180, frames=2, backend=backend
    )
    var drawn = run_headless[Curved[False]](
        width=16, height=9, frames=1, window_size=(320, 180), backend=backend
    )
    var differing = _differing(resized, drawn)
    assert_true(differing < 20, String(differing, " pixels differ"))


def _check_papered(backend: RenderBackend) raises:
    """An image background covers the new screen, and shapes filled with an
    image are as smooth as those drawn at the final size to begin with."""
    var resized = run_headless[Papered[True]](
        width=320, height=180, frames=2, backend=backend
    )
    var drawn = run_headless[Papered[False]](
        width=16, height=9, frames=1, window_size=(320, 180), backend=backend
    )
    assert_equal(resized.pixel(2, 2), Color.GREEN)
    var differing = _differing(resized, drawn)
    assert_true(differing < 20, String(differing, " pixels differ"))


def _check_resized(backend: RenderBackend) raises:
    """The picture scaled to twice its size at frame 2 is the picture drawn
    at that size to begin with, but for rounding."""
    var resized = run_headless[Everything[True]](
        width=200,
        height=150,
        frames=2,
        window_size=(400, 300),
        backend=backend,
        autoscale=Autoscale.OFF,
    )
    var drawn = run_headless[Everything[False]](
        width=200, height=150, frames=1, window_size=(400, 300), backend=backend
    )
    var differing = _differing(resized, drawn)
    # A pixel on a hard edge, such as a stripe's, may round the other way.
    assert_true(differing < 60, String(differing, " pixels differ"))


def _check_still(m: Image, name: String) raises:
    var background = ColorScheme.light().background
    assert_equal(m.pixel(50, 50), Color.RED, name)
    assert_equal(m.pixel(5, 5), background, name)
    assert_equal(m.pixel(20, 45), Color.BLUE, name)
    assert_equal(m.pixel(20, 55), background, name)


def test_every_frame_shows_what_init_drew() raises -> None:
    for frames in range(1, 4):
        var m = run_headless[Still](width=100, height=100, frames=frames)
        _check_still(m, String("frame ", frames))


def test_every_frame_shows_what_init_drew_on_the_gpu() raises -> None:
    for frames in range(1, 4):
        var m: Image
        try:
            m = run_headless[Still](
                width=100, height=100, frames=frames, backend=RenderBackend.GPU
            )
        except e:
            print("SKIP — no GPU device:", e)
            return
        _check_still(m, String("frame ", frames))


def test_a_still_picture_is_cleared_with_the_autoclear_off() raises -> None:
    var first = run_headless[StillWithoutAutoclear](
        width=100, height=100, frames=1
    )
    var later = run_headless[StillWithoutAutoclear](
        width=100, height=100, frames=5
    )
    assert_equal(first.pixel(5, 5), ColorScheme.light().background)
    assert_equal(later.pixel(5, 5), first.pixel(5, 5))
    assert_equal(later.pixel(50, 50), first.pixel(50, 50))


def test_a_still_pictures_image_never_expires() raises -> None:
    # Interned images unused for 120 frames are dropped.
    var m = run_headless[StillImage](width=40, height=40, frames=130)
    assert_equal(m.pixel(20, 20), Color.RED)


def test_a_still_pictures_image_fill_never_expires_on_the_gpu() raises -> None:
    # The CPU replay reads a fill's pixels from the command itself.
    try:
        _ = run_headless[Still](
            width=10, height=10, frames=1, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    var m = run_headless[StillImageFill](
        width=40, height=40, frames=130, backend=RenderBackend.GPU
    )
    assert_equal(m.pixel(20, 20), Color.RED)


def test_image_fills_are_redrawn_at_the_new_size() raises -> None:
    _check_papered(RenderBackend.CPU)


def test_the_gpu_redraws_image_fills_at_the_new_size() raises -> None:
    try:
        _ = run_headless[Still](
            width=10, height=10, frames=1, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _check_papered(RenderBackend.GPU)


def test_the_autoscale_init_sets_applies_to_the_picture() raises -> None:
    var m = run_headless[ExtendsInInit](
        width=100, height=50, frames=2, window_size=(100, 100)
    )
    assert_equal(m.pixel(50, 5), Color.BLUE)


def test_a_program_that_draws_nothing_shows_the_background() raises -> None:
    var m = run_headless[Empty](width=10, height=10, frames=2)
    assert_equal(m.pixel(5, 5), ColorScheme.light().background)


def test_every_kind_of_drawing_is_redrawn_at_the_new_size() raises -> None:
    _check_resized(RenderBackend.CPU)


def test_the_gpu_redraws_every_kind_at_the_new_size() raises -> None:
    try:
        _ = run_headless[Still](
            width=10, height=10, frames=1, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _check_resized(RenderBackend.GPU)


def test_curves_and_full_screen_paint_are_redrawn_at_the_new_size() raises:
    _check_curved(RenderBackend.CPU)


def test_the_gpu_redraws_curves_and_full_screen_paint() raises -> None:
    try:
        _ = run_headless[Still](
            width=10, height=10, frames=1, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _check_curved(RenderBackend.GPU)


def test_an_image_outlasts_presents_that_only_show_the_kept_frame() raises:
    # As a windowed loop does when the window is uncovered again and again:
    # the last frame is kept, and presented with nothing recorded.
    var state = _PersistentCanvasState()
    var app = App()
    app.window.set_design_size(40, 40)
    app.window._set_viewport(state, 40, 40)
    var host = Slot(_Host[StillImage]())
    var driver = _Driver.of[StillImage](host.address())
    first_step(driver, app, state)
    var small = MemorySurface(40, 40)
    state._backend[].present(small.surface(), state._view.scale)
    for _ in range(130):
        state._backend[]._keep_last_frame()
        state._backend[].present(small.surface(), state._view.scale)

    app.window._set_viewport(state, 80, 80)
    app.time._redraw_needed = True
    app._advance_frame(16_000_000)
    state = step(driver, app, state^)
    var large = MemorySurface(80, 80)
    state._backend[].present(large.surface(), state._view.scale)
    assert_equal(large.pixel(22, 40), Color.RED)
    _ = state^
    _ = driver^
    _ = host^


def test_only_drawing_makes_a_picture() raises -> None:
    # Settings record a change to the frame, but leave the window empty, so
    # the warning for a program that draws nothing must still be printed.
    var app = App()
    app.window.set_design_size(20, 20)
    var state = _PersistentCanvasState()
    app.window._set_viewport(state, 20, 20)
    var canvas = app._new_canvas(state^)
    assert_true(canvas._is_empty(), "the opening clear")
    canvas.set_color_scheme(ColorScheme.dark())
    assert_true(canvas._is_empty(), "a colour scheme")
    canvas.set_antialiasing(Antialiasing.OFF)
    assert_true(canvas._is_empty(), "the antialiasing")
    canvas.disable_autoclear()
    assert_true(canvas._is_empty(), "the autoclear off")
    canvas.enable_autoclear()
    assert_true(canvas._is_empty(), "the autoclear on again")
    canvas.background(Color.RED)
    assert_false(canvas._is_empty(), "a background")
    canvas.clear()
    assert_true(canvas._is_empty(), "everything cleared")
    canvas.circle((0, 0), 5)
    assert_false(canvas._is_empty(), "a shape")
    _ = canvas^._release()


def test_a_setting_made_in_init_runs_frame_2_at_once() raises -> None:
    var state = _PersistentCanvasState()
    var app = App()
    app.window.set_design_size(100, 100)
    app.window._set_viewport(state, 100, 100)
    var host = Slot(_Host[ExtendsInInit]())
    var driver = _Driver.of[ExtendsInInit](host.address())
    first_step(driver, app, state)
    assert_true(app.window._needs_remap(), "frame 2 applies the autoscale")
    app._advance_frame(16_000_000)
    state = step(driver, app, state^)
    assert_false(app.window._needs_remap(), "then the loop waits")
    _ = state^
    _ = driver^
    _ = host^


def test_a_resize_draws_the_picture_at_the_new_size() raises -> None:
    # As a windowed loop runs it: frame 1 at 100x100, a frame for an event,
    # which keeps the image, then one after the window has grown to 200x240.
    var state = _PersistentCanvasState()
    var app = App()
    app.window.set_design_size(100, 100)
    app.window._set_viewport(state, 100, 100)
    var host = Slot(_Host[Still]())
    var driver = _Driver.of[Still](host.address())
    first_step(driver, app, state)
    var small = MemorySurface(100, 100)
    state._backend[].present(small.surface(), state._view.scale)
    assert_equal(app.time.frame_mode(), FrameMode.CONTINUOUS)
    assert_true(Bool(app.time._wake_time(False)), "the loop waits")
    assert_false(app.window._needs_remap())

    app._advance_frame(16_000_000)
    state = step(driver, app, state^)
    assert_true(Bool(app.time._wake_time(False)), "it waits again")
    assert_true(app.time._keeps_last_image(state.drew, False))
    state._backend[]._keep_last_frame()

    app.window._set_viewport(state, 200, 240)
    app.time._redraw_needed = True
    app._advance_frame(32_000_000)
    state = step(driver, app, state^)
    assert_false(app.time._keeps_last_image(state.drew, False))
    var large = MemorySurface(200, 240)
    state._backend[].present(large.surface(), state._view.scale)
    # Twice the size, with 20 rows of letterbox above and below.
    assert_equal(large.pixel(100, 120), Color.RED)
    assert_equal(large.pixel(82, 102), Color.RED)
    assert_equal(large.pixel(78, 120), ColorScheme.light().background)
    assert_equal(large.pixel(40, 110), Color.BLUE)
    assert_equal(large.pixel(40, 130), ColorScheme.light().background)
    assert_equal(large.pixel(100, 10), Color.BLACK)
    _ = state^
    _ = driver^
    _ = host^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
