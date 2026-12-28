# A frame drawn at a lower pixel density on the GPU backend: drawn at its own
# size, stretched over what it is shown on, and read back at its own size, as
# the CPU backend's buffer is. Skips with no GPU device, same as the parity
# test.

from std.testing import TestSuite, assert_equal

from create import *
from create._native import Slot
from create.app._driver import _Driver, _Host
from create.app._platform import HeadlessVideo
from create.app._step import first_step
from create.drawing._gpu import (
    SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM,
    SDL_GPU_TEXTUREUSAGE_COLOR_TARGET,
    SDL_GPU_TEXTUREUSAGE_SAMPLER,
)
from create.drawing._gpu_renderer import GPURenderer, _Target, _texture
from create.drawing._surface import MemorySurface
from create.drawing.canvas import _PersistentCanvasState
from create.app.window import _window
from create.app._run_state import _reset_run


struct Halves(Program):
    """Red on the left half, blue on the right."""

    var _unused: Int

    def __init__(out self, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        with canvas.style(fill=Color.BLUE, stroke_enabled=False):
            canvas.rectangle((8, 0), 16, 32)
        self._unused = 0

    def update(mut self, mut canvas: Canvas) raises:
        pass


def _stretched(
    mut renderer: GPURenderer,
    antialiasing: Antialiasing,
    mut shown: MemorySurface,
) raises -> MemorySurface:
    """`Halves` drawn as a 32 x 32 frame and stretched over a texture of
    `shown`'s size: the frame read back, and the texture read into `shown`."""
    var state = _PersistentCanvasState()
    state._backend[].antialiasing = antialiasing
    _reset_run()
    Window.main().set_design_size(32, 32)
    _window()[]._set_viewport(state, 32, 32)
    var host = Slot(_Host[Halves]())
    var program = _Driver.of[Halves](host.address())
    first_step(program, state)
    state._backend[].present_gpu(renderer, 32, 32, state._view.scale)
    _ = state^
    _ = program^
    _ = host^
    var frame = MemorySurface(32, 32)
    frame.data = renderer.read_frame()
    # A window's texture can't be read, so another stands in for it, and is
    # read as a frame is.
    var texture = _texture(
        renderer.gpu,
        shown.width,
        shown.height,
        SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM,
        SDL_GPU_TEXTUREUSAGE_COLOR_TARGET | SDL_GPU_TEXTUREUSAGE_SAMPLER,
    )
    var commands = renderer.gpu.acquire_commands()
    renderer._stretch_over(commands, texture, shown.width, shown.height)
    renderer.gpu.submit(commands)
    var drawn = _Target(shown.width, shown.height, 1, 1)
    drawn.color = texture
    var last = renderer.target.take()
    renderer.target = drawn^
    shown.data = renderer.read_frame()
    renderer.target = last^
    renderer.gpu.release_texture(texture)
    return frame^


def test_a_smaller_frame_is_stretched_over_the_window() raises -> None:
    var video: HeadlessVideo
    var renderer: GPURenderer
    try:
        video = HeadlessVideo()
        renderer = GPURenderer()
    except e:
        print("SKIP — no GPU device:", e)
        return
    for level in [Antialiasing.OFF, Antialiasing.MEDIUM]:
        var shown = MemorySurface(64, 64)
        var frame = _stretched(renderer, level, shown)
        # The frame at its own size, for a screenshot or a read.
        assert_equal(frame.pixel(4, 16), Color.RED, String(level))
        assert_equal(frame.pixel(28, 16), Color.BLUE, String(level))
        # Stretched to the window's edges.
        assert_equal(shown.pixel(2, 32), Color.RED, String(level))
        assert_equal(shown.pixel(61, 32), Color.BLUE, String(level))
        assert_equal(shown.pixel(48, 62), Color.BLUE, String(level))
    _ = renderer^
    _ = video^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
