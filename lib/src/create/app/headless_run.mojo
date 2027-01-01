from std.reflection import SourceLocation, call_location

from create._native import Slot, address, at, check, entry
from create._stop import _stop
from create.color.color_scheme import ColorScheme
from create.drawing.antialiasing import Antialiasing
from create.drawing.autoscale import Autoscale
from create.drawing.render_backend import RenderBackend
from create.image.image import Image
from create.input.gamepad import Gamepad
from create.input.gamepad_axis import GamepadAxis
from create.input.input import Input
from create.input.key import Key
from create.input.mouse import Mouse
from create.math import Number
from create.math.point import Point
from create.math.vector import Vector
from ._driver import (
    _Driver,
    _FreeHeadless,
    _HeadlessImage,
    _Host,
    _NewHeadless,
    _RunSettings,
    _StepHeadless,
)
from ._title import _title_of
from .app import App
from .headless import _check_window_size
from .program import Program
from .run_settings import RunSettings, _check_frames
from .window import _check_size


struct HeadlessRun[P: Program](Movable):
    """A run of `P` without a window, a frame at a time, to give it input and
    look at it between frames: what a test of a program uses.

    Making one runs frame 1, `__init__` and the first `update`. `step` runs
    the frames after it, each 16 ms long, as `run_headless` does. Input given
    between two frames, such as `press(Key.SPACE)`, reaches the program in the
    next one, as it does in a window.

    ```mojo
    from std.testing import assert_equal
    from create import *


    struct Counter(Program):
        var count: Int

        def __init__(out self, mut app: App, mut canvas: Canvas):
            self.count = 0

        def update(mut self, mut app: App, mut canvas: Canvas):
            if app.input.just_pressed(Key.SPACE):
                self.count += 1
            canvas.text(String(self.count), (0, 0))


    def main() raises:
        var game = HeadlessRun[Counter](width=320, height=240)
        game.press(Key.SPACE)
        game.step()
        assert_equal(game.program().count, 1)
        game.step(10)  # held, not pressed again
        assert_equal(game.program().count, 1)
        game.image().save("count.png")
    ```

    `program()` is the program, `app()` its run's state, and `image()` the
    last frame. The run ends when the program closes it, and `step` then does
    nothing. Dropping the value drops the program.
    """

    var _run: Int
    """The library's `_HeadlessLoop`, by address; 0 if it could not start."""
    var _app: Int
    """The run's `App`, by address, inside `_run`."""
    var _host: Slot[_Host[Self.P]]
    var _driver: _Driver
    var _has_input: Bool
    """Whether the next frame's input has begun, and the last one's edges are
    cleared."""

    @always_inline
    def __init__(
        out self,
        *,
        width: Int = 1280,
        height: Int = 720,
        window_size: Optional[Tuple[Int, Int]] = None,
        backend: RenderBackend = RenderBackend.CPU,
        antialiasing: Antialiasing = Antialiasing.MEDIUM,
        autoscale: Autoscale = Autoscale.FIT,
        color_scheme: ColorScheme = ColorScheme.light(),
    ) raises:
        """Run frame 1 of `P`, with the settings `run_headless` takes. Raises
        what the program's `__init__` or `update` raises.

        A `width`, `height`, or `window_size` that isn't more than 0 stops
        the program."""
        _check_size("HeadlessRun", width, height, call_location())
        _check_window_size("HeadlessRun", window_size, call_location())
        self = Self(
            _settings=RunSettings(
                width=width,
                height=height,
                backend=backend,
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
        *,
        window_size: Optional[Tuple[Int, Int]] = None,
    ) raises:
        """Run frame 1 of `P` with `settings`, as `run_headless` takes them;
        their `frames` is ignored, since `step` says how many to run.

        A `width`, `height`, or `window_size` that isn't more than 0 stops
        the program."""
        _check_size(
            "HeadlessRun", settings.width, settings.height, call_location()
        )
        _check_window_size("HeadlessRun", window_size, call_location())
        self = Self(_settings=settings, _window_size=window_size)

    def __init__(
        out self,
        *,
        _settings: RunSettings,
        _window_size: Optional[Tuple[Int, Int]],
    ) raises:
        # On the heap, since the library writes the program into it.
        self._host = Slot(_Host[Self.P]())
        self._driver = _Driver.of[Self.P](self._host.address())
        self._has_input = False
        var run_settings = _RunSettings(
            _title_of[Self.P](), _settings, _window_size
        )
        var run = Slot(0)
        var app = Slot(0)
        var error = Slot(String())
        var ok = entry[_NewHeadless, "create_headless_new"]()(
            address(run_settings),
            address(self._driver),
            run.address(),
            app.address(),
            error.address(),
        )
        # Passed by address only, so kept alive past the call by hand.
        _ = run_settings^
        self._run = run^.take()
        self._app = app^.take()
        check(ok, error^)

    def __deinit__(deinit self):
        """Finish a recording still running, and drop the program."""
        if self._run != 0:
            try:
                entry[_FreeHeadless, "create_headless_free"]()(self._run)
            except:
                pass  # unreachable: the library made this run

    @always_inline
    def step(mut self, frames: Int = 1) raises:
        """Run the next `frames` frames. The input given since the last frame
        is the first one's: what was pressed is held until it is released, and
        was pressed or released only in that frame.

        The run ends after the frame in which the program closes it, and
        later steps do nothing. To end it as the user does, call
        `app().window.close()` before a step: the program then reads
        `app.window.is_closing()` in that last frame.

        Raises what `update` raises, after which the run can't go on. A
        `frames` that isn't more than 0 stops the program."""
        _check_frames("HeadlessRun.step", frames, call_location())
        self._step(frames)

    def _step(mut self, frames: Int) raises:
        var error = Slot(String())
        var ok = entry[_StepHeadless, "create_headless_step"]()(
            self._run,
            address(self._driver),
            frames,
            self._has_input,
            error.address(),
        )
        self._has_input = False
        check(ok, error^)

    def program(ref self) -> ref[self] Self.P:
        """The program, to read its fields, set them, or call its methods."""
        ref program = at[_Host[Self.P]](self._host.address()).program.value()
        # Tied to this run, so the run isn't dropped while it is in use.
        return Pointer[Self.P, origin_of(self)](
            unsafe_from_address=address(program)
        )[]

    def app(ref self) -> ref[self] App:
        """The run's `App`, to read its state between frames, such as
        `app().time.frame_count()`, or to change a setting."""
        return Pointer[App, origin_of(self)](unsafe_from_address=self._app)[]

    def image(self) raises -> Image:
        """The last frame, read back with `pixel(x, y)` in image coordinates
        (top-left origin, y down). Its size is `window_size`, or the design
        size without one."""
        var image = Slot(Optional[Image]())
        var error = Slot(String())
        var ok = entry[_HeadlessImage, "create_headless_image"]()(
            self._run, image.address(), error.address()
        )
        check(ok, error^)
        var last = image^.take()
        return last.take()

    def press(mut self, key: Key):
        """Press `key`, and hold it until `release`. Pressing a key that is
        held repeats it, as the keyboard does. The key is the one a US layout
        labels so, and types no text: that is `type_text`'s."""
        var time = self._input_time()
        self._input()._key_down(key, time=time)

    def press(mut self, button: Mouse):
        """Press a mouse button where the pointer is, and hold it until
        `release`."""
        var time = self._input_time()
        ref input = self._input()
        var position = input.mouse_position
        input._mouse_button_down(button, position, time)

    @always_inline
    def press(mut self, button: Gamepad, *, player: Int = 0):
        """Press a button of `player`'s gamepad, and hold it until `release`.
        The gamepad is connected first if it isn't yet, and with it those of
        the players before. A negative `player` stops the program."""
        _check_player("HeadlessRun.press", player, call_location())
        self._press(button, player)

    def release(mut self, key: Key):
        """Let go of `key`. Nothing happens if it isn't held."""
        var time = self._input_time()
        self._input()._key_up(key, time)

    def release(mut self, button: Mouse):
        """Let go of a mouse button where the pointer is."""
        var time = self._input_time()
        ref input = self._input()
        var position = input.mouse_position
        input._mouse_button_up(button, position, time)

    @always_inline
    def release(mut self, button: Gamepad, *, player: Int = 0):
        """Let go of a button of `player`'s gamepad. A negative `player` stops
        the program."""
        _check_player("HeadlessRun.release", player, call_location())
        self._release(button, player)

    def type_text(mut self, text: String):
        """Type `text`, as `app.input.typed_text` reads it and a `TextField`
        with focus takes it."""
        var time = self._input_time()
        self._input()._type_text(text, time)

    def move_mouse(mut self, position: Point):
        """Move the pointer to `position`, in the screen space
        `app.input.mouse_position` is in. It starts at (0, 0)."""
        var time = self._input_time()
        ref input = self._input()
        input._mouse_move(position, position - input.mouse_position, time)

    def scroll_mouse(mut self, delta: Vector):
        """Turn the mouse wheel by `delta`, in notches, as
        `app.input.mouse_wheel` reads it."""
        var time = self._input_time()
        self._input()._mouse_scroll(delta, time)

    @always_inline
    def move_gamepad_axis(
        mut self, axis: GamepadAxis, value: Number, *, player: Int = 0
    ):
        """Move an axis of `player`'s gamepad to `value`, where it stays: from
        -1 to 1 for a stick, right and up positive, and from 0 to 1 for a
        trigger, which also presses its button. The gamepad is connected first
        if it isn't yet, as by `press`. A stick near its centre reads 0 (see
        `Input.GAMEPAD_STICK_DEAD_ZONE`).

        A `value` that isn't from -1 to 1, or a negative `player`, stops the
        program."""
        _check_player("HeadlessRun.move_gamepad_axis", player, call_location())
        if not -1.0 <= Float64(value) <= 1.0:  # NaN included
            _stop(
                "HeadlessRun.move_gamepad_axis",
                String("value must be from -1 to 1, got ", Float64(value)),
                call_location(),
            )
        self._move_gamepad_axis(axis, Float64(value), player)

    def _press(mut self, button: Gamepad, player: Int):
        var time = self._input_time()
        ref input = self._input()
        _connect_up_to(input, player)
        input._gamepads._button_down(player, button, time)

    def _release(mut self, button: Gamepad, player: Int):
        var time = self._input_time()
        self._input()._gamepads._button_up(player, button, time)

    def _move_gamepad_axis(
        mut self, axis: GamepadAxis, value: Float64, player: Int
    ):
        var time = self._input_time()
        ref input = self._input()
        _connect_up_to(input, player)
        # The device takes a stick's y as the system gives it, positive down.
        var is_y = axis == GamepadAxis.LEFT_Y or axis == GamepadAxis.RIGHT_Y
        input._gamepads._axis_moved(
            player, axis.value, -value if is_y else value, time
        )

    def _input(mut self) -> ref[self] Input:
        """The run's input, with the last frame's edges cleared, for what
        happens before the next frame."""
        if not self._has_input:
            self.app()._new_input_frame()
            self._has_input = True
        return Pointer[App, origin_of(self)](
            unsafe_from_address=self._app
        )[].input

    def _input_time(self) -> Float64:
        """When input given now happens, on the `real_elapsed` clock."""
        return self.app().time.real_elapsed


@always_inline
def _check_player(subject: StaticString, player: Int, at: SourceLocation):
    if player < 0:
        _stop(subject, String("player must be 0 or more, got ", player), at)


def _connect_up_to(mut input: Input, player: Int):
    """Connect the gamepads of every player up to `player` that has none. Pads
    take the lowest free slot, so each has its player's number for its id."""
    for id in range(player + 1):
        input._gamepads._connect(id, "Headless gamepad")
