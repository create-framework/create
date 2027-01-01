"""A run without a window, a frame at a time: what `run_headless`, `run` with
`headless` set, and `HeadlessRun` all step, in the compiled library."""

from create.app.app import App
from create.drawing._surface import MemorySurface
from create.drawing.canvas import _PersistentCanvasState
from create.drawing.render_backend import RenderBackend
from create.image.image import Image
from create.image.pixel_buffer import PixelBuffer
from ._driver import _Driver, _RunSettings
from ._headless_gpu import _HeadlessGPU, _shade_on_gpu
from ._reload import _lost_update
from ._step import first_step, step

comptime _FRAME_NANOSECONDS = 16_000_000
"""Synthetic frame duration, 16 ms, so a program that integrates delta is
reproducible run to run rather than dependent on how fast the test machine
got through the loop."""


struct _HeadlessLoop(Movable):
    """One run's state between its frames. Frame 1 is `start`'s, and every
    later one `step`'s; the program itself is the driver's to keep."""

    var app: App
    var state: Optional[_PersistentCanvasState]
    """What the canvas keeps between frames. `None` once the program raised
    an error in a frame, which took it: the run can't go on."""
    var width: Int
    """The frame's width in pixels."""
    var height: Int
    var surface: MemorySurface
    """The frame on the CPU backend; empty on the GPU one."""
    var gpu: Optional[_HeadlessGPU]
    """What draws on the GPU backend, which keeps the frame; `None` on the CPU
    one."""
    var now: Int
    var frames_run: Int
    var has_ended: Bool
    """Whether the program closed itself in a frame that has run."""

    def __init__(out self, run: _RunSettings) raises:
        ref settings = run.settings
        self.width = settings.width
        self.height = settings.height
        if run.window_size:
            self.width, self.height = run.window_size.value()
        self.now = 0
        self.frames_run = 0
        self.has_ended = False
        # `AUTO` is the CPU here: the same pixels on every machine.
        var on_gpu = settings.backend == RenderBackend.GPU
        if on_gpu:
            self.gpu = _HeadlessGPU()
            self.surface = MemorySurface(0, 0)
        else:
            self.gpu = None
            self.surface = MemorySurface(self.width, self.height)
        self.app = App()
        if on_gpu:
            self.app.window._backend = RenderBackend.GPU
        var state = _PersistentCanvasState()
        state._backend[].antialiasing = settings.antialiasing
        state.color_scheme = settings.color_scheme
        self.state = state^
        self.app.time._presents_every_frame = True
        self.app.window.set_title(settings.title.or_else(run.title))
        self.app.window.set_design_size(settings.width, settings.height)
        self.app.window.set_autoscale(settings.autoscale)
        self.shade_on_gpu()

    def shade_on_gpu(mut self):
        """`_shade_on_gpu`, where a graphics card draws the run."""
        if self.gpu:
            _shade_on_gpu(self.gpu.value().renderer, self.app)

    def start(mut self, mut driver: _Driver) raises:
        """Run frame 1: `__init__` and the first `update`."""
        # Before `__init__`, from the arguments, as in the windowed loops.
        self._map()
        first_step(driver, self.app, self.state.value())
        self._present()
        self.app.time._start(self.now)
        self.frames_run = 1
        self.has_ended = self.app.window._closing

    def step(
        mut self, mut driver: _Driver, *, has_input: Bool = False
    ) raises -> Bool:
        """Run the next frame. Return `False` when new code of the program
        turned out to have no `update`, and the run has to end (see
        `_lost_update`).

        `has_input` says that this frame's input is in `app.input` already."""
        if not self.state:
            raise Error("the program raised an error in an earlier frame")
        self.frames_run += 1
        # Re-derived every frame, as the windowed loops do, so a dial turned
        # in `__init__` or a previous `update` reaches this one.
        self._map()
        # This frame's presses, releases, and typed text start empty, as
        # apply_events starts them in the windowed loops: there are no events
        # here, but a program may feed the app's devices itself.
        if not has_input:
            self.app._new_input_frame()
        self.now += _FRAME_NANOSECONDS
        self.app._advance_frame(self.now)
        # A capture made with the autoclear off starts from the last frame.
        if self.gpu:
            self.state.value()._backend[].lend_renderer(
                self.gpu.value().renderer, self.width, self.height
            )
        else:
            self.state.value()._backend[].lend_window(
                self.surface.data.unsafe_ptr(), self.width, self.height
            )
        # every frame drawn, whatever the frame mode: nothing to wait for
        self.state = step(driver, self.app, self.state.take())
        if _lost_update(self.app, self.state.value().still):
            return False
        self._present()
        self.has_ended = self.app.window._closing
        return True

    def finish(mut self) raises:
        """Finish a recording still running, and raise the failure of one that
        no recording call reported, rather than lose it."""
        if not self.state:
            return
        ref captures = self.state.value()._backend[].captures
        captures.finish_recording()
        captures.raise_failure()

    def image(self) raises -> Image:
        """The last frame, a copy."""
        var buffer = PixelBuffer(0, 0)
        buffer._width = self.width
        buffer._height = self.height
        if self.gpu:
            buffer._data = self.gpu.value().renderer.read_frame()
        else:
            buffer._data = self.surface.data.copy()
        return Image(buffer^)

    def _map(mut self):
        """Map the design onto the frame, which stands in for a window of its
        size."""
        self.app.window._set_viewport(
            self.state.value(), self.width, self.height
        )
        self.app.window._size = (self.width, self.height)

    def _present(mut self) raises:
        ref state = self.state.value()
        if not self.gpu:
            state._backend[].present(self.surface.surface(), state._view.scale)
            return
        ref renderer = self.gpu.value().renderer
        # No window holds the frames back to what the graphics card keeps up
        # with, and SDL keeps the memory of each that waits.
        renderer.gpu.wait_for_idle()
        state._backend[].present_gpu(
            renderer, self.width, self.height, state._view.scale
        )
        self.app.window._shades_on_gpu = renderer.planner.shades_on_gpu
