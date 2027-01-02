from std.reflection import SourceLocation, call_location

from create.math import Number
from create.math.point import Point
from create.math.vector import Vector
from create._stop import _stop
from .action import Action
from .binding import Binding
from .gamepad_axis import GamepadAxis
from .gamepad import Gamepad
from .gamepad_event import GamepadEvent
from .key import Key
from .keyboard_event import KeyboardEvent
from .mouse import Mouse
from .mouse_event import MouseEvent
from .stick import Stick
from ._keyboard import _KeyboardState
from ._layout import _KeyboardLayout
from ._mouse import _MouseState
from ._gamepad import _GamepadState, _GamepadSlots
from ._action_map import (
    _AXIS,
    _ActionMapState,
    _ActionReading,
    _BUTTONS,
    _VECTOR,
    _unbound_message,
)


@fieldwise_init
struct _Rumble(ImplicitlyCopyable, Movable):
    """One `rumble` call, addressed to the pad by SDL's id rather than its
    slot, so the slot it named when called is the one that rumbles."""

    var id: Int
    var low_frequency: Float64
    var high_frequency: Float64
    var seconds: Float64


struct Input(Copyable, Movable):
    """The run's input: every key, mouse button, gamepad button, and action,
    the mouse's and the gamepads' readings, the typed text, and the input
    settings, such as the mouse lock, text input, and the clipboard. Read as
    `app.input`.

    Before each `update`, the loop folds the frame's events in and reads
    every player's actions, so all of it is settled for the whole frame.

    **Presses.** `is_pressed` is true every frame a key or button is held.
    `just_pressed` and `just_released` report it going down or coming up
    in this frame. Each takes a `Key`, a `Mouse`, a `Gamepad`,
    or an `Action`, so one call reads any of them:
    `app.input.just_pressed(Key.SPACE)`,
    `app.input.is_pressed(Mouse.LEFT)`. A gamepad button and an
    action are read for player one unless `player=` says otherwise, and for
    anyone with `player=None`.

    **Readings.** What belongs to one device starts with its name: the
    mouse's `mouse_position` and `mouse_wheel`, the keyboard's
    `keyboard_events()`, player two's `gamepad_left_stick(player=1)`.
    Typed text is `typed_text`, with the shift, the keyboard layout, and
    any input method already applied.

    **Actions** name what the player does, such as "jump", rather than the
    key that does it. Bind them with `bind`, `bind_axis`, and
    `bind_vector`, and read them with the press calls, `axis`, and
    `vector`.

    Held keys and buttons persist from frame to frame, and the edges, the
    movement, the wheel, the typed text, and the events clear. Read it and
    don't write it: the loop carries it into the next frame.
    """

    comptime GAMEPAD_STICK_DEAD_ZONE = _GamepadState.STICK_DEAD_ZONE
    """How far a gamepad's stick moves before it reads anything, as a
    fraction of full tilt, until `set_gamepad_stick_dead_zone` changes it. A
    resting stick sits up to about a quarter of the way off centre on a worn
    pad; 0.2 hides that on most without making small moves sluggish."""
    comptime GAMEPAD_TRIGGER_PRESS = _GamepadState.TRIGGER_PRESS
    """How far a gamepad's trigger is pulled before it reads as its button
    down."""
    comptime GAMEPAD_TRIGGER_RELEASE = _GamepadState.TRIGGER_RELEASE
    """How far a trigger falls back before its button reads up again: below
    `GAMEPAD_TRIGGER_PRESS`, so a pull resting near the line stays one
    press."""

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
    var mouse_movement: Vector
    """How far the pointer moved this frame, in screen units, y up: zero on
    a frame it stayed still. It keeps counting where `mouse_position` stops
    (at the screen's edge, and while the pointer is locked with
    `lock_mouse()`), so it is what a first-person camera or an endless drag
    turns by."""
    var mouse_wheel: Vector
    """This frame's scroll, zero on a frame without any."""
    var _keyboard_key: Key
    var _mouse_button: Mouse
    var _keyboard: _KeyboardState
    var _mouse: _MouseState
    var _gamepads: _GamepadSlots
    var _no_pad: _GamepadState
    """What a slot no pad holds reads as: all zero and not connected."""
    var _actions: List[_ActionMapState]
    """Each player's actions, by player; grown by binding a player's."""
    var _new_player: _ActionMapState
    """What a player past those of `_actions` reads: the built-in actions, as
    every player starts with them, none of them down."""
    var _lock_mouse: Bool
    var _text_input: Bool
    var _text_input_requested: Bool
    """Whether a widget with focus asked for text input this frame; see
    `_takes_text_input`."""
    var _keys_used: Bool
    """Whether a widget acted on a key this frame, such as Escape leaving a
    text field, so the built-in actions leave that key alone."""
    var _layout: _KeyboardLayout
    """What the user's keyboard prints on its keys, which the windowed loops
    keep as it changes."""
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
        self.typed_text = ""
        self.mouse_position = Point(0, 0)
        self.mouse_movement = Vector(0, 0)
        self.mouse_wheel = Vector(0, 0)
        self._keyboard_key = Key.NONE
        self._mouse_button = Mouse.NONE
        self._keyboard = _KeyboardState()
        self._mouse = _MouseState()
        self._gamepads = _GamepadSlots()
        self._no_pad = _GamepadState()
        self._actions = [_ActionMapState._for_player(0)]
        self._new_player = _ActionMapState._for_player(1)
        self._lock_mouse = False
        self._text_input = False
        self._text_input_requested = False
        self._keys_used = False
        self._layout = _KeyboardLayout()
        self._clipboard = ""
        self._clipboard_writes = 0
        self._rumbles = []
        self._claimants = 0

    # Presses: a key, a mouse button, a gamepad button, or an action.

    def is_pressed(self, key: Key, *, by_label: Bool = False) -> Bool:
        """Whether `key` is held right now: true every frame it stays down.

        With `by_label`, `key` is the key with that label on the user's
        keyboard, rather than the one in its place on a US keyboard."""
        return self._keyboard.is_pressed(key, by_label=by_label)

    def is_pressed(self, button: Mouse) -> Bool:
        """Whether the mouse's `button` is held right now."""
        return self._mouse.is_pressed(button)

    @always_inline
    def is_pressed(self, button: Gamepad, *, player: Optional[Int] = 0) -> Bool:
        """Whether player `player`'s gamepad holds `button` right now, or
        anyone's with `player=None`. A slot no pad holds reads as nothing
        down. A negative `player` stops the program."""
        if not player:
            return self._gamepads._merged().is_pressed(button)
        return self._pad(
            player.value(), "Input.is_pressed", call_location()
        ).is_pressed(button)

    @always_inline
    def is_pressed(
        self, shortcut: Binding, *, player: Optional[Int] = 0
    ) -> Bool:
        """Whether `shortcut` is held right now, such as
        `Binding(Key.S, ctrl=True)`: its key with exactly the modifiers it
        needs, so Ctrl+Shift+S isn't Ctrl+S. For a shortcut read in one place;
        bind an action for one the player can change. A gamepad button is
        read on player `player`'s gamepad, or anyone's with `player=None`. A
        negative `player` stops the program."""
        if not player:
            return shortcut._is_pressed_alone(
                self._keyboard, self._mouse, self._gamepads._merged()
            )
        return shortcut._is_pressed_alone(
            self._keyboard,
            self._mouse,
            self._pad(player.value(), "Input.is_pressed", call_location()),
        )

    @always_inline
    def is_pressed(self, action: Action, *, player: Optional[Int] = 0) -> Bool:
        """Whether one of player `player`'s bindings of `action` is held
        right now, or anyone's with `player=None`: true every frame it stays
        down. An action never bound, or bound as an axis or a vector, stops
        the program."""
        return self._action(
            action, _BUTTONS, player, "Input.is_pressed", call_location()
        ).held

    def just_pressed(self, key: Key, *, by_label: Bool = False) -> Bool:
        """Whether `key` went down this frame: true once per press.

        With `by_label`, `key` is the key with that label on the user's
        keyboard, rather than the one in its place on a US keyboard."""
        return self._keyboard.just_pressed(key, by_label=by_label)

    def just_pressed(self, button: Mouse) -> Bool:
        """Whether the mouse's `button` went down this frame: true once per
        click. `mouse_press_position(button)` is where it happened."""
        return self._mouse.just_pressed(button)

    @always_inline
    def just_pressed(
        self, button: Gamepad, *, player: Optional[Int] = 0
    ) -> Bool:
        """Whether `button` went down on player `player`'s gamepad this
        frame, or on anyone's with `player=None`: true once per press. A
        negative `player` stops the program."""
        if not player:
            return self._gamepads._merged().just_pressed(button)
        return self._pad(
            player.value(), "Input.just_pressed", call_location()
        ).just_pressed(button)

    @always_inline
    def just_pressed(
        self, shortcut: Binding, *, player: Optional[Int] = 0
    ) -> Bool:
        """Whether `shortcut` went down this frame, such as
        `Binding(Key.S, ctrl=True, by_label=True)`: true once per press of
        its key with exactly the modifiers it needs, so Ctrl+Shift+S isn't
        Ctrl+S. For a shortcut read in one place; bind an action for one the
        player can change. A gamepad button is read on player `player`'s
        gamepad, or anyone's with `player=None`. A negative `player` stops
        the program."""
        if not player:
            return shortcut._just_pressed_alone(
                self._keyboard,
                self._mouse,
                self._gamepads._merged(),
                repeats=False,
            )
        return shortcut._just_pressed_alone(
            self._keyboard,
            self._mouse,
            self._pad(player.value(), "Input.just_pressed", call_location()),
            repeats=False,
        )

    @always_inline
    def just_pressed(
        self, action: Action, *, player: Optional[Int] = 0
    ) -> Bool:
        """Whether player `player`'s `action` started this frame, or anyone's
        with `player=None`: true once, however many of its bindings went
        down. An action never bound, or bound as an axis or a vector, stops
        the program."""
        return self._action(
            action, _BUTTONS, player, "Input.just_pressed", call_location()
        ).just_pressed

    def just_released(self, key: Key, *, by_label: Bool = False) -> Bool:
        """Whether `key` came up this frame: true once per release.

        With `by_label`, `key` is the key with that label on the user's
        keyboard, rather than the one in its place on a US keyboard."""
        return self._keyboard.just_released(key, by_label=by_label)

    def just_released(self, button: Mouse) -> Bool:
        """Whether the mouse's `button` came up this frame: true once."""
        return self._mouse.just_released(button)

    @always_inline
    def just_released(
        self, button: Gamepad, *, player: Optional[Int] = 0
    ) -> Bool:
        """Whether `button` came up on player `player`'s gamepad this frame,
        or on anyone's with `player=None`: true once per release. A negative
        `player` stops the program."""
        if not player:
            return self._gamepads._merged().just_released(button)
        return self._pad(
            player.value(), "Input.just_released", call_location()
        ).just_released(button)

    @always_inline
    def just_released(
        self, action: Action, *, player: Optional[Int] = 0
    ) -> Bool:
        """Whether player `player`'s `action` ended this frame, or anyone's
        with `player=None`: the last of its held bindings came up. An action
        never bound, or bound as an axis or a vector, stops the program."""
        return self._action(
            action, _BUTTONS, player, "Input.just_released", call_location()
        ).just_released

    def just_typed(self, key: Key, *, by_label: Bool = False) -> Bool:
        """Whether `key` went down or auto-repeated this frame: true once
        per press, then at the system's repeat rate while held, so an
        editing key such as Backspace keeps acting.

        With `by_label`, `key` is the key with that label on the user's
        keyboard, rather than the one in its place on a US keyboard."""
        return self._keyboard.just_typed(key, by_label=by_label)

    @always_inline
    def just_typed(
        self, shortcut: Binding, *, player: Optional[Int] = 0
    ) -> Bool:
        """Whether `shortcut` went down or its key repeated this frame, such as
        `Binding(Key.Z, ctrl=True, by_label=True)` to undo again and again
        while held: its key with exactly the modifiers it needs. A mouse or a
        gamepad button only goes down; bind it to an action for it to repeat.
        A gamepad button is read on player `player`'s gamepad, or anyone's
        with `player=None`. A negative `player` stops the program."""
        if not player:
            return shortcut._just_pressed_alone(
                self._keyboard,
                self._mouse,
                self._gamepads._merged(),
                repeats=True,
            )
        return shortcut._just_pressed_alone(
            self._keyboard,
            self._mouse,
            self._pad(player.value(), "Input.just_typed", call_location()),
            repeats=True,
        )

    @always_inline
    def just_typed(self, action: Action, *, player: Optional[Int] = 0) -> Bool:
        """Whether player `player`'s `action` started or repeated this frame,
        or anyone's with `player=None`: true as it starts, then again and
        again while it is held, such as to step through a menu. A key
        repeats at the system's rate, and a mouse or a gamepad button 10
        times a second once it has been held for 0.4 seconds, by the real
        clock, so a paused game's menu repeats too. An action never bound, or
        bound as an axis or a vector, stops the program."""
        return self._action(
            action, _BUTTONS, player, "Input.just_typed", call_location()
        ).just_typed

    # Each device's most recent press.

    def keyboard_key(self) -> Key:
        """The most recent key pressed (`Key.NONE` before any). Kept until
        the next press; auto-repeat of a held key does not count as one."""
        return self._keyboard_key

    def mouse_button(self) -> Mouse:
        """The most recent mouse button pressed (`Mouse.NONE` before any).
        Kept until the next press."""
        return self._mouse_button

    def mouse_press_position(self, button: Mouse = Mouse.LEFT) -> Point:
        """Where the most recent press of the mouse's `button` happened, in
        screen space: the left button unless another is named, and
        `Point(0, 0)` before any.

        Taken from the press itself, so a move later in the same frame
        doesn't change where a click started. Kept until the same button is
        pressed again, so a drag is
        `mouse_position - mouse_press_position()` for as long as the button
        is down, whichever other buttons are pressed meanwhile.
        """
        return self._mouse.press_position(button)

    @always_inline
    def gamepad_button(self, *, player: Int = 0) -> Gamepad:
        """The most recent button pressed on player `player`'s gamepad
        (`Gamepad.NONE` before any). Kept until the next press. A
        negative `player` stops the program."""
        return self._pad(player, "Input.gamepad_button", call_location()).button

    # The devices' event logs.

    def keyboard_events(
        self,
    ) -> ref[self._keyboard._events] List[KeyboardEvent]:
        """This frame's keyboard events, in the order they came: every
        press, repeat, and release, and the text typed, each with its time.
        Empty on a frame nothing happened.

        The presses say where the frame ended; the events keep what they
        lose. Down, up, and down again in one frame are two presses,
        though `just_pressed` is true once, and two keys pressed in the
        same frame come in the order they went down.
        """
        return self._keyboard._events

    def mouse_events(self) -> ref[self._mouse._events] List[MouseEvent]:
        """This frame's mouse events, in the order they came: every move,
        press, release, and scroll, each with the pointer's position and its
        time. Empty on a frame nothing happened.

        The readings say where the frame ended; the events keep what they
        lose. Three moves in a frame are three events, though
        `mouse_position` holds only the last, and two clicks in one frame
        are two presses, each where it happened.
        """
        return self._mouse._events

    @always_inline
    def gamepad_events(
        self, *, player: Int = 0
    ) -> ref[self._gamepads._slots[0]._events, self._no_pad._events] List[
        GamepadEvent
    ]:
        """This frame's events for player `player`'s gamepad, in the order
        they came: the pad connecting or disconnecting, and every press,
        release, and axis move, each with its time. Empty on a frame nothing
        happened.

        A button tapped twice in one frame is two presses, though
        `just_pressed` is true once, and an axis event holds the reading
        before the dead zone. A negative `player` stops the program.
        """
        return self._pad(
            player, "Input.gamepad_events", call_location()
        )._events

    # The gamepads, by player.

    @always_inline
    def is_gamepad_connected(self, *, player: Optional[Int] = 0) -> Bool:
        """Whether a gamepad is in player `player`'s slot, or in anyone's
        with `player=None`. `gamepad_players` lists every player with one.

        Each pad takes the lowest free slot as it connects and keeps it until
        it disconnects, so unplugging player one leaves player two where
        they were. A slot no pad holds reads all zero and nothing down, so a
        program can read player two's pad before one is plugged in. A
        negative `player` stops the program.
        """
        if not player:
            return self._gamepads._merged().connected
        return self._pad(
            player.value(), "Input.is_gamepad_connected", call_location()
        ).connected

    def gamepad_players(self) -> List[Int]:
        """The players with a gamepad connected, from the lowest: `[0, 2]`
        once player 1's is unplugged.

        ```mojo
        # In `update`: move each player who has a pad.
        for player in app.input.gamepad_players():
            self.move(player, app.input.gamepad_left_stick(player=player))
        ```
        """
        var players = List[Int]()
        for i in range(len(self._gamepads._slots)):
            if self._gamepads._slots[i].connected:
                players.append(i)
        return players^

    @always_inline
    def gamepad_just_connected(self, *, player: Optional[Int] = 0) -> Bool:
        """Whether a gamepad arrived in player `player`'s slot this frame, or
        in anyone's with `player=None`: the frame to show "Player 2 joined".
        A negative `player` stops the program."""
        if not player:
            return self._gamepads._merged().connected_this_frame
        return self._pad(
            player.value(), "Input.gamepad_just_connected", call_location()
        ).connected_this_frame

    @always_inline
    def gamepad_just_disconnected(self, *, player: Optional[Int] = 0) -> Bool:
        """Whether the gamepad left player `player`'s slot this frame, or
        anyone's with `player=None`: the frame to pause. Its `gamepad_name` stays for the frame, so a message
        can say which pad left. A negative `player` stops the program."""
        if not player:
            return self._gamepads._merged().disconnected_this_frame
        return self._pad(
            player.value(), "Input.gamepad_just_disconnected", call_location()
        ).disconnected_this_frame

    @always_inline
    def gamepad_name(self, *, player: Int = 0) -> String:
        """The product name of player `player`'s gamepad, such as "Xbox
        Series X Controller": for showing, not for telling layouts apart.
        Empty when the pad reports none, or no pad is there. A negative
        `player` stops the program."""
        return self._pad(player, "Input.gamepad_name", call_location()).name

    @always_inline
    def gamepad_left_stick(self, *, player: Optional[Int] = 0) -> Vector:
        """Where the left stick of player `player`'s gamepad points: y up,
        inside the unit circle, so
        `position += input.gamepad_left_stick() * speed * time.delta` moves
        at `speed` at full tilt and never faster on a diagonal. A radial dead
        zone, `gamepad_stick_dead_zone()`, is cut out and the rest stretched,
        so a resting stick reads exactly `Vector.ZERO` and still eases up
        from zero past it. With `player=None`, it is the left stick pushed
        furthest of anyone's. A negative `player` stops the program."""
        if not player:
            return self._gamepads._merged().left_stick
        return self._pad(
            player.value(), "Input.gamepad_left_stick", call_location()
        ).left_stick

    @always_inline
    def gamepad_right_stick(self, *, player: Optional[Int] = 0) -> Vector:
        """Where the right stick of player `player`'s gamepad points, as
        `gamepad_left_stick` reads the left. A negative `player` stops the
        program."""
        if not player:
            return self._gamepads._merged().right_stick
        return self._pad(
            player.value(), "Input.gamepad_right_stick", call_location()
        ).right_stick

    @always_inline
    def gamepad_stick(
        self, stick: Stick, *, player: Optional[Int] = 0
    ) -> Vector:
        """Where `stick` of player `player`'s gamepad points: what
        `gamepad_left_stick` or `gamepad_right_stick` reads, for a stick the
        player chose. A negative `player` stops the program."""
        if not player:
            return self._gamepads._merged()._stick(stick)
        return self._pad(
            player.value(), "Input.gamepad_stick", call_location()
        )._stick(stick)

    @always_inline
    def gamepad_left_trigger(self, *, player: Optional[Int] = 0) -> Float64:
        """How far the left trigger of player `player`'s gamepad is pulled,
        from 0 (released) to 1. A trigger is also a button,
        `Gamepad.LEFT_TRIGGER`, down from `GAMEPAD_TRIGGER_PRESS` and
        up again below `GAMEPAD_TRIGGER_RELEASE`. With `player=None`, it is
        the left trigger pulled furthest of anyone's. A negative `player`
        stops the program."""
        if not player:
            return self._gamepads._merged().left_trigger
        return self._pad(
            player.value(), "Input.gamepad_left_trigger", call_location()
        ).left_trigger

    @always_inline
    def gamepad_right_trigger(self, *, player: Optional[Int] = 0) -> Float64:
        """How far the right trigger of player `player`'s gamepad is pulled,
        from 0 (released) to 1, as `gamepad_left_trigger` reads the left.
        A negative `player` stops the program."""
        if not player:
            return self._gamepads._merged().right_trigger
        return self._pad(
            player.value(), "Input.gamepad_right_trigger", call_location()
        ).right_trigger

    @always_inline
    def rumble(
        mut self,
        seconds: Number,
        low_frequency: Number = 1.0,
        high_frequency: Number = 1.0,
        *,
        player: Int = 0,
    ):
        """Shake player `player`'s gamepad for `seconds`.

        Most pads have two motors: `low_frequency` is the heavy one, a thud
        or an engine, and `high_frequency` the light buzz; each is 0 (off) to
        1 (full). Both at full by default, so `app.input.rumble(0.2)` is
        a short jolt. A new rumble replaces the one running, so
        `app.input.rumble(0)` stops it early, as a negative `seconds`
        does. Sent after `update`
        returns; a pad without motors, an empty slot, and a headless run
        ignore it. A negative `player` stops the program.
        """
        ref pad = self._pad(player, "Input.rumble", call_location())
        if pad.connected:
            self._rumbles.append(
                _Rumble(
                    pad._id,
                    Float64(low_frequency),
                    Float64(high_frequency),
                    Float64(seconds),
                )
            )

    # Actions.

    @always_inline
    def bind(mut self, action: Action, *bindings: Binding, player: Int = 0):
        """Bind each of `bindings` to player `player`'s `action`, beside any
        it already has, to read it with `is_pressed`, `just_pressed`, and
        `just_released`. A binding it already has is not added twice.

        ```mojo
        # In `__init__`:
        app.input.bind("jump", Key.SPACE, Key.W, Gamepad.SOUTH)

        # In `update`:
        if app.input.just_pressed("jump"):
            self.jump()
        ```

        An action is read as a device is: `is_pressed` is true every frame one
        of its bindings is held, and `just_pressed` and `just_released`
        report the action starting and ending in this frame. Its bindings
        merge, so pressing Space while W already holds "jump" is not a
        second press. Of key bindings on the same key, only those needing
        the most modifiers count, so Ctrl+S held doesn't also read as S.

        The loop reads the bindings once a frame, before `update`, so an
        action bound or unbound during `update` reads its new bindings from
        the next frame. A gamepad binding reads player `player`'s pad; a key
        or mouse button reads the keyboard or the mouse, whichever player
        it is bound for.

        Every player starts with the built-in actions (see `Action`):
        player 0's with their keys, such as `Action.FULLSCREEN` on F11 and
        Alt+Enter, and every player's with their gamepad buttons, such as
        `Action.UI_ACCEPT` on the south button.

        Reading an action that was never bound stops the program, naming
        it, so a mistyped name is caught at once rather than reading as
        never pressed. So does reading an action in a way it isn't bound
        for, such as `is_pressed` on a vector, binding an action in another way
        than it is bound already, and a negative `player`.
        """
        comptime subject = "Input.bind"
        var at = call_location()
        var list = List[Binding]()
        for binding in bindings:
            list.append(binding)
        self._map_to_bind(player, subject, at)._bind(action, list, subject, at)

    @always_inline
    def bind_axis(
        mut self,
        action: Action,
        *,
        negative: Binding = Key.NONE,
        positive: Binding = Key.NONE,
        gamepad_axis: Optional[GamepadAxis] = None,
        player: Int = 0,
    ):
        """Bind player `player`'s `action` as an axis, read with `axis` as a
        number from -1 to 1: `negative` held reads -1, `positive` held reads
        1, and `gamepad_axis` adds how far a stick is pushed. A trigger as
        `negative` or `positive` reads how far it is pulled, so two of them
        are opposites, and the mouse's wheel, such as `Mouse.WHEEL_UP`, how
        many notches it turned this frame. Each is optional, and a call adds to what `action` already
        has, so a second call binds more keys. An action bound as buttons or
        a vector stops the program: unbind it first. So does a built-in
        action, which is always bound as buttons.

        ```mojo
        # In `__init__`: Q and E, or the right stick's sideways push, turn.
        app.input.bind_axis(
            "turn", negative=Key.Q, positive=Key.E, gamepad_axis=GamepadAxis.RIGHT_X
        )
        # The left trigger brakes as the right one accelerates.
        app.input.bind_axis(
            "drive", negative=Gamepad.LEFT_TRIGGER, positive=Gamepad.RIGHT_TRIGGER
        )
        ```
        """
        comptime subject = "Input.bind_axis"
        var at = call_location()
        self._map_to_bind(player, subject, at)._bind_axis(
            action, negative, positive, gamepad_axis, subject, at
        )

    @always_inline
    def bind_vector(
        mut self,
        action: Action,
        *,
        left: Binding = Key.NONE,
        right: Binding = Key.NONE,
        down: Binding = Key.NONE,
        up: Binding = Key.NONE,
        stick: Optional[Stick] = None,
        player: Int = 0,
    ):
        """Bind player `player`'s `action` as a vector, read with `vector`
        as a `Vector` inside the unit circle: each of `left`, `right`,
        `down`, and `up` held pulls it that way, and `stick` adds where that
        stick points. Each is optional, and a call adds to what `action`
        already has, so a second call binds the arrows beside WASD. An
        action bound as buttons or an axis stops the program: unbind it
        first. So does a built-in action, which is always bound as buttons.

        ```mojo
        # In `__init__`: WASD, the arrows or the left stick move.
        app.input.bind_vector(
            "move", left=Key.A, right=Key.D, down=Key.S, up=Key.W, stick=Stick.LEFT
        )
        app.input.bind_vector(
            "move", left=Key.LEFT, right=Key.RIGHT, down=Key.DOWN, up=Key.UP
        )
        ```
        """
        comptime subject = "Input.bind_vector"
        var at = call_location()
        self._map_to_bind(player, subject, at)._bind_vector(
            action, left, right, down, up, stick, subject, at
        )

    @always_inline
    def unbind(mut self, action: Action, *, player: Int = 0):
        """Remove every binding from player `player`'s `action`, which then
        reads as never down, or as zero. Binding it again starts from none,
        in any way (a built-in action only as buttons), which is how a
        program changes an action's keys.

        ```mojo
        # In `__init__`: the jump key, read from a settings file.
        app.input.unbind("jump")
        app.input.bind("jump", Binding.from_name(name).or_else(Key.SPACE))
        ```
        """
        self._map_to_bind(player, "Input.unbind", call_location())._unbind(
            action
        )

    @always_inline
    def bindings(
        self,
        action: Action,
        *,
        direction: Optional[Vector] = None,
        player: Int = 0,
    ) -> List[Binding]:
        """The keys and buttons bound to player `player`'s `action`, in the
        order they were bound; empty for an action that was never bound. A
        stick or a gamepad axis is not a `Binding`, so it isn't listed.

        With `direction`, only those that pull a vector that way:
        `Vector.LEFT`, `RIGHT`, `DOWN`, or `UP`. An axis's `negative` ones
        pull `Vector.LEFT`, and its `positive` ones `Vector.RIGHT`.

        ```mojo
        # In `update`, on a settings screen: show the keys that move left.
        for binding in app.input.bindings("move", direction=Vector.LEFT):
            canvas.text(app.input.label(binding), (0, 0))
        ```
        """
        return self._map(player, "Input.bindings", call_location())._bindings(
            action, direction
        )

    def label(self, binding: Binding) -> String:
        """What to call a key or a button on a screen, such as in "Press E to
        open" or a list of the controls: `"Space"`, `"Ctrl+Z"`,
        `"Left Mouse Button"`, `"Gamepad South"`. Takes a `Key`, a `Mouse`, a
        `Gamepad`, or a `Binding`, such as one of those `bindings` lists.

        A key is called what the user's own keyboard prints on it, in upper
        case: `label(Key.W)` is `"Z"` on a French keyboard. It follows the
        layout as the user changes it. A headless run has a US one. To save a
        binding rather than show it, use `Binding.name`, which is the same on
        every keyboard.
        """
        return binding._label(self._layout)

    @always_inline
    def axis(self, action: Action, *, player: Optional[Int] = 0) -> Float64:
        """The axis player `player`'s `action` reads this frame, from -1 to
        1: the keys held and the gamepad axes added up, and capped at -1 and
        1. Opposite keys held together cancel out. With `player=None`, it is
        the reading furthest from zero of anyone's. An action never bound, or
        not bound as an axis, stops the program."""
        return self._action(
            action, _AXIS, player, "Input.axis", call_location()
        ).value.x

    @always_inline
    def vector(self, action: Action, *, player: Optional[Int] = 0) -> Vector:
        """The vector player `player`'s `action` reads this frame: the keys
        held and the sticks added up, and shortened to a magnitude of 1 if
        longer, so two keys held on a diagonal move no faster than one. Use
        it as a velocity's direction:
        `position + app.input.vector("move") * speed * delta`. With
        `player=None`, it is the longest of anyone's. An action never bound,
        or not bound as a vector, stops the program."""
        return self._action(
            action, _VECTOR, player, "Input.vector", call_location()
        ).value

    # The input settings.

    def gamepad_stick_dead_zone(self) -> Float64:
        """How far a gamepad's stick moves before it reads anything, as a
        fraction of full tilt: `GAMEPAD_STICK_DEAD_ZONE` unless the program
        set another."""
        return self._gamepads._dead_zone

    @always_inline
    def set_gamepad_stick_dead_zone(mut self, dead_zone: Number):
        """Set how far every gamepad's sticks move before they read anything,
        as a fraction of full tilt: 0 reads the smallest move, and a worn pad
        whose sticks drift needs more. Past it, a stick still eases up from
        zero and still reaches 1 at full tilt. A `dead_zone` below 0, of 1 or
        more, or NaN stops the program.

        The sticks read with it at once, and an action bound to one from the
        next frame. `GamepadEvent`s leave every dead zone out.
        """
        var value = Float64(dead_zone)
        if not 0 <= value < 1:
            _stop(
                "Input.set_gamepad_stick_dead_zone",
                String(
                    "dead_zone must be 0 or more and less than 1, got ", value
                ),
                call_location(),
            )
        self._gamepads._set_dead_zone(value)

    def is_mouse_locked(self) -> Bool:
        """Whether the program has asked to lock the mouse pointer. Starts
        off and reads back as soon as `set_mouse_locked` returns. The loop
        applies the request to the window with the frame it was made in."""
        return self._lock_mouse

    def set_mouse_locked(mut self, enabled: Bool):
        """Lock the pointer to the window, for a first-person camera or an
        endless drag: it is hidden and held in place, and the mouse reports
        only `mouse_movement`, which keeps counting where a free pointer
        would stop at the screen's edge. `False` lets it go.

        Applied with the frame it is set in. Unlock it for a pause menu,
        where the pointer is needed again. A headless run, and a video
        driver without a pointer, ignore it. For a fixed choice,
        `lock_mouse()` and `unlock_mouse()` read better.
        """
        self._lock_mouse = enabled

    def lock_mouse(mut self):
        """Lock the pointer to the window: it is hidden and held in place,
        and the mouse reports only `mouse_movement`. Applied with the frame
        it is set in. See `set_mouse_locked`."""
        self.set_mouse_locked(True)

    def unlock_mouse(mut self):
        """Let the pointer go again, as it is by default: shown, and free to
        leave the window. Applied with the frame it is set in."""
        self.set_mouse_locked(False)

    def is_text_input_enabled(self) -> Bool:
        """Whether the window is asked to take typed text. Starts off."""
        return self._text_input

    def set_text_input_enabled(mut self, enabled: Bool):
        """Take typed text, or stop.

        Off by default. Switch it on to read `typed_text` in a windowed run.
        A `TextField` with focus takes typed text whatever this says, and
        leaves it as the program set it when focus moves away. While text
        input is on, the system may show an input method's composition
        window or an on-screen keyboard.

        Applied with the frame it is set in. A headless run ignores it:
        there, text is whatever the program feeds in. For a fixed choice,
        `enable_text_input()` and `disable_text_input()` read better.
        """
        self._text_input = enabled

    def enable_text_input(mut self):
        """Take typed text, to read `typed_text` in a windowed run. Applied
        with the frame it is set in. See `set_text_input_enabled`."""
        self.set_text_input_enabled(True)

    def disable_text_input(mut self):
        """Stop taking typed text, as by default. A `TextField` with focus
        still takes it. Applied with the frame it is set in."""
        self.set_text_input_enabled(False)

    def clipboard(self) -> String:
        """The system clipboard's text, empty when it holds none.

        Read as it changes, so this costs nothing and is the same all frame:
        another program's copy shows from the next frame. A headless run has
        a clipboard of its own, empty to start.
        """
        return self._clipboard

    def set_clipboard(mut self, text: String):
        """Put `text` on the system clipboard, for pasting anywhere.

        Reads back at once; the windowed loops hand it to the system with
        the frame it is set in.
        """
        self._clipboard = text
        self._clipboard_writes += 1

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

    def _action(
        self,
        action: Action,
        kind: Int,
        player: Optional[Int],
        subject: StaticString,
        at: SourceLocation,
    ) -> _ActionReading:
        """What player `player`'s `action` reads this frame, or every player's
        that has it bound for `None`. Stops the program, naming `subject`,
        when no one asked about has it bound, or not as `kind`."""
        var reading = _ActionReading()
        if player:
            var map = Pointer(to=self._map(player.value(), subject, at))
            reading.merge(
                map[]._state(action, kind, player.value(), subject, at)
            )
            return reading
        var found = False
        for i in range(len(self._actions)):
            if self._actions[i]._find(action) != -1:
                found = True
                reading.merge(
                    self._actions[i]._state(action, kind, i, subject, at)
                )
        if not found:
            _stop(subject, _unbound_message(action, 0), at)
        return reading

    def _map(
        self, player: Int, subject: StaticString, at: SourceLocation
    ) -> ref[self._actions[0], self._new_player] _ActionMapState:
        """Player `player`'s actions, to read: the built-in ones, none of them
        down, for a player nothing has made any for yet (no binding and no
        pad). A negative `player` stops the program, naming `subject`."""
        if player < 0:
            _stop(
                subject,
                String("player must be 0 or more, got ", player),
                at,
            )
        if player < len(self._actions):
            return self._actions[player]
        return self._new_player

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

    def _release_held(mut self, time: Float64 = 0.0):
        """Let go of every key and button on every device, each with its
        released edge and a release event at `time`: the window lost focus,
        and what is released while it is away is never reported to it."""
        var modifiers = self._keyboard._modifiers()
        self._keyboard._release_all(time)
        self._mouse._release_all(self.mouse_position, time, modifiers)
        self._gamepads._release_all(time)

    def _grow_actions(mut self, players: Int):
        """Make sure the first `players` players have their actions, with
        the built-ins' gamepad buttons, so a `UI` that every pad moves is
        moved by a pad whose player the program never named."""
        while len(self._actions) < players:
            self._actions.append(
                _ActionMapState._for_player(len(self._actions))
            )

    def _read_actions(mut self, now: Float64 = 0.0):
        """Read every player's actions from the devices, once they hold this
        frame's events, before `update`, at `now`, the real time in seconds,
        which a held button repeats by. Every connected pad's player has
        actions, with the built-ins. The pads are read in place: a copy of a
        pad copies its list of events."""
        self._grow_actions(len(self._gamepads._slots))
        ref slots = self._gamepads._slots
        for player in range(len(self._actions)):
            if player < len(slots):
                self._actions[player]._read(
                    self._keyboard, self._mouse, slots[player], now
                )
            else:
                self._actions[player]._read(
                    self._keyboard, self._mouse, self._no_pad, now
                )

    # Internal: folding the window's events in.

    def _key_down(mut self, key: Key, keycode: Int = 0, time: Float64 = 0.0):
        """A key went down, or auto-repeated if it is held already. `keycode`
        is SDL's for it, the label it has on the user's layout, or 0."""
        if key != Key.NONE and not self._keyboard.is_pressed(key):
            self._keyboard_key = key
        self._keyboard._key_down(key, keycode, time)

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
        self._mouse._move(position, movement, time, self._keyboard._modifiers())

    def _mouse_button_down(
        mut self,
        button: Mouse,
        position: Point,
        time: Float64 = 0.0,
        clicks: Int = 1,
    ):
        self._mouse_button = button
        self.mouse_position = position
        self._mouse._button_down(
            button, position, time, clicks, self._keyboard._modifiers()
        )

    def _mouse_button_up(
        mut self,
        button: Mouse,
        position: Point,
        time: Float64 = 0.0,
        clicks: Int = 1,
    ):
        self.mouse_position = position
        self._mouse._button_up(
            button, position, time, clicks, self._keyboard._modifiers()
        )

    def _mouse_scroll(mut self, delta: Vector, time: Float64 = 0.0):
        # Added up: a fast flick or a trackpad sends several in a frame.
        self.mouse_wheel += delta
        self._mouse._scroll(
            delta, self.mouse_position, time, self._keyboard._modifiers()
        )
