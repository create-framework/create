# A frame drawn at a lower pixel density on the GPU backend: drawn at its own
# size, stretched over the larger drawable, and read back at its own size, as
# the CPU backend's buffer is. Skips with no GL context, same as the parity
# test.

from std.testing import TestSuite, assert_equal, assert_true

from create.app._window import GLWindow

from create import *
from create._native import Slot
from create.app._driver import _Driver, _Host
from create.app._step import first_step
from create.drawing._gl import (
    GL,
    GL_DRAW_FRAMEBUFFER_BINDING,
    GL_READ_FRAMEBUFFER,
    GL_READ_FRAMEBUFFER_BINDING,
)
from create.drawing._gl_backend import GLRenderer
from create.drawing._gl_target import _GLTarget
from create.drawing._surface import MemorySurface
from create.drawing.canvas import _PersistentCanvasState


@fieldwise_init
struct Halves(Program):
    """Red on the left half, blue on the right."""

    var _unused: Int

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Halves:
        canvas.background(Color.RED)
        with canvas.style(fill=Color.BLUE, stroke_enabled=False):
            canvas.rectangle((8, 0), 16, 32)
        return Halves(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        pass


def _stretched(
    antialiasing: Antialiasing, mut drawable: MemorySurface
) raises -> MemorySurface:
    """`Halves` drawn as a 32 x 32 frame and stretched over a 64 x 64
    drawable: the frame read back, and the drawable read into
    `drawable`."""
    var target = _GLTarget(GL(), 64, 64)
    var gl = GLRenderer()
    var state = _PersistentCanvasState()
    state._backend[].antialiasing = antialiasing
    var context = Context()
    context.window.set_design_size(32, 32)
    context.window._set_viewport(state, 32, 32)
    var host = Slot(_Host[Halves]())
    var program = _Driver.of[Halves](host.address())
    first_step(program, context, state)
    state._backend[].present_gpu(
        gl, 32, 32, state._view.scale, drawable=(64, 64)
    )
    # Both bindings are left on the destination, stretched or not.
    assert_equal(
        target.gl.read_int(GL_READ_FRAMEBUFFER_BINDING), Int(target.fbo)
    )
    assert_equal(
        target.gl.read_int(GL_DRAW_FRAMEBUFFER_BINDING), Int(target.fbo)
    )
    var frame = MemorySurface(32, 32)
    frame.data = gl.read_frame(32, 32)
    assert_equal(
        target.gl.read_int(GL_READ_FRAMEBUFFER_BINDING), Int(target.fbo)
    )
    drawable.data = gl.read_bound(64, 64)
    # Unstretched, the resolve target is freed: nothing uses it.
    state._backend[].present_gpu(gl, 64, 64, state._view.scale)
    assert_true(not gl.resolved)
    _ = state^
    _ = program^
    _ = host^
    _ = gl^
    _ = target^
    return frame^


def test_a_smaller_frame_is_stretched_over_the_drawable() raises -> None:
    var win: GLWindow
    try:
        win = GLWindow("gl_pixel_density", 64, 64, offscreen=True)
    except e:
        print("SKIP — no GL context:", e)
        return
    for level in [Antialiasing.OFF, Antialiasing.MEDIUM]:
        var drawable = MemorySurface(64, 64)
        var frame = _stretched(level, drawable)
        # The frame at its own size, for a screenshot or a read.
        assert_equal(frame.pixel(4, 16), Color.RED, String(level))
        assert_equal(frame.pixel(28, 16), Color.BLUE, String(level))
        # Stretched to the drawable's edges.
        assert_equal(drawable.pixel(2, 32), Color.RED, String(level))
        assert_equal(drawable.pixel(61, 32), Color.BLUE, String(level))
        assert_equal(drawable.pixel(48, 62), Color.BLUE, String(level))
    _ = win


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
