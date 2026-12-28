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
from create.input._input_state import _InputState
from create.input.gamepad import Gamepad
from create.input.gamepad_axis import GamepadAxis
from create.input.key import Key
from create.input.mouse import Mouse
from create.input.stick import Stick
from create.math.number import Number
from create.math.point import Point
from create.math.vector import Vector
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
    def test_space_jumps() raises:
        var game = TestRun[Game]()
        var ground = game.program().player.y
        game.press(Key.SPACE)
        game.step(frames=10)
        assert_true(game.program().player.y > ground)
    ```

    Making one runs frame 1: the program's `__init__` and its first
    `update`. Each `step` runs one more frame, or as many as it is asked for,
    exactly as `run_headless` runs them, on the CPU.

    **Input made between two steps reaches the next frame,** as a key pressed
    between two frames of a window does: `Input.just_pressed` is true for that
    one frame, and `Input.is_pressed` until `release`. It goes the way of a
    window's input, so it reaches actions, the event lists, and a `UI`'s
    widgets too.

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

    @always_inline
    def press(mut self, key: Key):
        """Press `key` and hold it, until `release`. Pressing a key that is
        already down repeats it, as holding one down does.

        `Key.CTRL` and the like stand for either side of a modifier, which no
        keyboard sends, so press `Key.LEFT_CTRL`. One of those, or
        `Key.NONE`, stops the program.
        """
        _check_key("TestRun.press", key, call_location())
        self._input()._key_down(key, time=self._now())

    @always_inline
    def press(mut self, button: Mouse):
        """Press the mouse's `button` where the pointer is, and hold it, until
        `release`. `Mouse.NONE` stops the program."""
        _check_mouse("TestRun.press", button, call_location())
        self._input()._mouse_button_down(
            button, self._input().mouse_position, self._now()
        )

    @always_inline
    def press(mut self, button: Gamepad, *, player: Int = 0):
        """Press `button` on player `player`'s gamepad and hold it, until
        `release`. Pressing a trigger pulls it all the way.

        `Gamepad.NONE`, or a player without a gamepad, stops the program:
        connect one first with `connect_gamepad`.
        """
        _check_button("TestRun.press", button, call_location())
        self._check_pad("TestRun.press", player, call_location())
        self._press(button, True, player)

    @always_inline
    def release(mut self, key: Key):
        """Let go of `key`. One that isn't down stays up. `Key.NONE`, or a
        key that stands for either side of a modifier, stops the program."""
        _check_key("TestRun.release", key, call_location())
        self._input()._key_up(key, self._now())

    @always_inline
    def release(mut self, button: Mouse):
        """Let go of the mouse's `button`, where the pointer is. `Mouse.NONE`
        stops the program."""
        _check_mouse("TestRun.release", button, call_location())
        self._input()._mouse_button_up(
            button, self._input().mouse_position, self._now()
        )

    @always_inline
    def release(mut self, button: Gamepad, *, player: Int = 0):
        """Let go of `button` on player `player`'s gamepad. Releasing a
        trigger lets it all the way out. `Gamepad.NONE`, or a player without
        a gamepad, stops the program."""
        _check_button("TestRun.release", button, call_location())
        self._check_pad("TestRun.release", player, call_location())
        self._press(button, False, player)

    def type_text(mut self, text: String):
        """Type `text`, as `Input.typed_text()` and a text field read it.

        As in a window, text arrives only while the program takes it: after
        `Input.enable_text_input()`, or once a text field had the focus in
        the last frame. Otherwise nothing happens. No key is pressed: use
        `press` for keys such as `Key.ENTER`.
        """
        if self._input()._takes_text_input():
            self._input()._type_text(text, self._now())

    def move_mouse(mut self, var position: Point):
        """Move the pointer to `position`, in screen space, as
        `Input.mouse_position()` reads it: from the centre, y up. So
        `game.move_mouse(game.program().button.rect.position)` points at a
        button."""
        # The positions and movements are taken by value, so that one read
        # from the program, which this run owns, can be passed as it is.
        self.move_mouse_by(position - self._input().mouse_position)

    def move_mouse_by(mut self, var movement: Vector):
        """Move the mouse by `movement`, which `Input.mouse_movement()`
        reads. While the program locks the mouse (`Input.lock_mouse`), only
        the movement counts and the pointer stays where it is."""
        var position = self._input().mouse_position
        if not self._input()._lock_mouse:
            position = position + movement
        self._input()._mouse_move(position, movement, self._now())

    def scroll(mut self, var amount: Vector):
        """Turn the mouse's wheel by `amount`, which
        `Input.mouse_wheel()` reads: `Vector(0, 1)` is one notch up."""
        self._input()._mouse_scroll(amount, self._now())

    def connect_gamepad(mut self, name: String = "Gamepad") -> Int:
        """Connect a gamepad called `name`, and return its player: 0 for the
        first, or the first player whose gamepad has been disconnected."""
        ref gamepads = self._input()._gamepads
        var player = 0
        while player < len(gamepads._slots) and (
            gamepads._slots[player].connected
        ):
            player += 1
        # The player's number is the pad's id: a pad keeps its slot, so no
        # two connected pads share one.
        gamepads._connect(player, name)
        return player

    @always_inline
    def disconnect_gamepad(mut self, *, player: Int = 0):
        """Unplug player `player`'s gamepad, which lets go of all it held. A
        player without one stops the program."""
        self._check_pad("TestRun.disconnect_gamepad", player, call_location())
        self._input()._gamepads._disconnect(player, self._now())

    @always_inline
    def move_stick(
        mut self, stick: Stick, var position: Vector, *, player: Int = 0
    ):
        """Hold `stick` on player `player`'s gamepad at `position`, until it
        is moved again: `Vector(1, 0)` is all the way to the right,
        `Vector(0, 1)` all the way up, and `Vector.ZERO` lets go.

        The program reads it with the dead zone applied, as it reads a real
        stick. An `x` or `y` outside -1 to 1, or a player without a gamepad,
        stops the program.
        """
        if not (abs(position.x) <= 1 and abs(position.y) <= 1):
            _stop(
                "TestRun.move_stick",
                String(
                    "position must be from -1 to 1 each way, got ", position
                ),
                call_location(),
            )
        self._check_pad("TestRun.move_stick", player, call_location())
        self._move_stick(stick, position, player)

    @always_inline
    def pull_trigger(
        mut self, trigger: Gamepad, amount: Number, *, player: Int = 0
    ):
        """Hold `trigger`, `Gamepad.LEFT_TRIGGER` or `Gamepad.RIGHT_TRIGGER`,
        on player `player`'s gamepad at `amount`, from 0 (let go) to 1 (all
        the way). About halfway it counts as pressed, as a real one does.

        Another button, an `amount` outside 0 to 1, or a player without a
        gamepad stops the program.
        """
        if trigger != Gamepad.LEFT_TRIGGER and trigger != Gamepad.RIGHT_TRIGGER:
            _stop(
                "TestRun.pull_trigger",
                String(
                    (
                        "trigger must be Gamepad.LEFT_TRIGGER or"
                        " Gamepad.RIGHT_TRIGGER, got "
                    ),
                    trigger,
                ),
                call_location(),
            )
        var pulled = Float64(amount)
        if not (pulled >= 0 and pulled <= 1):
            _stop(
                "TestRun.pull_trigger",
                String("amount must be from 0 to 1, got ", pulled),
                call_location(),
            )
        self._check_pad("TestRun.pull_trigger", player, call_location())
        self._pull_trigger(trigger, pulled, player)

    def _press(mut self, button: Gamepad, down: Bool, player: Int):
        """Press or let go of `button`; a trigger is an axis."""
        if button == Gamepad.LEFT_TRIGGER or button == Gamepad.RIGHT_TRIGGER:
            self._pull_trigger(button, 1.0 if down else 0.0, player)
        elif down:
            self._input()._gamepads._button_down(player, button, self._now())
        else:
            self._input()._gamepads._button_up(player, button, self._now())

    def _move_stick(mut self, stick: Stick, position: Vector, player: Int):
        var x = GamepadAxis.LEFT_X
        var y = GamepadAxis.LEFT_Y
        if stick == Stick.RIGHT:
            x = GamepadAxis.RIGHT_X
            y = GamepadAxis.RIGHT_Y
        ref gamepads = self._input()._gamepads
        gamepads._axis_moved(player, x.value, position.x, self._now())
        # A pad reports y positive down, which the state flips.
        gamepads._axis_moved(player, y.value, -position.y, self._now())

    def _pull_trigger(mut self, trigger: Gamepad, amount: Float64, player: Int):
        var axis = GamepadAxis.LEFT_TRIGGER
        if trigger == Gamepad.RIGHT_TRIGGER:
            axis = GamepadAxis.RIGHT_TRIGGER
        self._input()._gamepads._axis_moved(
            player, axis.value, amount, self._now()
        )

    def _check_pad(
        self, subject: StaticString, player: Int, at: SourceLocation
    ):
        """Stop the program unless player `player` has a gamepad."""
        ref slots = self._input()._gamepads._slots
        if player < 0 or player >= len(slots) or not slots[player].connected:
            _stop(
                subject,
                String(
                    "player ",
                    player,
                    " has no gamepad; connect one first with connect_gamepad",
                ),
                at,
            )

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

    def _input(self) -> ref[MutUntrackedOrigin] _InputState:
        return self._run_state().input

    def _now(self) -> Float64:
        """When an event sent now happens: at the last frame's time."""
        return self._run_state().time.real_elapsed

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


def _check_key(subject: StaticString, key: Key, at: SourceLocation):
    """Stop the program unless `key` is one a keyboard sends."""
    if key.value <= 0:
        _stop(
            subject,
            String(
                "key must be a single key, such as Key.LEFT_CTRL, got ", key
            ),
            at,
        )


def _check_mouse(subject: StaticString, button: Mouse, at: SourceLocation):
    """Stop the program unless `button` is a button of a mouse."""
    if button._bit() == 0:
        _stop(
            subject,
            String("button must be a mouse button, got ", button),
            at,
        )


def _check_button(subject: StaticString, button: Gamepad, at: SourceLocation):
    """Stop the program unless `button` is a button of a gamepad."""
    if button._bit() == 0:
        _stop(
            subject,
            String("button must be a gamepad button, got ", button),
            at,
        )
