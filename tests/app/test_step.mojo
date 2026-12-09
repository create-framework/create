# The one shared frame step, and the split it depends on.
#
# `Canvas` takes its geometry from the `Viewport` and its extent from the
# `Surface`. The windowed loop relies on exactly that: the viewport is measured
# before events, but `Window.resize` reallocates the pixel buffer after them,
# so the two can disagree for a frame. Only the surface knows how big the

# memory actually is — hence the extent must never be read off the viewport.

from std.testing import TestSuite, assert_equal

from create import *
from create.render._surface import MemorySurface
from create._native import Slot, at
from create.app._driver import _Driver, _Host
from create.app._step import step
from create.render.canvas import _PersistentCanvasState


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
    context.set_design_size(64, 64)
    context._set_viewport(start, 64, 64)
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

    Nothing here is fed by SDL — `Mouse` is a plain struct a test can fill in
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
        self.clicked = context.mouse.just_pressed()

        canvas.background(Color.RED if self.clicked else Color.BLUE)


def test_scripted_click_drives_rendering() raises -> None:
    var mem = MemorySurface(32, 32)

    var idle_context = Context()
    idle_context.set_design_size(32, 32)
    var idle_start = _PersistentCanvasState()
    idle_context._set_viewport(idle_start, 32, 32)
    var idle_program = ClickPainter(False)
    var idle_state = _step(idle_program^, idle_context, idle_start^)
    idle_state._backend[].present(mem.surface(), idle_state._view.scale)
    assert_equal(mem.pixel(16, 16), Color.BLUE)
    _ = idle_state^

    var clicked_context = Context()
    clicked_context.set_design_size(32, 32)
    var clicked_start = _PersistentCanvasState()
    clicked_context._set_viewport(clicked_start, 32, 32)
    var clicked_program = ClickPainter(False)
    clicked_context.mouse._pressed |= 1 << 1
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
        var jumped = context.actions().just_pressed("jump")
        canvas.background(Color.RED if jumped else Color.BLUE)


def test_step_reads_the_actions_before_update() raises -> None:
    var mem = MemorySurface(32, 32)
    var context = Context()
    context.set_design_size(32, 32)
    context.actions().bind("jump", Key.SPACE)
    var start = _PersistentCanvasState()
    context._set_viewport(start, 32, 32)
    context.keyboard._key_down(Key.SPACE)
    var state = _step(JumpPainter(), context, start^)
    state._backend[].present(mem.surface(), state._view.scale)
    assert_equal(mem.pixel(16, 16), Color.RED)
    _ = state^


def test_window_mode_writes_its_constant_name() raises -> None:
    assert_equal(String(WindowMode.WINDOWED), "WindowMode.WINDOWED")
    assert_equal(String(WindowMode.MAXIMIZED), "WindowMode.MAXIMIZED")
    assert_equal(String(WindowMode(99)), "WindowMode(99)")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
