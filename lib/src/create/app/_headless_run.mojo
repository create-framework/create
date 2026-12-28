"""Internal: a headless run on the CPU, one frame at a time.

`run_headless` runs its frames in a loop and `TestRun` when a test asks for
them. Both go through `_HeadlessRun`, so a frame is the same in each. It runs
in the compiled library, and reads the run's state from the process-wide
globals, so the caller puts the state in place first: `run_headless` with a
`_RunScope`, `TestRun` with its own `_RunState`.
"""

from create._native import hand_over
from create.app.window import _window
from create.drawing._surface import MemorySurface
from create.drawing.canvas import _PersistentCanvasState
from create.image.image import Image
from create.image.pixel_buffer import PixelBuffer
from create.time._time_state import _time
from ._driver import _Driver, _RunSettings
from ._reload import _lost_update
from ._run_state import _RunState, _advance_frame, _new_input_frame
from ._step import finish_captures, first_step, step

comptime _FRAME_NANOSECONDS = 16_000_000
"""Synthetic frame duration, 16 ms, so a program that integrates delta is
reproducible run to run rather than dependent on how fast the test machine
got through the loop."""


struct _HeadlessRun(Movable):
    """A run that draws into memory, between two of its frames."""

    var memory: MemorySurface
    """The last frame, as presented."""
    var state: Optional[_PersistentCanvasState]
    """The canvas's state between frames; `None` once the run has finished
    or a frame has raised."""
    var now: Int
    """The clock, in nanoseconds since frame 1."""
    var frames_run: Int

    def __init__(
        out self, mut driver: _Driver, run_settings: _RunSettings
    ) raises:
        """Run frame 1: `__init__` and the first `update`."""
        ref settings = run_settings.settings
        var width = settings.width
        var height = settings.height
        if run_settings.window_size:
            (width, height) = run_settings.window_size.value()
        self.memory = MemorySurface(width, height)
        self.now = 0
        self.frames_run = 1
        var state = _PersistentCanvasState()
        state._backend[].antialiasing = settings.antialiasing
        state.color_scheme = settings.color_scheme
        _time()[]._presents_every_frame = True
        _window()[].set_design_size(settings.width, settings.height)
        _window()[].set_autoscale(settings.autoscale)
        # Before `__init__`, from the arguments, as in the windowed loops.
        _window()[]._set_viewport(state, width, height)
        first_step(driver, state)
        state._backend[].present(self.memory.surface(), state._view.scale)
        self.state = state^
        _time()[]._start(self.now)
        _new_input_frame()

    def frame(
        mut self, mut driver: _Driver, nanoseconds: Int = _FRAME_NANOSECONDS
    ) raises -> Bool:
        """Run the next frame, `nanoseconds` after the last one. Return
        whether the run can go on: it can't in a reloaded build that no
        longer has an `update`."""
        var state = self.state.take()
        var width = self.memory.width
        var height = self.memory.height
        self.frames_run += 1
        # Re-derived every frame, as the windowed loops do, so a dial turned
        # in `__init__` or a previous `update` reaches this one.
        _window()[]._set_viewport(state, width, height)
        self.now += nanoseconds
        _advance_frame(self.now)
        # every frame drawn, whatever the frame mode: nothing to wait for
        state._backend[].lend_window(
            self.memory.data.unsafe_ptr(), width, height
        )
        state = step(driver, state^)
        var goes_on = not _lost_update(state.still)
        if goes_on:
            state._backend[].present(self.memory.surface(), state._view.scale)
        self.state = state^
        # Cleared once the frame has read them, not before the next one, so
        # what a test presses between two frames is the next one's.
        _new_input_frame()
        return goes_on

    def finish(mut self) raises:
        """Finish the run's captures, once."""
        if self.state:
            var state = self.state.take()
            finish_captures(state)

    def image(self) raises -> Image:
        """A copy of the last frame."""
        return _image_of(
            self.memory.data.copy(), self.memory.width, self.memory.height
        )

    def take_image(deinit self) raises -> Image:
        """The last frame, without a copy."""
        var width = self.memory.width
        var height = self.memory.height
        return _image_of(self.memory^._take_data(), width, height)


def _image_of(var pixels: List[UInt8], width: Int, height: Int) raises -> Image:
    """`pixels` as an `Image`, taken over without a copy."""
    var buffer = PixelBuffer(0, 0)
    buffer._width = width
    buffer._height = height
    buffer._data = pixels^
    return Image(buffer^)


# What `TestRun` calls through the library's entry points. Each puts the
# run's state in place for the call only.


def _start_test_run(
    settings: _RunSettings, mut driver: _Driver, mut state: _RunState
) raises -> Int:
    """Run a `TestRun`'s frame 1, and return the run's address, for
    `_end_test_run` to free."""
    state.enter()
    try:
        var run = _HeadlessRun(driver, settings)
        if _window()[]._closing:
            run.finish()
        return hand_over(run^)
    finally:
        state.leave()


def _step_test_run(
    mut run: _HeadlessRun,
    mut driver: _Driver,
    mut state: _RunState,
    frames: Int,
    nanoseconds: Int,
) raises:
    """Run up to `frames` frames, fewer when the program closes its window,
    which finishes the run."""
    state.enter()
    try:
        for _ in range(frames):
            _ = run.frame(driver, nanoseconds)
            if _window()[]._closing:
                run.finish()
                break
    finally:
        state.leave()


def _end_test_run(var run: _HeadlessRun, mut state: _RunState) raises:
    """Finish the run, unless it has, and drop it."""
    state.enter()
    try:
        run.finish()
    finally:
        state.leave()
