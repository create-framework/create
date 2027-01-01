"""What a headless run on the GPU backend draws with.

`run_headless` draws through the GPU backend with no window and no display, so
a test can assert on GPU-only behaviour (batching, texture slots, vertex buffer
growth) that the CPU-vs-GPU parity test is structurally blind to.

Does **not** cover the drawable-size-versus-logical-size distinction that
`_run_gpu.mojo` re-reads every frame: a frame with no window has one size and
no window manager to disagree with it. That stays a windowed-only concern.
"""

from create.app._platform import HeadlessVideo
from create.app.app import App
from create.drawing._gpu_renderer import GPURenderer


def _shade_on_gpu(mut renderer: GPURenderer, mut app: App):
    """Have the frames from here on shade on the graphics card, where they can:
    at the start of a run, and again in new code of the program, which may have
    a shader that the card refused put right. A shader that crashed the card
    leaves it unusable, which `has_device` then says."""
    renderer.planner.shades_on_gpu = True
    app.window._shades_on_gpu = True


struct _HeadlessGPU(Movable):
    """A renderer with no window to show its frames in, and SDL's video, which
    its graphics device needs. Raises if there is no graphics device; a run
    never falls back to the CPU backend, which would let a "GPU" test pass
    without touching a driver."""

    var video: HeadlessVideo
    var renderer: GPURenderer

    def __init__(out self) raises:
        # Before the renderer: a graphics device needs SDL's video.
        self.video = HeadlessVideo()
        self.renderer = GPURenderer()

    def __deinit__(deinit self):
        # The device is closed before SDL's video.
        _ = self.renderer^
        _ = self.video^
