from create.math.vector import Vector
from .gamepad_axis import GamepadAxis
from .gamepad import Gamepad
from .gamepad_event import GamepadEvent, _GamepadEventKind
from .stick import Stick


struct _GamepadState(Copyable, Movable):
    """One slot's gamepad for `Input`: whether a pad is there, its sticks,
    triggers, and buttons, and the frame's events in order. A slot that holds
    no gamepad reads all zero and not connected. `Input` reads it through
    its `gamepad_` methods, by player."""

    comptime STICK_DEAD_ZONE = 0.2
    """How far a stick moves before it reads anything, as a fraction of full
    tilt, until a program sets another. A resting stick sits up to about a quarter of the way off centre on
    a worn pad; 0.2 hides that on most without making small moves sluggish.
    """

    comptime TRIGGER_PRESS = 0.5
    """How far a trigger is pulled before it reads as its button down."""
    comptime TRIGGER_RELEASE = 0.4
    """How far a trigger falls back before its button reads up again: below
    `TRIGGER_PRESS`, so a pull resting near the line stays one press."""

    var connected: Bool
    """Whether a gamepad is in this slot."""
    var connected_this_frame: Bool
    """Whether the gamepad arrived in this slot this frame."""
    var disconnected_this_frame: Bool
    """Whether the gamepad left this slot this frame. Its `name` stays for
    the frame, so a message can say which pad left."""
    var name: String
    """The product name, such as "Xbox Series X Controller": for showing,
    not for telling layouts apart. Empty when the pad reports none."""
    var left_stick: Vector
    """Where the left stick points, y up, inside the unit circle, with the
    dead zone applied; `Vector.ZERO` at rest."""
    var right_stick: Vector
    """Where the right stick points, as `left_stick` does."""
    var left_trigger: Float64
    """How far the left trigger is pulled, from 0 (released) to 1."""
    var right_trigger: Float64
    """How far the right trigger is pulled, from 0 (released) to 1."""
    var button: Gamepad
    """The most recent button pressed (`Gamepad.NONE` before any).
    Kept until the next press."""
    # SDL's id for the pad in this slot, matched against each event's.
    var _id: Int
    # Stick positions as reported, before the dead zone, y up. The dead zone
    # needs both axes of a stick and each event brings one.
    var _dead_zone: Float64
    var _left_raw: Vector
    var _right_raw: Vector
    # 26 buttons and the two triggers, one bit each.
    var _held_buttons: Int
    var _just_pressed_buttons: Int
    var _just_released_buttons: Int
    # The triggers let go while still pulled, as focus loss does, one bit
    # each: none presses again until it falls back below `TRIGGER_RELEASE`.
    var _spent_triggers: Int
    var _events: List[GamepadEvent]

    def __init__(out self):
        self.connected = False
        self.connected_this_frame = False
        self.disconnected_this_frame = False
        self.name = ""
        self.left_stick = Vector.ZERO
        self.right_stick = Vector.ZERO
        self.left_trigger = 0.0
        self.right_trigger = 0.0
        self.button = Gamepad.NONE
        self._id = -1
        self._dead_zone = Self.STICK_DEAD_ZONE
        self._left_raw = Vector.ZERO
        self._right_raw = Vector.ZERO
        self._held_buttons = 0
        self._just_pressed_buttons = 0
        self._just_released_buttons = 0
        self._spent_triggers = 0
        self._events = []

    def events(self) -> ref[self._events] List[GamepadEvent]:
        """This frame's events for this pad, in the order they came: every
        press, release, and axis move, and the pad connecting or
        disconnecting, each with its time. Empty on a frame nothing happened.

        The fields say where the frame ended; the events keep what they
        lose. A button tapped twice in one frame is two presses, though
        `just_pressed` is true once, and an axis event holds the reading
        before the dead zone.
        """
        return self._events

    def is_pressed(self, button: Gamepad) -> Bool:
        """Whether `button` is held right now."""
        return (self._held_buttons & button._bit()) != 0

    def just_pressed(self, button: Gamepad) -> Bool:
        """Whether `button` went down this frame: true once per press."""
        return (self._just_pressed_buttons & button._bit()) != 0

    def just_released(self, button: Gamepad) -> Bool:
        """Whether `button` came up this frame: true once per release."""
        return (self._just_released_buttons & button._bit()) != 0

    def _stick(self, stick: Stick) -> Vector:
        """Where `stick` points."""
        return self.right_stick if stick == Stick.RIGHT else self.left_stick

    def _new_frame(mut self):
        self._just_pressed_buttons = 0
        self._just_released_buttons = 0
        self.connected_this_frame = False
        self.disconnected_this_frame = False
        self._events.clear()  # keeps its storage for the next frame
        # Kept through the frame the pad left in, for saying which one.
        if not self.connected:
            self.name = ""

    def _press(mut self, button: Gamepad, time: Float64 = 0.0):
        if not self.is_pressed(button):
            self.button = button
            self._held_buttons |= button._bit()
            self._just_pressed_buttons |= button._bit()
            self._events.append(
                GamepadEvent(
                    _kind=_GamepadEventKind.PRESS, _button=button, _time=time
                )
            )

    def _release_all(mut self, time: Float64 = 0.0):
        """Let go of every held button, each with its released edge and a
        release event at `time`. A trigger still pulled stays up until it is
        let go and pulled again."""
        comptime TRIGGERS = (
            Gamepad.LEFT_TRIGGER._bit() | Gamepad.RIGHT_TRIGGER._bit()
        )
        self._spent_triggers |= self._held_buttons & TRIGGERS
        self._release_events(self._held_buttons, time)
        self._just_released_buttons |= self._held_buttons
        self._held_buttons = 0

    def _release_events(mut self, buttons: Int, time: Float64):
        """A release event for each button in the mask `buttons`."""
        for value in range(64):
            var button = Gamepad(value)
            if buttons & button._bit():
                self._events.append(
                    GamepadEvent(
                        _kind=_GamepadEventKind.RELEASE,
                        _button=button,
                        _time=time,
                    )
                )

    def _take_frame(mut self, previous: _GamepadState):
        """Keep what `previous`, the pad this one replaces in its slot, did
        this frame: its edges and its events, so the two still agree."""
        self._just_pressed_buttons = previous._just_pressed_buttons
        self._just_released_buttons = previous._just_released_buttons
        self._events = previous._events.copy()

    def _release(mut self, button: Gamepad, time: Float64 = 0.0):
        # Already up when focus loss let go of it: released once, not twice.
        if not self.is_pressed(button):
            return
        self._held_buttons &= ~button._bit()
        self._just_released_buttons |= button._bit()
        self._events.append(
            GamepadEvent(
                _kind=_GamepadEventKind.RELEASE, _button=button, _time=time
            )
        )

    def _trigger_as_button(
        mut self, value: Float64, button: Gamepad, time: Float64
    ):
        if value < Self.TRIGGER_RELEASE:
            self._spent_triggers &= ~button._bit()
            self._release(button, time)
        elif value >= Self.TRIGGER_PRESS and not (
            self._spent_triggers & button._bit()
        ):
            self._press(button, time)

    def _set_axis(mut self, axis: Int, value: Float64, time: Float64 = 0.0):
        """Record one axis reading, `value` as `GamepadAxisMoved` carries it:
        y positive down, which is flipped here. Its axis event comes before
        the trigger's press or release it causes."""
        var reading = value
        if (
            axis == GamepadAxis.LEFT_Y.value
            or axis == GamepadAxis.RIGHT_Y.value
        ):
            reading = -value
        self._events.append(
            GamepadEvent(
                _kind=_GamepadEventKind.AXIS,
                _axis=GamepadAxis(axis),
                _value=reading,
                _time=time,
            )
        )
        if axis == GamepadAxis.LEFT_X.value:
            self._left_raw.x = reading
        elif axis == GamepadAxis.LEFT_Y.value:
            self._left_raw.y = reading
        elif axis == GamepadAxis.RIGHT_X.value:
            self._right_raw.x = reading
        elif axis == GamepadAxis.RIGHT_Y.value:
            self._right_raw.y = reading
        elif axis == GamepadAxis.LEFT_TRIGGER.value:
            self.left_trigger = reading
            self._trigger_as_button(reading, Gamepad.LEFT_TRIGGER, time)
        elif axis == GamepadAxis.RIGHT_TRIGGER.value:
            self.right_trigger = reading
            self._trigger_as_button(reading, Gamepad.RIGHT_TRIGGER, time)
        self._read_sticks()

    def _set_dead_zone(mut self, dead_zone: Float64):
        """Read the sticks with `dead_zone` from now on."""
        self._dead_zone = dead_zone
        self._read_sticks()

    def _read_sticks(mut self):
        self.left_stick = _without_dead_zone(self._left_raw, self._dead_zone)
        self.right_stick = _without_dead_zone(self._right_raw, self._dead_zone)


def _without_dead_zone(raw: Vector, dead_zone: Float64) -> Vector:
    """`raw` with the inner `dead_zone` cut out and the rest stretched
    back over 0..1, capped at the unit circle: a square-gated stick reaches
    past it on the diagonals."""
    var length = raw.magnitude()
    if length <= dead_zone:
        return Vector.ZERO
    var scaled = min((length - dead_zone) / (1.0 - dead_zone), 1.0)
    return raw * (scaled / length)


def _longer(a: Vector, b: Vector) -> Vector:
    """The longer of two vectors, `a` when they are as long."""
    return b if b.magnitude_squared() > a.magnitude_squared() else a


struct _GamepadSlots(Copyable, Movable):
    """Every player's pad, by slot: what `Input`'s `gamepad_` methods read.

    Each pad takes the lowest free slot as it connects and keeps it until it
    disconnects, so unplugging player one leaves player two where they were.
    A disconnected pad leaves an empty `_GamepadState()` behind for the next one.
    """

    var _slots: List[_GamepadState]
    var _dead_zone: Float64
    """The sticks' dead zone, for a pad that connects."""

    def __init__(out self):
        self._slots = []
        self._dead_zone = _GamepadState.STICK_DEAD_ZONE

    def _set_dead_zone(mut self, dead_zone: Float64):
        """Read every pad's sticks with `dead_zone` from now on."""
        self._dead_zone = dead_zone
        for ref pad in self._slots:
            pad._set_dead_zone(dead_zone)

    def _new_frame(mut self):
        for i in range(len(self._slots)):
            self._slots[i]._new_frame()

    def _slot(self, id: Int) -> Int:
        """The slot of the connected pad SDL calls `id`, or -1."""
        for i in range(len(self._slots)):
            if self._slots[i].connected and self._slots[i]._id == id:
                return i
        return -1

    def _merged(self) -> _GamepadState:
        """Every connected pad read as one: a button down on any of them, the
        stick pushed furthest, and the trigger pulled furthest. It leaves out
        what only one pad has: its name, its most recent button, and its
        events."""
        var merged = _GamepadState()
        for ref pad in self._slots:
            merged.connected = merged.connected or pad.connected
            merged.connected_this_frame = (
                merged.connected_this_frame or pad.connected_this_frame
            )
            merged.disconnected_this_frame = (
                merged.disconnected_this_frame or pad.disconnected_this_frame
            )
            merged._held_buttons |= pad._held_buttons
            merged._just_pressed_buttons |= pad._just_pressed_buttons
            merged._just_released_buttons |= pad._just_released_buttons
            merged.left_stick = _longer(merged.left_stick, pad.left_stick)
            merged.right_stick = _longer(merged.right_stick, pad.right_stick)
            merged.left_trigger = max(merged.left_trigger, pad.left_trigger)
            merged.right_trigger = max(merged.right_trigger, pad.right_trigger)
        return merged^

    def _connect(mut self, id: Int, name: String, time: Float64 = 0.0):
        if self._slot(id) != -1:
            return
        var pad = _GamepadState()
        pad.connected = True
        pad.connected_this_frame = True
        pad.name = name
        pad._id = id
        pad._dead_zone = self._dead_zone
        var connected = GamepadEvent(
            _kind=_GamepadEventKind.CONNECT, _time=time
        )
        for i in range(len(self._slots)):
            if not self._slots[i].connected:
                # A pad that left this same frame still gets its edge, and
                # what it did before it left.
                pad.disconnected_this_frame = self._slots[
                    i
                ].disconnected_this_frame
                pad._take_frame(self._slots[i])
                pad._events.append(connected)
                self._slots[i] = pad^
                return
        pad._events.append(connected)
        self._slots.append(pad^)

    def _disconnect(mut self, id: Int, time: Float64 = 0.0):
        var slot = self._slot(id)
        if slot != -1:
            var pad = _GamepadState()
            pad.disconnected_this_frame = True
            pad.name = self._slots[slot].name
            # What it held comes up with it, so a "fire on release" sees the
            # release rather than a button that silently stopped being down,
            # after what the pad sent earlier in the frame.
            self._slots[slot]._release_all(time)
            pad._take_frame(self._slots[slot])
            pad._events.append(
                GamepadEvent(_kind=_GamepadEventKind.DISCONNECT, _time=time)
            )
            self._slots[slot] = pad^

    def _release_all(mut self, time: Float64 = 0.0):
        for i in range(len(self._slots)):
            self._slots[i]._release_all(time)

    def _axis_moved(
        mut self, id: Int, axis: Int, value: Float64, time: Float64 = 0.0
    ):
        var slot = self._slot(id)
        if slot != -1:
            self._slots[slot]._set_axis(axis, value, time)

    def _button_down(mut self, id: Int, button: Gamepad, time: Float64 = 0.0):
        var slot = self._slot(id)
        if slot != -1:
            self._slots[slot]._press(button, time)

    def _button_up(mut self, id: Int, button: Gamepad, time: Float64 = 0.0):
        var slot = self._slot(id)
        if slot != -1:
            self._slots[slot]._release(button, time)
