from create.math.number import Number

from .gamepad_axis import GamepadAxis
from .gamepad_button import GamepadButton
from .gamepad_event_kind import GamepadEventKind


struct GamepadEvent(Copyable, ImplicitlyCopyable, Movable, Writable):
    """One thing a gamepad did this frame: a button going down or coming up,
    or a stick or trigger moving. `context.input.gamepad_events(player=player)` lists
    that pad's events in the order they came.

    The gamepad's readings say where the frame ended, and the events keep
    what they lose: a button tapped twice in one frame is two `PRESS`es,
    and of two buttons pressed in one frame, the one that went down first
    comes first in the list.

    ```mojo
    # In `update`: count every tap of the south button.
    for event in context.input.gamepad_events():
        if event.is_press(GamepadButton.SOUTH):
            self.taps += 1
    ```

    A field the kind doesn't use holds its empty value: `button` is
    `GamepadButton.NONE` for `AXIS`, and `axis` is `GamepadAxis.NONE` and
    `value` 0 for `PRESS` and `RELEASE`.
    """

    var kind: GamepadEventKind
    """What happened: `PRESS`, `RELEASE` or `AXIS`."""
    var button: GamepadButton
    """The button that went down or came up, for `PRESS` and `RELEASE`. A
    trigger pulled past `Input.GAMEPAD_TRIGGER_PRESS` is
    `GamepadButton.LEFT_TRIGGER` or `RIGHT_TRIGGER`."""
    var axis: GamepadAxis
    """The axis that moved, for `AXIS`."""
    var value: Float64
    """Where the axis moved to, for `AXIS`: -1 to 1 for a stick, y up, and 0
    to 1 for a trigger. It is the reading as the pad sent it, before the
    stick's dead zone, so it shows every small move."""
    var time: Float64
    """When it happened, in seconds on the `context.time.real_elapsed`
    clock: the moment the system saw it, not the moment the frame read it,
    so it is never later than the frame's `real_elapsed`. It is unaffected
    by the time scale or pause. One that came while `create` was running
    comes before the clock started, and is negative."""

    def __init__(
        out self,
        kind: GamepadEventKind,
        *,
        button: GamepadButton = GamepadButton.NONE,
        axis: GamepadAxis = GamepadAxis.NONE,
        value: Number = 0.0,
        time: Number = 0.0,
    ):
        self.kind = kind
        self.button = button
        self.axis = axis
        self.value = Float64(value)
        self.time = Float64(time)

    def is_press(self, button: GamepadButton) -> Bool:
        """Whether this is `button` going down. Whether a button is held
        now is `Gamepad.is_pressed`."""
        return self.kind == GamepadEventKind.PRESS and self.button == button

    def is_release(self, button: GamepadButton) -> Bool:
        """Whether this is `button` coming up."""
        return self.kind == GamepadEventKind.RELEASE and self.button == button

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "GamepadEvent(kind=",
            self.kind,
            ", button=",
            self.button,
            ", axis=",
            self.axis,
            ", value=",
            self.value,
            ", time=",
            self.time,
            ")",
        )
