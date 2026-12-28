from std.math import isfinite
from std.reflection import SourceLocation, call_location
from std.sys import stderr

from create._native import Slot, address, at, check, entry
from create._running import _running
from create._stop import _stop
from create.app.window import Window, _check_size
from create.color.color_scheme import ColorScheme
from create.drawing.antialiasing import Antialiasing
from create.drawing.autoscale import Autoscale
from create.image.image import Image
from create.math.number import Number
from create.time._time_state import _set_run_clock
from ._driver import _Driver, _Host, _RunSettings
from ._run_state import _RunState
from .headless import _check_window_size
from .program import Program
from .run_settings import RunSettings

comptime _Start = def(Int, Int, Int, Int) thin abi("C") -> Int
comptime _Step = def(Int, Int, Int, Int, Int, Int) thin abi("C") -> Bool
comptime _ReadImage = def(Int, Int, Int) thin abi("C") -> Bool
comptime _End = def(Int, Int, Int) thin abi("C") -> Bool


struct TestRun[P: Program](Movable):
    """A run of the program `P` for a test: without a window, and one step
    at a time, so the test can look at the program between two frames.

    ```mojo
    def test_the_ball_falls() raises:
        var game = TestRun[Game]()
        var start = game.program().ball.y
        game.step(frames=10)
        assert_true(game.program().ball.y < start)
    ```

    Making one runs frame 1: the program's `__init__` and its first
    `update`. Each `step` runs one more frame, or as many as it is asked for,
    exactly as `run_headless` runs them, on the CPU.

    **Each run has its own time, input, and window.** `Time`, `Input`, and
    `Window.main()` mean the run's own while it steps. So one test never
    affects the next, and a test can step two runs in turn. Between steps, a
    test asks the run instead: `game.window().title()` rather than
    `Window.main().title()`.

    A run ends when the program closes its window, when its `__init__` or
    `update` raises, or when the test has no more use for it.
    """

    var _host: Slot[_Host[Self.P]]
    var _driver: _Driver
    var _state: Slot[_RunState]
    # The library's `_HeadlessRun`, by address.
    var _run: Int
    var _failed: Bool

    @always_inline
    def __init__(
        out self,
        width: Int = 1280,
        height: Int = 720,
        window_size: Optional[Tuple[Int, Int]] = None,
        antialiasing: Antialiasing = Antialiasing.MEDIUM,
        autoscale: Autoscale = Autoscale.FIT,
        color_scheme: ColorScheme = ColorScheme.light(),
    ) raises:
        """Start `P` and run its first frame. The settings are
        `run_headless`'s: `width` and `height` are the design size, and
        `window_size` is the size in pixels of the window the run stands in
        for, the design size when `None`.

        Raises what the program's `__init__` or first `update` raises. A
        `width`, `height`, or `window_size` that isn't more than 0 stops the
        program.
        """
        _check_size("TestRun", width, height, call_location())
        _check_window_size("TestRun", window_size, call_location())
        self = Self(
            _settings=RunSettings(
                width=width,
                height=height,
                antialiasing=antialiasing,
                autoscale=autoscale,
                color_scheme=color_scheme,
            ),
            _window_size=window_size,
        )

    @always_inline
    def __init__(
        out self,
        settings: RunSettings,
        window_size: Optional[Tuple[Int, Int]] = None,
    ) raises:
        """Start `P` with the settings its `main` passes to `run`, and run
        its first frame.

        The design size, the antialiasing, the autoscale, and the colour
        scheme are the settings'. The others are ignored: a test run has no
        window, draws on the CPU, and lasts as long as the test steps it.

        Raises what the program's `__init__` or first `update` raises. A
        `width`, `height`, or `window_size` that isn't more than 0 stops the
        program.
        """
        _check_size("TestRun", settings.width, settings.height, call_location())
        _check_window_size("TestRun", window_size, call_location())
        self = Self(_settings=settings, _window_size=window_size)

    def __init__(
        out self,
        *,
        _settings: RunSettings,
        _window_size: Optional[Tuple[Int, Int]],
    ) raises:
        """Start the run in the compiled library, with arguments checked
        where the public constructors are inlined."""
        var host = Slot(_Host[Self.P]())
        var driver = _Driver.of[Self.P](host.address())
        var state = Slot(_RunState())
        var settings = _RunSettings("", _settings, _window_size)
        var error = Slot(String())
        var run = entry[_Start, "create_test_run_start"]()(
            address(settings), address(driver), state.address(), error.address()
        )
        # Passed by address only, so kept alive past the call by hand.
        _ = settings^
        check(run != 0, error^)
        self._host = host^
        self._driver = driver^
        self._state = state^
        self._run = run
        self._failed = False
        self._show_clock()

    def __deinit__(deinit self):
        var error = Slot(String())
        try:
            var ok = entry[_End, "create_test_run_end"]()(
                self._run, self._state.address(), error.address()
            )
            check(ok, error^)
        except e:
            # Nothing can catch what a destructor raises.
            print("create: warning: ending a TestRun:", e, file=stderr)
        # Passed by address only, so kept alive past the call by hand; the
        # program outlives its run, as in the loops.
        _ = self._state^
        _ = self._host^
        if not _running()[]:
            _set_run_clock(0, 0)

    @always_inline
    def step(mut self, frames: Int = 1, *, delta: Number = 0.016) raises:
        """Run the program's next frame, or its next `frames` frames.

        `delta` is how long each frame takes, in seconds: 16 ms unless said
        otherwise, so a run gives the same result on every machine. As in a
        window, `Time.delta()` counts a frame longer than 0.1 s as 0.1 s.

        A program that closes its window ends the run there, with no
        further frames: `is_running` says whether it did. Raises what
        `update` raises, which also ends the run. Stepping a run that has
        ended stops the program, as does a `frames` that isn't more than 0 or
        a negative `delta`.
        """
        if frames < 1:
            _stop(
                "TestRun.step",
                String("frames must be more than 0, got ", frames),
                call_location(),
            )
        var seconds = Float64(delta)
        if not isfinite(seconds) or seconds < 0:
            _stop(
                "TestRun.step",
                String("delta must be 0 or more, got ", seconds),
                call_location(),
            )
        if not self.is_running():
            _stop(
                "TestRun.step",
                "the run has ended; is_running() says whether it goes on",
                call_location(),
            )
        self._step(frames, Int(round(seconds * 1e9)))

    def _step(mut self, frames: Int, nanoseconds: Int) raises:
        var error = Slot(String())
        var ok = entry[_Step, "create_test_run_step"]()(
            self._run,
            address(self._driver),
            self._state.address(),
            frames,
            nanoseconds,
            error.address(),
        )
        self._failed = not ok
        self._show_clock()
        check(ok, error^)

    def program(ref self) -> ref[self] Self.P:
        """The program, with the values its fields have after the last frame.
        A test can read them, and change them before the next step."""
        self._show_clock()
        # The reference's origin is the run's, so that the run, and with it
        # the program, is kept for as long as the reference is used.
        ref program = at[_Host[Self.P]](self._host.address()).program.value()
        return Pointer[Self.P, origin_of(self)](
            unsafe_from_address=address(program)
        )[]

    def image(self) raises -> Image:
        """The last frame, as `run_headless` returns it: read it back with
        `pixel(x, y)`, from the top left corner."""
        var image = Slot(Optional[Image]())
        var error = Slot(String())
        var ok = entry[_ReadImage, "create_test_run_image"]()(
            self._run, image.address(), error.address()
        )
        check(ok, error^)
        var last = image^.take()
        return last.take()

    def window(ref self) -> ref[self] Window:
        """The run's window: what `Window.main()` is to the program. It holds
        the settings the program made, such as the title, though nothing is on
        screen."""
        return Pointer[Window, origin_of(self)](
            unsafe_from_address=address(self._run_state().window)
        )[]

    def is_running(self) -> Bool:
        """Whether the run goes on: `False` once the program has closed its
        window or raised an error."""
        return not self._failed and not self._run_state().window._closing

    def elapsed(self) -> Float64:
        """The run's `Time.elapsed()`, in seconds: 0 after frame 1, and 0.016
        more for each step of the usual length."""
        return self._run_state().time.elapsed

    def frame_count(self) -> Int:
        """How many frames have run, the first included: the run's
        `Time.frame_count()`."""
        return self._run_state().time._frame_count

    def _run_state(self) -> ref[MutUntrackedOrigin] _RunState:
        return at[_RunState](self._state.address())

    def _show_clock(self):
        """Set the clock outside the run to the run's, so that a `Tween`, an
        `Animator`, or a camera read through `program()` is where the last
        frame had it: each works out its value from the clock when it is
        read. Not where a program is running, whose clock it would be."""
        if not _running()[]:
            ref time = self._run_state().time
            _set_run_clock(time.elapsed, time.real_elapsed)
