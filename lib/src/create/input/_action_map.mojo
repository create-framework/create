from std.reflection import SourceLocation

from create._stop import _stop
from .action import Action
from ._reading import _REPEAT_DELAY, _REPEAT_INTERVAL, _Reading
from .binding import Binding
from ._keyboard import _KeyboardState
from .keyboard_event import KeyboardEvent
from ._mouse import _MouseState
from ._gamepad import _GamepadState, _longer
from .gamepad_axis import GamepadAxis
from .key import Key
from .gamepad import Gamepad
from .stick import Stick
from std.math import clamp
from create.math import Vector


# What kind of action an action is: what it is bound to and read with.
comptime _BUTTONS = 0
comptime _AXIS = 1
comptime _VECTOR = 2


def _kind_name(kind: Int) -> StaticString:
    if kind == _AXIS:
        return "an axis"
    if kind == _VECTOR:
        return "a vector"
    return "buttons"


def _reader(kind: Int) -> StaticString:
    """The read a kind of action is read with, for a message."""
    if kind == _AXIS:
        return "Input.axis"
    if kind == _VECTOR:
        return "Input.vector"
    return "Input.is_pressed, just_pressed, just_released, or just_typed"


def _unbound_message(action: Action, player: Int) -> String:
    """What is wrong with reading `action`, which player `player` has no
    binding of."""
    if player == 0:
        return String(
            'no action is named "',
            action.name,
            '"; bind it first with Input.bind',
        )
    return String(
        "player ",
        player,
        ' has no action named "',
        action.name,
        '"; bind it first with Input.bind, with player=',
        player,
    )


struct _ActionReading(Copyable, ImplicitlyCopyable, Movable):
    """What an action reads this frame, for one player or for several."""

    var held: Bool
    var just_pressed: Bool
    var just_released: Bool
    var just_typed: Bool
    var value: Vector

    def __init__(out self):
        self.held = False
        self.just_pressed = False
        self.just_released = False
        self.just_typed = False
        self.value = Vector.ZERO

    def merge(mut self, state: _ActionState):
        """Add what one player's action reads: down if theirs is, and the
        value furthest from zero."""
        self.held = self.held or state.held
        self.just_pressed = self.just_pressed or state.just_pressed
        self.just_released = self.just_released or state.just_released
        self.just_typed = self.just_typed or state.just_typed
        self.value = _longer(self.value, state.value)


struct _ActionState(Copyable, Movable):
    """One action's bindings, and what they read this frame.

    `pulls` runs beside `bindings`: the way each binding pulls an axis or a
    vector action while held, `Vector.ZERO` for a button action's. An
    axis's pulls lie along x. `analogs` are the sticks (`Stick.value`) of a
    vector action, or the axes (`GamepadAxis.value`) of an axis action."""

    var action: Action
    var kind: Int
    var bindings: List[Binding]
    var pulls: List[Vector]
    var analogs: List[Int]
    var held: Bool
    var just_pressed: Bool
    var just_released: Bool
    var just_typed: Bool
    """Whether it started, or repeated while held, this frame."""
    var next_repeat: Float64
    """The real time, in seconds, a button held for it repeats next. A key
    repeats when the system says so."""
    var value: Vector
    """An axis's or a vector's reading this frame; an axis's along x."""

    def __init__(out self, action: Action, kind: Int):
        self.action = action
        self.kind = kind
        self.bindings = []
        self.pulls = []
        self.analogs = []
        self.held = False
        self.just_pressed = False
        self.just_released = False
        self.just_typed = False
        self.next_repeat = 0.0
        self.value = Vector.ZERO

    def add(mut self, binding: Binding, pull: Vector):
        """Bind `binding`, pulling `pull` while held, unless it already
        pulls that way or is no key at all."""
        if binding._is_none():
            return
        for i in range(len(self.bindings)):
            if self.bindings[i] == binding and self.pulls[i] == pull:
                return
        self.bindings.append(binding)
        self.pulls.append(pull)

    def add_analog(mut self, value: Int):
        if value not in self.analogs:
            self.analogs.append(value)

    def is_empty(self) -> Bool:
        return len(self.bindings) == 0 and len(self.analogs) == 0


struct _ActionMapState(Copyable, Movable):
    """One player's actions and the keys, buttons, and sticks bound to them,
    for `Input`, which binds and reads them by player. See `Input.bind` for
    how actions behave.

    Each read and bind takes the subject to stop with, the public call that
    made it, such as `Input.is_pressed`, and its location."""

    var _actions: List[_ActionState]

    def __init__(out self):
        """A map with no actions."""
        self._actions = []

    @staticmethod
    def _for_player(player: Int) -> _ActionMapState:
        """Player `player`'s map as a run starts: the built-in actions with
        their default bindings, keys in player 0's and gamepad buttons in
        every player's."""
        var map = _ActionMapState()
        if player == 0:
            map._default(Action.FULLSCREEN, Key.F11)
            map._default(Action.FULLSCREEN, Binding(Key.ENTER, alt=True))
            map._default(Action.UI_UP, Key.UP)
            map._default(Action.UI_DOWN, Key.DOWN)
            map._default(Action.UI_LEFT, Key.LEFT)
            map._default(Action.UI_RIGHT, Key.RIGHT)
            map._default(Action.UI_ACCEPT, Key.ENTER)
            map._default(Action.UI_ACCEPT, Key.NUMPAD_ENTER)
            map._default(Action.UI_ACCEPT, Key.SPACE)
            map._default(Action.UI_BACK, Key.ESCAPE)
            map._default(Action.UI_NEXT, Key.TAB)
            map._default(Action.UI_PREVIOUS, Binding(Key.TAB, shift=True))
        map._default(Action.UI_UP, Gamepad.DPAD_UP)
        map._default(Action.UI_DOWN, Gamepad.DPAD_DOWN)
        map._default(Action.UI_LEFT, Gamepad.DPAD_LEFT)
        map._default(Action.UI_RIGHT, Gamepad.DPAD_RIGHT)
        map._default(Action.UI_ACCEPT, Gamepad.SOUTH)
        map._default(Action.UI_BACK, Gamepad.EAST)
        # Known to every player, bound or not, so reading one never stops.
        _ = map._declare(Action.FULLSCREEN)
        _ = map._declare(Action.QUIT)
        _ = map._declare(Action.UI_NEXT)
        _ = map._declare(Action.UI_PREVIOUS)
        return map^

    def _default(mut self, action: Action, binding: Binding):
        """Bind `binding` to the built-in `action`, as the run starts."""
        self._declare(action).add(binding, Vector.ZERO)

    def _declare(
        mut self, action: Action
    ) -> ref[self._actions[0]] _ActionState:
        """`action`'s state, added as a button action with no bindings if
        it isn't known yet."""
        var index = self._find(action)
        if index == -1:
            self._actions.append(_ActionState(action, _BUTTONS))
            index = len(self._actions) - 1
        return self._actions[index]

    def _bind(
        mut self,
        action: Action,
        bindings: List[Binding],
        subject: StaticString,
        at: SourceLocation,
    ):
        """Bind each of `bindings` to `action` as buttons, beside any it
        already has; see `Input.bind`."""
        ref state = self._state_to_bind(action, _BUTTONS, subject, at)
        for binding in bindings:
            state.add(binding, Vector.ZERO)

    def _bind_axis(
        mut self,
        action: Action,
        negative: Binding,
        positive: Binding,
        gamepad_axis: Optional[GamepadAxis],
        subject: StaticString,
        at: SourceLocation,
    ):
        """Bind `action` as an axis; see `Input.bind_axis`."""
        ref state = self._state_to_bind(action, _AXIS, subject, at)
        state.add(negative, Vector.LEFT)
        state.add(positive, Vector.RIGHT)
        if gamepad_axis and gamepad_axis.value() != GamepadAxis.NONE:
            state.add_analog(gamepad_axis.value().value)

    def _bind_vector(
        mut self,
        action: Action,
        left: Binding,
        right: Binding,
        down: Binding,
        up: Binding,
        stick: Optional[Stick],
        subject: StaticString,
        at: SourceLocation,
    ):
        """Bind `action` as a vector; see `Input.bind_vector`."""
        ref state = self._state_to_bind(action, _VECTOR, subject, at)
        state.add(left, Vector.LEFT)
        state.add(right, Vector.RIGHT)
        state.add(down, Vector.DOWN)
        state.add(up, Vector.UP)
        if stick:
            state.add_analog(stick.value().value)

    def _unbind(mut self, action: Action):
        """Remove every binding from `action`; see `Input.unbind`."""
        var index = self._find(action)
        if index != -1:
            self._actions[index].bindings.clear()
            self._actions[index].pulls.clear()
            self._actions[index].analogs.clear()

    def _bindings(
        self, action: Action, direction: Optional[Vector]
    ) -> List[Binding]:
        """The keys and buttons bound to `action`, or those that pull it in
        `direction`; see `Input.bindings`."""
        var index = self._find(action)
        if index == -1:
            return []
        ref state = self._actions[index]
        if not direction:
            return state.bindings.copy()
        var bindings = List[Binding]()
        for i in range(len(state.bindings)):
            if state.pulls[i] == direction.value():
                bindings.append(state.bindings[i])
        return bindings^

    def _started(self, action: Action) -> Bool:
        """Whether `action` started this frame, as `just_pressed` reads it;
        false for an action not in the map."""
        var index = self._find(action)
        return index != -1 and self._actions[index].just_pressed

    def _find(self, action: Action) -> Int:
        """The index of `action`, or -1 when it was never bound."""
        for i in range(len(self._actions)):
            if self._actions[i].action == action:
                return i
        return -1

    def _state_to_bind(
        mut self,
        action: Action,
        kind: Int,
        subject: StaticString,
        at: SourceLocation,
    ) -> ref[self._actions[0]] _ActionState:
        """`action`'s state, to bind it as `kind`: added if it was never
        bound, and turned to `kind` if it has no bindings. Bound already in
        another way stops the program, and so does a built-in action bound
        as anything but buttons, since the run and a `UI` read it as
        buttons."""
        if kind != _BUTTONS and action._is_built_in():
            _stop(
                subject,
                String(
                    '"',
                    action.name,
                    '" is a built-in action, bound as buttons; bind it with',
                    " Input.bind",
                ),
                at,
            )
        var index = self._find(action)
        if index == -1:
            self._actions.append(_ActionState(action, kind))
            index = len(self._actions) - 1
        ref state = self._actions[index]
        if state.kind != kind:
            if not state.is_empty():
                _stop(
                    subject,
                    String(
                        '"',
                        action.name,
                        '" is bound as ',
                        _kind_name(state.kind),
                        "; unbind it first with Input.unbind",
                    ),
                    at,
                )
            state.kind = kind
            state.held = False
            state.just_pressed = False
            state.just_released = False
            state.just_typed = False
            state.value = Vector.ZERO
        return state

    def _state(
        self,
        action: Action,
        kind: Int,
        player: Int,
        subject: StaticString,
        at: SourceLocation,
    ) -> ref[self._actions[0]] _ActionState:
        """`action`'s state, read as `kind`. One that was never bound stops the
        program, and so does one of another kind; `player` is whose map this
        is, for the message."""
        var index = self._find(action)
        if index == -1:
            _stop(subject, _unbound_message(action, player), at)
        ref state = self._actions[index]
        if state.kind != kind:
            _stop(
                subject,
                String(
                    '"',
                    action.name,
                    '" is bound as ',
                    _kind_name(state.kind),
                    "; read it with ",
                    _reader(state.kind),
                ),
                at,
            )
        return state

    def _read(
        mut self,
        keyboard: _KeyboardState,
        mouse: _MouseState,
        pad: _GamepadState,
        now: Float64,
    ):
        """Read every action from the devices as they are this frame, at
        `now`, the real time in seconds.

        An action starts when one of its bindings went down this frame, or
        became held, unless one of its bindings was held all along, so
        pressing Space while W holds "jump" is no second press. A key
        tapped within one frame both starts and ends it, and a key let go
        and pressed again between two frames ends it and starts it again,
        but one binding let go as another goes down, in the same frame,
        neither ends nor starts it. An axis or a vector adds up the pulls of
        its held bindings and its gamepad readings, capped.

        Of the key bindings that match on the same key, only those needing
        the most modifiers count, so Ctrl+S held doesn't also read as S. A
        key's modifiers count as they were when it went down, so Ctrl+S tapped
        within one frame doesn't either.

        A key held repeats an action as the system repeats it, and a button
        after `_REPEAT_DELAY`, every `_REPEAT_INTERVAL`."""
        for a in range(len(self._actions)):
            var any_held = False
            var any_pressed = False
            var held_along = False
            var handed_over = False
            var typed = False
            var button_held = False
            var button_pressed = False
            var value = Vector.ZERO
            for i in range(len(self._actions[a].bindings)):
                ref binding = self._actions[a].bindings[i]
                if self._outranked(binding, keyboard):
                    continue
                var held = binding._is_pressed(keyboard, mouse, pad)
                var just_pressed = binding._just_pressed(keyboard, mouse, pad)
                any_held = any_held or held
                any_pressed = any_pressed or just_pressed
                held_along = held_along or (held and not just_pressed)
                if binding._is_key():
                    typed = typed or binding._just_typed(keyboard)
                else:
                    button_held = button_held or held
                    button_pressed = button_pressed or just_pressed
                handed_over = handed_over or (
                    not just_pressed
                    and binding._just_released(keyboard, mouse, pad)
                )
                if self._actions[a].kind != _BUTTONS:
                    value = value + self._actions[a].pulls[i] * binding._pull(
                        keyboard, mouse, pad
                    )
            ref state = self._actions[a]
            for analog in state.analogs:
                if state.kind == _VECTOR:
                    value = value + pad._stick(Stick(analog))
                else:
                    value = value + Vector(_gamepad_axis(pad, analog), 0)
            if state.kind == _AXIS:
                value = Vector(clamp(value.x, -1.0, 1.0), 0)
            else:
                value = value._limit(1)
            var was_held = state.held
            var started = any_pressed or (any_held and not was_held)
            # A binding held all along, or one let go as another went down,
            # carries the action on: no new press.
            state.just_pressed = started and not (
                was_held and (held_along or handed_over)
            )
            state.just_released = (was_held and state.just_pressed) or (
                (was_held or state.just_pressed) and not any_held
            )
            state.held = any_held
            if button_pressed:
                typed = True
                state.next_repeat = now + _REPEAT_DELAY
            elif button_held and now >= state.next_repeat:
                # A button held since before it was bound starts here, and
                # waits as a press does.
                typed = was_held
                state.next_repeat = now + (
                    _REPEAT_INTERVAL if was_held else _REPEAT_DELAY
                )
            state.just_typed = typed or state.just_pressed
            state.value = value

    def _keyboard_reading(
        self, action: Action, keyboard: _KeyboardState, mouse: _MouseState
    ) -> _Reading:
        """What `action`'s key and mouse bindings read from the devices
        right now, leaving its gamepad bindings out: for a reader that
        tells the keyboard from a gamepad, as a `UI`'s focus does. Read live
        rather than kept from the loop's read, so it holds wherever in the
        frame it is called; an action not in the map reads nothing."""
        return self._live_reading(
            action, keyboard, mouse, _GamepadState(), gamepad=False
        )

    def _gamepad_reading(
        self, action: Action, keyboard: _KeyboardState, pad: _GamepadState
    ) -> _Reading:
        """What `action`'s gamepad bindings read from `pad` right now, as
        `_keyboard_reading` reads its keys."""
        return self._live_reading(
            action, keyboard, _MouseState(), pad, gamepad=True
        )

    def _live_reading(
        self,
        action: Action,
        keyboard: _KeyboardState,
        mouse: _MouseState,
        pad: _GamepadState,
        *,
        gamepad: Bool,
    ) -> _Reading:
        var reading = _Reading()
        var index = self._find(action)
        if index == -1:
            return reading
        for ref binding in self._actions[index].bindings:
            if binding._is_gamepad() != gamepad or self._outranked(
                binding, keyboard
            ):
                continue
            reading.held = reading.held or binding._is_pressed(
                keyboard, mouse, pad
            )
            reading.just_pressed = (
                reading.just_pressed
                or binding._just_pressed(keyboard, mouse, pad)
            )
            reading.typed = reading.typed or binding._just_typed(keyboard)
        reading.typed = reading.typed or reading.just_pressed
        return reading

    def _pressed_by(self, action: Action, event: KeyboardEvent) -> Bool:
        """Whether `event` is one of `action`'s keys going down or repeating,
        unless a binding of that key needing more modifiers matches it too,
        as `_outranked` decides for the whole frame."""
        var index = self._find(action)
        if index == -1:
            return False
        var most = -1
        for ref binding in self._actions[index].bindings:
            if binding._pressed_by(event):
                most = max(most, binding._modifier_count())
        if most == -1:
            return False
        for ref state in self._actions:
            for ref other in state.bindings:
                if other._modifier_count() > most and other._pressed_by(event):
                    return False
        return True

    def _outranked(self, binding: Binding, keyboard: _KeyboardState) -> Bool:
        """Whether a key binding on `binding`'s key that needs more
        modifiers matches this frame, so `binding` doesn't count: Ctrl+S
        doesn't also read as S. The key is the one on the keyboard, so on
        AZERTY Ctrl+Z by its label doesn't also read as `Key.W`. The map is
        searched only while `binding`'s own key is held or just pressed,
        which is seldom."""
        if not binding._is_key() or not binding._key_matches(keyboard):
            return False
        var count = binding._modifier_count()
        for ref state in self._actions:
            for ref other in state.bindings:
                if (
                    other._is_key()
                    and other._modifier_count() > count
                    and other._shares_key(binding, keyboard)
                    and other._modifiers_match(keyboard)
                ):
                    return True
        return False


def _gamepad_axis(pad: _GamepadState, axis: Int) -> Float64:
    """The reading of the axis numbered as `GamepadAxis.value`."""
    if axis == GamepadAxis.LEFT_X.value:
        return pad.left_stick.x
    if axis == GamepadAxis.LEFT_Y.value:
        return pad.left_stick.y
    if axis == GamepadAxis.RIGHT_X.value:
        return pad.right_stick.x
    if axis == GamepadAxis.RIGHT_Y.value:
        return pad.right_stick.y
    if axis == GamepadAxis.LEFT_TRIGGER.value:
        return pad.left_trigger
    if axis == GamepadAxis.RIGHT_TRIGGER.value:
        return pad.right_trigger
    return 0.0
