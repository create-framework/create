"""Internal: the run's input, process-wide. `Input` reads it, and the run
loops fold each frame's events into it."""

from std.ffi import _Global
from std.os import abort
from std.reflection import SourceLocation

from create.math.point import Point
from create.math.vector import Vector
from create._stop import _stop
from .key import Key
from .mouse import Mouse
from ._keyboard import _KeyboardState
from ._mouse import _MouseState
from ._gamepad import _GamepadState, _GamepadSlots
from ._action_map import _ActionMapState
from create.input.input import Input


@fieldwise_init
struct _Rumble(ImplicitlyCopyable, Movable):
    """One `rumble` call, addressed to the pad by SDL's id rather than its
    slot, so the slot it named when called is the one that rumbles."""

    var id: Int
    var low_frequency: Float64
    var high_frequency: Float64
    var seconds: Float64


struct _InputState(Movable):
    """What `Input` reads and sets."""

    var keyboard_key: Key
    """The most recent key pressed (`Key.NONE` before any). Kept until the
    next press; auto-repeat of a held key does not count as one."""
    var typed_text: String
    """The text typed this frame, UTF-8, as characters rather than keys:
    the shift, the keyboard layout, and any input method already applied.
    Empty on most frames, several characters when typing outpaces the frame
    rate. A windowed run takes typed text while `is_text_input_enabled()`,
    or while a `TextField` has focus."""
    var mouse_position: Point
    """Where the pointer is, in screen space: origin at the centre, y up.
    It doesn't follow the camera, since the loop reads a frame's events
    before the `Canvas` exists. Convert it with `camera.to_world`, or
    `canvas.to_local` for the frame a shape is drawn in."""
    var mouse_button: Mouse
    """The most recent mouse button pressed (`Mouse.NONE` before any).
    Kept until the next press."""
    var mouse_movement: Vector
    """How far the pointer moved this frame, in screen units, y up: zero on
    a frame it stayed still. It keeps counting where `mouse_position` stops
    (at the screen's edge, and while the pointer is locked with
    `lock_mouse()`), so it is what a first-person camera or an endless drag
    turns by."""
    var mouse_wheel: Vector
    """This frame's scroll, zero on a frame without any."""
    var mouse_press_position: Point
    """Where the most recent mouse press happened, in screen space.
    Captured from the press itself, so a move later in the same frame
    doesn't overwrite where a click started, and kept until the next press,
    so a drag is `mouse_position - mouse_press_position` for as long as the
    button is down."""
    var _keyboard: _KeyboardState
    var _mouse: _MouseState
    var _gamepads: _GamepadSlots
    var _no_pad: _GamepadState
    """What a slot no pad holds reads as: all zero and not connected."""
    var _actions: List[_ActionMapState]
    """Each player's actions, by player; grown by binding a player's."""
    var _lock_mouse: Bool
    var _text_input: Bool
    var _text_input_requested: Bool
    """Whether a widget with focus asked for text input this frame; see
    `_takes_text_input`."""
    var _keys_used: Bool
    """Whether a widget acted on a key this frame, such as Escape leaving a
    text field, so the built-in actions leave that key alone."""
    var _clipboard: String
    # Counts `set_clipboard` calls, so the windowed loops send each one
    # once, without the dial-sending code needing to write to the input.
    var _clipboard_writes: Int
    # This frame's `rumble` calls, sent by the windowed loops after `update`
    # and dropped at the next frame's start either way.
    var _rumbles: List[_Rumble]
    # How many claimant numbers have been handed out: each reader that
    # shares the devices, such as a `UI`, takes one.
    var _claimants: Int

    def __init__(out self):
        self.keyboard_key = Key.NONE
        self.typed_text = ""
        self.mouse_position = Point(0, 0)
        self.mouse_button = Mouse.NONE
        self.mouse_movement = Vector(0, 0)
        self.mouse_wheel = Vector(0, 0)
        self.mouse_press_position = Point(0, 0)
        self._keyboard = _KeyboardState()
        self._mouse = _MouseState()
        self._gamepads = _GamepadSlots()
        self._no_pad = _GamepadState()
        self._actions = [_ActionMapState._for_player(0)]
        self._lock_mouse = False
        self._text_input = False
        self._text_input_requested = False
        self._keys_used = False
        self._clipboard = ""
        self._clipboard_writes = 0
        self._rumbles = []
        self._claimants = 0

    # Internal: the players' pads and maps.

    def _pad(
        self, player: Int, subject: StaticString, at: SourceLocation
    ) -> ref[self._gamepads._slots[0], self._no_pad] _GamepadState:
        """Player `player`'s pad, or the empty one when no pad is in that
        slot. A negative `player` stops the program, naming `subject`."""
        if player < 0:
            _stop(
                subject,
                String("player must be 0 or more, got ", player),
                at,
            )
        if player < len(self._gamepads._slots):
            return self._gamepads._slots[player]
        return self._no_pad

    def _map(
        self, player: Int, subject: StaticString, at: SourceLocation
    ) -> ref[self._actions[0]] _ActionMapState:
        """Player `player`'s actions, to read. A negative `player`, or one
        whose actions nothing has made yet (no binding and no pad), stops
        the program, naming `subject`."""
        if player < 0:
            _stop(
                subject,
                String("player must be 0 or more, got ", player),
                at,
            )
        if player >= len(self._actions):
            _stop(
                subject,
                String(
                    "player ",
                    player,
                    " has no actions yet; bind them first with Input.bind",
                ),
                at,
            )
        return self._actions[player]

    def _map_to_bind(
        mut self, player: Int, subject: StaticString, at: SourceLocation
    ) -> ref[self._actions[0]] _ActionMapState:
        """Player `player`'s actions, to bind: made with the built-ins if
        they aren't yet. A negative `player` stops the program."""
        if player < 0:
            _stop(
                subject,
                String("player must be 0 or more, got ", player),
                at,
            )
        self._grow_actions(player + 1)
        return self._actions[player]

    # Internal: what the loop and a `UI` call.

    def _request_text_input(mut self):
        """Take typed text for this frame only, over the program's own
        setting: a `TextField` with focus asks every frame. It lapses when
        the frame ends, so text input goes back to the program's setting by
        itself, and `is_text_input_enabled()` keeps reading the program's."""
        self._text_input_requested = True

    def _takes_text_input(self) -> Bool:
        """Whether the window takes typed text this frame: the program
        switched it on, or a widget with focus asked for it."""
        return self._text_input or self._text_input_requested

    def _use_keys(mut self):
        """Say a widget acted on this frame's keys, such as Escape leaving a
        text field, so the built-in actions don't act on them too."""
        self._keys_used = True

    def _new_claimant(mut self) -> Int:
        """A number no other reader of these devices has, to claim the
        keyboard and mouse with."""
        self._claimants += 1
        return self._claimants

    def _start_frame(mut self):
        """Drop last frame's requests as a frame is counted: its rumbles,
        which the windowed loops sent already and the headless one has
        nowhere to send, a widget's request for text input and its use of
        the keys."""
        self._rumbles.clear()
        self._text_input_requested = False
        self._keys_used = False

    def _new_frame(mut self):
        """Clear every device's edges, the movement, the wheel, and the typed
        text, keeping what is held, before a frame's events are folded in."""
        self._keyboard._new_frame()
        self._mouse._new_frame()
        self._gamepads._new_frame()
        self.typed_text = ""
        self.mouse_movement = Vector(0, 0)
        self.mouse_wheel = Vector(0, 0)

    def _set_clipboard(mut self, text: String):
        """Put `text` on the clipboard, for the windowed loops to hand to the
        system with this frame."""
        self._clipboard = text
        self._clipboard_writes += 1

    def _release_held(mut self, time: Float64 = 0.0):
        """Let go of every key and button on every device, each with its
        released edge and a release event at `time`: the window lost focus,
        and what is released while it is away is never reported to it."""
        self._keyboard._release_all(time)
        self._mouse._release_all(self.mouse_position, time)
        self._gamepads._release_all(time)

    def _grow_actions(mut self, players: Int):
        """Make sure the first `players` players have their actions, with
        the built-ins' gamepad buttons, so a `UI` that every pad moves is
        moved by a pad whose player the program never named."""
        while len(self._actions) < players:
            self._actions.append(
                _ActionMapState._for_player(len(self._actions))
            )

    def _read_actions(mut self):
        """Read every player's actions from the devices, once they hold this
        frame's events, before `update`. Every connected pad's player has
        actions, with the built-ins. The pads are read in place: a copy of a
        pad copies its list of events."""
        self._grow_actions(len(self._gamepads._slots))
        ref slots = self._gamepads._slots
        for player in range(len(self._actions)):
            if player < len(slots):
                self._actions[player]._read(
                    self._keyboard, self._mouse, slots[player]
                )
            else:
                self._actions[player]._read(
                    self._keyboard, self._mouse, self._no_pad
                )

    # Internal: folding the window's events in.

    def _key_down(mut self, key: Key, label: Int = 0, time: Float64 = 0.0):
        """A key went down, or auto-repeated if it is held already."""
        if not self._keyboard.is_pressed(key):
            self.keyboard_key = key
        self._keyboard._key_down(key, label, time)

    def _key_up(mut self, key: Key, time: Float64 = 0.0):
        self._keyboard._key_up(key, time)

    def _type_text(mut self, text: String, time: Float64 = 0.0):
        self.typed_text += text
        self._keyboard._type_text(text, time)

    def _mouse_move(
        mut self,
        position: Point,
        movement: Vector = Vector.ZERO,
        time: Float64 = 0.0,
    ):
        self.mouse_position = position
        self.mouse_movement += movement
        self._mouse._move(position, movement, time)

    def _mouse_button_down(
        mut self, button: Mouse, position: Point, time: Float64 = 0.0
    ):
        self.mouse_button = button
        self.mouse_position = position
        self.mouse_press_position = position
        self._mouse._button_down(button, position, time)

    def _mouse_button_up(
        mut self, button: Mouse, position: Point, time: Float64 = 0.0
    ):
        self.mouse_position = position
        self._mouse._button_up(button, position, time)

    def _mouse_scroll(mut self, delta: Vector, time: Float64 = 0.0):
        # Added up: a fast flick or a trackpad sends several in a frame.
        self.mouse_wheel += delta
        self._mouse._scroll(delta, self.mouse_position, time)


def _new_input_state() -> _InputState:
    return _InputState()


comptime _INPUT = _Global["create_run_input", _new_input_state]


def _input() -> Pointer[_InputState, MutUntrackedOrigin]:
    """The run's input state, process-wide: what `Input`'s methods read
    and write, and what the run loops fill."""
    try:
        return _INPUT.get_or_create_ptr()
    except e:
        # Only fails if the runtime cannot allocate the global at all.
        abort(String("create: cannot allocate the run's input (", e, ")"))
