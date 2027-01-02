"""The per-frame clear: its default, its opt-out, and its coalescing.

`autoclear` records a clear at the head of every frame, so an unstyled
sketch renders onto its colour scheme's background rather than onto whatever
the framebuffer happened to hold. Turning it off is what a program that accumulates ink across
frames does, and an opaque `background()` replaces the clear rather than
stacking a second full-framebuffer paint on it.
"""

from std.testing import TestSuite, assert_equal, assert_true

from create import *
from create.drawing._command import ClearPayload
from create.drawing.canvas import Canvas, _PersistentCanvasState

comptime _CLEARED = ColorScheme.light().background


struct RendersNothing(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        pass


struct NoAutoclear(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        assert_true(canvas.is_autoclear_enabled())
        canvas.disable_autoclear()
        assert_equal(canvas.is_autoclear_enabled(), False)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        pass


struct InkOnFirstFrameOnly(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0, 0), 40, 40)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        pass


struct OwnBackground(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLUE)


def test_a_frame_starts_cleared_to_the_schemes_background() raises -> None:
    var m = run_headless[RendersNothing](200, 100)
    assert_equal(m.pixel(100, 50), _CLEARED)


struct DarkFromInit(Program):
    """Switches to the dark scheme in `__init__`, and draws nothing."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.set_color_scheme(ColorScheme.dark())
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        pass


def test_a_scheme_set_in_init_clears_frame_1_to_its_background() raises -> None:
    var m = run_headless[DarkFromInit](200, 100, frames=1)
    assert_equal(m.pixel(100, 50), ColorScheme.dark().background)
    m = run_headless[DarkFromInit](200, 100, frames=2)
    assert_equal(m.pixel(100, 50), ColorScheme.dark().background)


def test_a_scheme_given_to_run_clears_to_its_background() raises -> None:
    var m = run_headless[RendersNothing](
        200, 100, color_scheme=ColorScheme.dark()
    )
    assert_equal(m.pixel(100, 50), ColorScheme.dark().background)


struct BackgroundByRole(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(ColorRole.PRIMARY_CONTAINER)


def test_a_background_by_role_takes_the_schemes_colour() raises -> None:
    var m = run_headless[BackgroundByRole](200, 100)
    assert_equal(m.pixel(100, 50), ColorScheme.light().primary_container)


def test_autoclear_off_leaves_the_buffer_untouched() raises -> None:
    # Off from `__init__` on, so not even frame 1 clears.
    var m = run_headless[NoAutoclear](200, 100)
    assert_equal(m.pixel(100, 50), Color.TRANSPARENT)


def test_autoclear_off_lets_ink_survive_later_frames() raises -> None:
    # Rendered by `__init__` only; with no clear it is still there five frames
    # on.
    var m = run_headless[InkOnFirstFrameOnly](200, 100, frames=5)
    assert_equal(m.pixel(100, 50), Color.RED)


def test_a_program_background_wins_over_the_autoclear() raises -> None:
    var m = run_headless[OwnBackground](200, 100)
    assert_equal(m.pixel(100, 50), Color.BLUE)


def test_an_opaque_background_replaces_the_autoclear() raises -> None:
    var app = App()
    var state = _PersistentCanvasState()
    app.window._set_viewport(state, 200, 100)
    var canvas = app._new_canvas(state^)
    canvas.background(Color.BLUE)
    var out = canvas^._release()
    assert_equal(len(out._backend[].buffer.commands), 1)


def test_a_translucent_background_keeps_both() raises -> None:
    # It blends with what the clear painted, so the clear has to survive.
    var app = App()
    var state = _PersistentCanvasState()
    app.window._set_viewport(state, 200, 100)
    var canvas = app._new_canvas(state^)
    canvas.background(Color(0x11, 0x11, 0x11, 24))
    var out = canvas^._release()
    assert_equal(len(out._backend[].buffer.commands), 2)


def test_autoclear_records_nothing_when_off() raises -> None:
    var app = App()
    var state = _PersistentCanvasState()
    state.autoclear = False
    app.window._set_viewport(state, 200, 100)
    var canvas = app._new_canvas(state^)
    var out = canvas^._release()
    assert_equal(len(out._backend[].buffer.commands), 0)


def _frame(mut app: App) raises -> Canvas:
    var state = _PersistentCanvasState()
    app.window._set_viewport(state, 200, 100)
    return app._new_canvas(state^)


def test_switching_off_mid_frame_takes_the_opening_clear_out() raises -> None:
    var app = App()
    var canvas = _frame(app)
    _ = canvas.color_at((0, 0))
    canvas.disable_autoclear()
    assert_true(not canvas.is_autoclear_enabled())
    var out = canvas^._release()
    assert_equal(len(out._backend[].buffer.commands), 0)
    assert_true(not out.autoclear, "lasts into later frames")


def test_switching_off_keeps_an_opaque_background() raises -> None:
    var app = App()
    var canvas = _frame(app)
    canvas.background(Color.BLUE)
    canvas.disable_autoclear()
    var out = canvas^._release()
    assert_equal(len(out._backend[].buffer.commands), 1)
    assert_true(out._backend[].buffer.commands[0].payload.isa[ClearPayload]())


def test_switching_off_then_on_again_clears_once() raises -> None:
    var app = App()
    var canvas = _frame(app)
    canvas.set_autoclear_enabled(False)
    canvas.set_autoclear_enabled(True)
    canvas.set_autoclear_enabled(True)
    var out = canvas^._release()
    assert_equal(len(out._backend[].buffer.commands), 1)
    assert_true(out._backend[].buffer.commands[0].payload.isa[ClearPayload]())


def test_enable_autoclear_brings_back_the_clear() raises -> None:
    var app = App()
    var canvas = _frame(app)
    canvas.disable_autoclear()
    assert_true(not canvas.is_autoclear_enabled())
    canvas.enable_autoclear()
    assert_true(canvas.is_autoclear_enabled())
    var out = canvas^._release()
    assert_equal(len(out._backend[].buffer.commands), 1)
    assert_true(out._backend[].buffer.commands[0].payload.isa[ClearPayload]())


def test_switching_on_mid_frame_clears_under_what_is_drawn() raises -> None:
    var app = App()
    var state = _PersistentCanvasState()
    state.autoclear = False
    app.window._set_viewport(state, 200, 100)
    var canvas = app._new_canvas(state^)
    with canvas.style(fill=Color.RED, stroke_enabled=False):
        canvas.rectangle((0, 0), 20, 20)
    canvas.enable_autoclear()
    assert_equal(canvas.color_at((0, 0)), Color.RED)
    assert_equal(canvas.color_at((50, 0)), _CLEARED)


def _commands_after_background(gradient: Gradient) raises -> Int:
    var app = App()
    var state = _PersistentCanvasState()
    app.window._set_viewport(state, 200, 100)
    var canvas = app._new_canvas(state^)
    canvas.background(gradient)
    var out = canvas^._release()
    return len(out._backend[].buffer.commands)


def test_an_opaque_gradient_background_replaces_the_autoclear() raises -> None:
    assert_equal(
        _commands_after_background(Gradient.linear(Color.RED, Color.BLUE)), 1
    )


def test_a_translucent_gradient_background_keeps_both() raises -> None:
    # One translucent stop is enough: somewhere, the clear shows through.
    assert_equal(
        _commands_after_background(
            Gradient.linear(Color.RED, Color.BLUE.with(alpha=254))
        ),
        2,
    )


struct Dots(Program):
    """Autoclear off from `__init__`; one dot per `update`, each further right.
    """

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.background(Color.BLACK)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        with canvas.style(fill=Color.RED, stroke_enabled=False):
            canvas.rectangle((app.time.frame_count() * 20 - 60, 0), 10, 10)


def test_ink_from_every_frame_accumulates() raises -> None:
    # Frames 2, 3, and 4 put dots at x = -20, 0, and 20 (pixels 80, 100, 120).
    var m = run_headless[Dots](200, 100, 4, antialiasing=Antialiasing.OFF)
    assert_equal(m.pixel(80, 50), Color.RED)
    assert_equal(m.pixel(100, 50), Color.RED)
    assert_equal(m.pixel(120, 50), Color.RED)
    assert_equal(m.pixel(150, 50), Color.BLACK)


struct OffPartway(Program):
    """Red in `__init__`; frame 2's `update` switches the clear off after
    reading."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() != 2:
            return
        assert_equal(canvas.color_at((0, 0)), _CLEARED, "cleared so far")
        canvas.disable_autoclear()
        # The read is replayed, not cached: this frame no longer clears.
        assert_true(canvas.color_at((0, 0)) != _CLEARED, "read again")


def test_switching_off_partway_through_keeps_the_last_frame() raises -> None:
    var m = run_headless[OffPartway](200, 100, 2)
    assert_equal(m.pixel(100, 50), Color.RED)


def test_clear_inside_a_clip_clears_the_whole_frame() raises -> None:
    var app = App()
    var canvas = _frame(app)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    canvas.rectangle((0, 0), 200, 100)
    with canvas.clip(Rectangle((0, 0), 20, 20)):
        canvas.clear()
        canvas.rectangle((0, 0), 60, 60)
    assert_equal(canvas.color_at((0, 0)), Color.RED)
    assert_equal(canvas.color_at((20, 0)), _CLEARED, "still clipped")
    assert_equal(canvas.color_at((60, 0)), _CLEARED)
    var out = canvas^._release()
    ref buffer = out._backend[].buffer
    assert_equal(buffer.commands[0].clip, 0)
    assert_true(buffer.autoclear_head)


struct HairlineThenReads(Program):
    """With the autoclear off: in `__init__`, black over one window pixel's
    width on white, in a window of two pixels to the unit."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.background(Color.WHITE)
        with canvas.style(fill=Color.BLACK, stroke_enabled=False):
            canvas.rectangle((0.25, 0), 0.5, 50)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 2:
            var read = canvas.color_at((0.5, 0))
            assert_true(abs(Int(read.red) - 128) <= 1, String(read))
            assert_equal(canvas.snapshot().pixel(50, 25), read)
            assert_equal(
                canvas.snapshot(pixel_scale=2).pixel(100, 50), Color.BLACK
            )


def test_a_read_averages_the_last_frames_pixels() raises -> None:
    _ = run_headless[HairlineThenReads](
        100, 50, 2, window_size=(200, 100), antialiasing=Antialiasing.OFF
    )


struct HalvesThenReads(Program):
    """With the autoclear off: in `__init__`, black on the right half of
    white, read at two pixels to the window's one."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.background(Color.WHITE)
        with canvas.style(fill=Color.BLACK, stroke_enabled=False):
            canvas.rectangle((25, 0), 50, 50)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() != 2:
            return
        # A quarter of the way from a white pixel's centre to a black one's.
        var smooth = canvas.snapshot(pixel_scale=2).pixel(99, 50)
        assert_true(abs(Int(smooth.red) - 191) <= 1, String(smooth))
        canvas.image_scaling(ImageScaling.SHARP)
        var sharp = canvas.snapshot(pixel_scale=2)
        assert_equal(sharp.pixel(99, 50), Color.WHITE)
        assert_equal(sharp.pixel(100, 50), Color.BLACK)


def test_a_larger_read_enlarges_the_last_frame_by_the_style() raises -> None:
    _ = run_headless[HalvesThenReads](100, 50, 2, antialiasing=Antialiasing.OFF)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
