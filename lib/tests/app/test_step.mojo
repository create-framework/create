# The one shared frame step, and the split it depends on.
#
# `Canvas` takes its geometry from the `Viewport` and its extent from the
# `Surface`. The windowed loop relies on exactly that: the viewport is measured
# before events, but `CPUWindow.resize` reallocates the pixel buffer after them,
# so the two can disagree for a frame. Only the surface knows how big the

# memory actually is — hence the extent must never be read off the viewport.

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create.drawing._surface import MemorySurface
from create._native import Slot, at
from create.app._driver import _Driver, _Host
from create.app._step import step
from create.drawing.canvas import _PersistentCanvasState


@fieldwise_init
struct Painter(Program):
    var _unused: Int

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Painter:
        return Painter(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.background(Color.BLUE)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0.0, 0.0), 10.0, 10.0)


def _step[
    P: Program
](
    var program: P, mut context: Context, var state: _PersistentCanvasState
) raises -> _PersistentCanvasState:
    """`step` for `program`, through a `_Driver` as the library's loops call
    it."""
    var host = Slot(_Host[P]())
    at[_Host[P]](host.address()).program = program^
    var driver = _Driver.of[P](host.address())
    var stepped = step(driver, context, state^)
    _ = driver^
    _ = host^
    return stepped^


def _mismatched() raises -> MemorySurface:
    """One frame where the surface is larger than the viewport was measured for.

    64x64 viewport, 200x200 buffer — the shape a grown window produces between
    the measurement and the resize.
    """
    var start = _PersistentCanvasState()
    var context = Context()
    context.window.set_design_size(64, 64)
    context.window._set_viewport(start, 64, 64)
    var program = Painter(0)
    var mem = MemorySurface(200, 200)
    var state = _step(program^, context, start^)
    state._backend[].present(mem.surface(), state._view.scale)
    _ = state^
    return mem^


def test_extent_comes_from_the_surface() raises -> None:
    # The far corner is outside what the viewport describes but inside the
    # buffer, so it must still be painted. Reading the extent off the viewport
    # would leave it at the zero fill.
    var m = _mismatched()
    assert_equal(m.pixel(199, 199), Color.BLUE)
    assert_equal(m.pixel(0, 0), Color.BLUE)


def test_geometry_comes_from_the_viewport() raises -> None:
    # Geometry does not follow the surface: the origin stays at the centre of
    # the 64x64 viewport, pixel (32, 32), not at the centre of the buffer. This
    # is the one-frame lag between mapping and framebuffer, and it is why the
    # windowed loop must still pass an honest extent — a wrong extent is
    # memory corruption, a lagging mapping is one crooked frame.
    var m = _mismatched()
    assert_equal(m.pixel(32, 32), Color.RED)
    assert_equal(m.pixel(100, 100), Color.BLUE)


@fieldwise_init
struct ClickPainter(Program):
    """Paints red the frame the mouse is pressed, blue otherwise.

    Nothing here is fed by SDL — `Input` is a plain struct a test can fill in
    and hand straight to `step`, unlike the removed per-event callbacks,
    which only the run loop could ever fire. This is what makes click-driven
    behaviour assertable the same way the pixel tests already assert on
    rendering.
    """

    var clicked: Bool

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> ClickPainter:
        return ClickPainter(False)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        self.clicked = context.input.just_pressed(Mouse.LEFT)

        canvas.background(Color.RED if self.clicked else Color.BLUE)


def test_scripted_click_drives_rendering() raises -> None:
    var mem = MemorySurface(32, 32)

    var idle_context = Context()
    idle_context.window.set_design_size(32, 32)
    var idle_start = _PersistentCanvasState()
    idle_context.window._set_viewport(idle_start, 32, 32)
    var idle_program = ClickPainter(False)
    var idle_state = _step(idle_program^, idle_context, idle_start^)
    idle_state._backend[].present(mem.surface(), idle_state._view.scale)
    assert_equal(mem.pixel(16, 16), Color.BLUE)
    _ = idle_state^

    var clicked_context = Context()
    clicked_context.window.set_design_size(32, 32)
    var clicked_start = _PersistentCanvasState()
    clicked_context.window._set_viewport(clicked_start, 32, 32)
    var clicked_program = ClickPainter(False)
    clicked_context.input._mouse._just_pressed |= 1 << 1
    var clicked_state = _step(clicked_program^, clicked_context, clicked_start^)
    clicked_state._backend[].present(mem.surface(), clicked_state._view.scale)
    assert_equal(mem.pixel(16, 16), Color.RED)
    _ = clicked_state^


@fieldwise_init
struct JumpPainter(Program):
    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> JumpPainter:
        return JumpPainter()

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        var jumped = context.input.just_pressed("jump")
        canvas.background(Color.RED if jumped else Color.BLUE)


def test_step_reads_the_actions_before_update() raises -> None:
    var mem = MemorySurface(32, 32)
    var context = Context()
    context.window.set_design_size(32, 32)
    context.input.bind("jump", Key.SPACE)
    var start = _PersistentCanvasState()
    context.window._set_viewport(start, 32, 32)
    context.input._key_down(Key.SPACE)
    var state = _step(JumpPainter(), context, start^)
    state._backend[].present(mem.surface(), state._view.scale)
    assert_equal(mem.pixel(16, 16), Color.RED)
    _ = state^


@fieldwise_init
struct Idle(Program):
    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Idle:
        return Idle()

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        pass


@fieldwise_init
struct UsesKeys(Program):
    """Acts on the frame's keys, as a text field does with Escape."""

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> UsesKeys:
        return UsesKeys()

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        context.input._use_keys()


def _frame_with(mut context: Context, *keys: Key) raises:
    """One frame of `Idle` with `keys` pressed in it, in order, as the loop
    runs it: new edges, the events, then `step`."""
    context._new_input_frame()
    context._count_frame()
    for key in keys:
        context.input._key_down(key)
    var start = _PersistentCanvasState()
    context.window._set_viewport(start, 32, 32)
    var state = _step(Idle(), context, start^)
    _ = state^
    for key in keys:
        context.input._key_up(key)


def _context() -> Context:
    var context = Context()
    context.window.set_design_size(32, 32)
    return context^


def test_f11_switches_full_screen_and_back() raises -> None:
    var context = _context()
    _frame_with(context, Key.F11)
    assert_equal(context.window.mode(), WindowMode.FULLSCREEN)
    _frame_with(context, Key.F11)
    assert_equal(context.window.mode(), WindowMode.WINDOWED)


def test_alt_enter_switches_full_screen() raises -> None:
    var context = _context()
    _frame_with(context, Key.LEFT_ALT, Key.ENTER)
    assert_equal(context.window.mode(), WindowMode.FULLSCREEN)


def test_full_screen_returns_to_the_mode_it_was_in() raises -> None:
    var context = _context()
    context.window.set_mode(WindowMode.MAXIMIZED)
    _frame_with(context, Key.F11)
    _frame_with(context, Key.F11)
    assert_equal(context.window.mode(), WindowMode.MAXIMIZED)


def test_full_screen_can_be_unbound_or_rebound() raises -> None:
    var context = _context()
    context.input.unbind(Action.FULLSCREEN)
    _frame_with(context, Key.F11)
    assert_equal(context.window.mode(), WindowMode.WINDOWED)
    context.input.bind(Action.FULLSCREEN, Key.F12)
    _frame_with(context, Key.F12)
    assert_equal(context.window.mode(), WindowMode.FULLSCREEN)


def test_quit_is_unbound_until_the_program_binds_it() raises -> None:
    var context = _context()
    _frame_with(context, Key.ESCAPE)
    assert_false(context.window._closing)
    context.input.bind(Action.QUIT, Key.ESCAPE)
    _frame_with(context, Key.ESCAPE)
    assert_true(context.window._closing)


def test_built_ins_are_quiet_while_text_is_typed() raises -> None:
    var context = _context()
    context.input.bind(Action.QUIT, Key.ESCAPE)
    context.input.enable_text_input()
    _frame_with(context, Key.F11)
    _frame_with(context, Key.ESCAPE)
    assert_equal(context.window.mode(), WindowMode.WINDOWED)
    assert_false(context.window._closing)


def test_built_ins_act_while_a_ui_holds_the_keyboard() raises -> None:
    # A button focused from the keyboard holds the claim, but uses neither
    # key, so both still act.
    var context = _context()
    context.input.bind(Action.QUIT, Key.ESCAPE)
    context.input._keyboard._claim.claim(1, context.time.frame_count() + 1)
    _frame_with(context, Key.F11)
    assert_equal(context.window.mode(), WindowMode.FULLSCREEN)
    context.input._keyboard._claim.claim(1, context.time.frame_count() + 1)
    _frame_with(context, Key.ESCAPE)
    assert_true(context.window._closing)


def test_built_ins_are_quiet_on_a_key_a_widget_used() raises -> None:
    var context = _context()
    context.input.bind(Action.QUIT, Key.ESCAPE)
    context._new_input_frame()
    context._count_frame()
    context.input._key_down(Key.ESCAPE)
    var start = _PersistentCanvasState()
    context.window._set_viewport(start, 32, 32)
    var state = _step(UsesKeys(), context, start^)
    _ = state^
    assert_false(context.window._closing)


def test_full_screen_returns_to_the_mode_the_program_left() raises -> None:
    var context = _context()
    context.window.set_mode(WindowMode.MAXIMIZED)
    context.window.set_mode(WindowMode.FULLSCREEN)
    _frame_with(context, Key.F11)
    assert_equal(context.window.mode(), WindowMode.MAXIMIZED)


def test_any_players_quit_quits() raises -> None:
    var context = _context()
    context.input._gamepads._connect(7, "Test pad")
    context.input._gamepads._connect(8, "Test pad")
    context.input.bind(Action.QUIT, Gamepad.START, player=1)
    context._new_input_frame()
    context._count_frame()
    context.input._gamepads._button_down(8, Gamepad.START)
    var start = _PersistentCanvasState()
    context.window._set_viewport(start, 32, 32)
    var state = _step(Idle(), context, start^)
    _ = state^
    assert_true(context.window._closing)


def test_window_mode_writes_its_constant_name() raises -> None:
    assert_equal(String(WindowMode.WINDOWED), "WindowMode.WINDOWED")
    assert_equal(String(WindowMode.MAXIMIZED), "WindowMode.MAXIMIZED")
    assert_equal(String(WindowMode(99)), "WindowMode(99)")


@fieldwise_init
struct Quiet(Program):
    """Does one thing in `update`, or nothing, by `kind`."""

    var kind: Int

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Quiet:
        return Quiet(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        if self.kind == 1:
            canvas.circle((0, 0), 5)
        elif self.kind == 2:
            canvas.background(Color.BLUE)
        elif self.kind == 3:
            canvas.set_antialiasing(Antialiasing.OFF)
        elif self.kind == 4:
            context.window.set_letterbox_color(Color.RED)
        elif self.kind == 5:
            context.window.set_letterbox_color(context.window.letterbox_color())
        elif self.kind == 6:
            canvas.save_screenshot("never-written.png")
        elif self.kind == 7:
            canvas.disable_autoclear()


def _drew(kind: Int) raises -> Bool:
    var start = _PersistentCanvasState()
    var context = Context()
    context.window.set_design_size(64, 32)
    # a scaled viewport, so the frame records a letterbox
    context.window._set_viewport(start, 64, 64)
    var state = _step(Quiet(kind), context, start^)
    return state.drew


def test_a_frame_that_records_nothing_drew_nothing() raises -> None:
    # The autoclear and the letterbox are the frame's, not the program's.
    assert_false(_drew(0))


def test_drawing_and_frame_settings_count_as_drawing() raises -> None:
    assert_true(_drew(1))  # a shape
    assert_true(_drew(2))  # the background
    assert_true(_drew(3))  # the antialiasing
    assert_true(_drew(4))  # a new letterbox colour
    assert_true(_drew(6))  # a screenshot to take
    assert_true(_drew(7))  # the autoclear switched


def test_setting_the_letterbox_colour_it_has_draws_nothing() raises -> None:
    assert_false(_drew(5))


def test_a_kept_frame_leaves_the_last_image() raises -> None:
    var start = _PersistentCanvasState()
    var context = Context()
    context.window.set_design_size(64, 64)
    context.window._set_viewport(start, 64, 64)
    var mem = MemorySurface(64, 64)
    var state = _step(Painter(0), context, start^)
    state._backend[].present(mem.surface(), state._view.scale)
    state = _step(Quiet(0), context, state^)
    state._backend[]._keep_last_frame()
    state._backend[].present(mem.surface(), state._view.scale)
    assert_equal(mem.pixel(32, 32), Color.RED)
    assert_equal(mem.pixel(0, 0), Color.BLUE)


def test_a_frame_not_kept_is_cleared() raises -> None:
    # The same frames without keeping: the autoclear paints over the last.
    var start = _PersistentCanvasState()
    var context = Context()
    context.window.set_design_size(64, 64)
    context.window._set_viewport(start, 64, 64)
    var mem = MemorySurface(64, 64)
    var state = _step(Painter(0), context, start^)
    state._backend[].present(mem.surface(), state._view.scale)
    state = _step(Quiet(0), context, state^)
    state._backend[].present(mem.surface(), state._view.scale)
    assert_true(mem.pixel(0, 0) != Color.BLUE)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
