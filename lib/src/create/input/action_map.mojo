from std.reflection import SourceLocation, call_location

from create._stop import _stop
from .action import Action
from ._reading import _Reading
from .binding import Binding
from .keyboard import Keyboard
from .mouse import Mouse
from .gamepad import Gamepad
from .gamepad_axis import GamepadAxis
from .key import Key
from .gamepad_button import GamepadButton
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
        return "ActionMap.axis"
    if kind == _VECTOR:
        return "ActionMap.vector"
    return "ActionMap.is_pressed, just_pressed or just_released"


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
        self.value = Vector.ZERO

    def add(mut self, binding: Binding, pull: Vector):
        """Bind `binding`, pulling `pull` while held, unless it already
        pulls that way or is no key at all."""
        if binding == Key.NONE:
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


struct ActionMap(Copyable, Movable, Writable):
    """One player's actions and the keys, buttons and sticks bound to them,
    read as `context.input.actions(player)`.

    An action bound with `bind` is read as a device is: `is_pressed` is true
    every frame one of its bindings is held, and `just_pressed` and
    `just_released` report the action starting and ending in this frame.
    Its bindings merge, so pressing Space while W already holds "jump" is
    not a second press.

    An action bound with `bind_axis` is read as a number from -1 to 1 with
    `axis`, and one bound with `bind_vector` as a `Vector` inside the unit
    circle with `vector`: keys and a gamepad's sticks or triggers merged,
    which is how a game reads movement.

    The loop reads the bindings once a frame, before `update`, so an action
    bound or unbound during `update` reads its new bindings from the next
    frame. A gamepad binding reads the pad of this map's player; a key or
    mouse button reads the keyboard or the mouse, whichever map holds it.

    Reading an action that was never bound stops the program, naming it,
    so a mistyped name is caught at once rather than reading as never
    pressed. So does reading an action in a way it isn't bound for, such as
    `is_pressed` on a vector, and binding an action in another way than it is
    bound already. An action unbound with `unbind` is still known, reads as
    never down, and can be bound again in any way; a built-in action only
    as buttons, since the run and a `UI` read it so.

    Every map starts with the built-in actions (see `Action`): player 0's
    with their keys, such as `Action.FULLSCREEN` on F11 and Alt+Enter and
    `Action.UI_NEXT` on Tab, and every player's with their gamepad
    buttons, such as `Action.UI_ACCEPT` on the south button.

    It prints each action with its bindings:
    `ActionMap(jump=[Key.SPACE, GamepadButton.SOUTH])`.
    """

    var _actions: List[_ActionState]

    def __init__(out self):
        """A map with no actions."""
        self._actions = []

    @staticmethod
    def _for_player(player: Int) -> ActionMap:
        """Player `player`'s map as a run starts: the built-in actions with
        their default bindings, keys in player 0's and gamepad buttons in
        every player's."""
        var map = ActionMap()
        if player == 0:
            map._default(Action.FULLSCREEN, Key.F11)
            map._default(Action.FULLSCREEN, Binding(Key.ENTER, alt=True))
            _ = map._declare(Action.QUIT)
            map._default(Action.UI_UP, Key.UP)
            map._default(Action.UI_DOWN, Key.DOWN)
            map._default(Action.UI_LEFT, Key.LEFT)
            map._default(Action.UI_RIGHT, Key.RIGHT)
            map._default(Action.UI_ACCEPT, Key.ENTER)
            map._default(Action.UI_ACCEPT, Key.SPACE)
            map._default(Action.UI_BACK, Key.ESCAPE)
            map._default(Action.UI_NEXT, Key.TAB)
            map._default(Action.UI_PREVIOUS, Binding(Key.TAB, shift=True))
        map._default(Action.UI_UP, GamepadButton.DPAD_UP)
        map._default(Action.UI_DOWN, GamepadButton.DPAD_DOWN)
        map._default(Action.UI_LEFT, GamepadButton.DPAD_LEFT)
        map._default(Action.UI_RIGHT, GamepadButton.DPAD_RIGHT)
        map._default(Action.UI_ACCEPT, GamepadButton.SOUTH)
        map._default(Action.UI_BACK, GamepadButton.EAST)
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

    @always_inline
    def bind(mut self, action: Action, *bindings: Binding):
        """Bind each of `bindings` to `action`, beside any it already has.
        A binding it already has is not added twice. An action bound as an
        axis or a vector stops the program: unbind it first.

        ```mojo
        # In `create`:
        context.input.actions().bind("jump", Key.SPACE, Key.W, GamepadButton.SOUTH)
        ```
        """
        ref state = self._state_to_bind(
            action, _BUTTONS, "ActionMap.bind", call_location()
        )
        for binding in bindings:
            state.add(binding, Vector.ZERO)

    @always_inline
    def bind_axis(
        mut self,
        action: Action,
        *,
        negative: Binding = Key.NONE,
        positive: Binding = Key.NONE,
        gamepad_axis: Optional[GamepadAxis] = None,
    ):
        """Bind `action` as an axis, read with `axis` as a number from -1 to
        1: `negative` held reads -1, `positive` held reads 1, and
        `gamepad_axis` adds how far a stick is pushed or a trigger pulled.
        Each is optional, and a call adds to what `action` already has, so
        a second call binds more keys. An action bound as buttons or a
        vector stops the program: unbind it first. So does a built-in
        action, which is always bound as buttons.

        ```mojo
        # In `create`: Q and E, or the right stick's sideways push, turn.
        context.input.actions().bind_axis(
            "turn", negative=Key.Q, positive=Key.E, gamepad_axis=GamepadAxis.RIGHT_X
        )
        ```
        """
        ref state = self._state_to_bind(
            action, _AXIS, "ActionMap.bind_axis", call_location()
        )
        state.add(negative, Vector.LEFT)
        state.add(positive, Vector.RIGHT)
        if gamepad_axis:
            state.add_analog(gamepad_axis.value().value)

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
    ):
        """Bind `action` as a vector, read with `vector` as a `Vector`
        inside the unit circle: each of `left`, `right`, `down` and `up`
        held pulls it that way, and `stick` adds where that stick points.
        Each is optional, and a call adds to what `action` already has, so
        a second call binds the arrows beside WASD. An action bound as
        buttons or an axis stops the program: unbind it first. So does a
        built-in action, which is always bound as buttons.

        ```mojo
        # In `create`: WASD, the arrows or the left stick move.
        context.input.actions().bind_vector(
            "move", left=Key.A, right=Key.D, down=Key.S, up=Key.W, stick=Stick.LEFT
        )
        context.input.actions().bind_vector(
            "move", left=Key.LEFT, right=Key.RIGHT, down=Key.DOWN, up=Key.UP
        )
        ```
        """
        ref state = self._state_to_bind(
            action, _VECTOR, "ActionMap.bind_vector", call_location()
        )
        state.add(left, Vector.LEFT)
        state.add(right, Vector.RIGHT)
        state.add(down, Vector.DOWN)
        state.add(up, Vector.UP)
        if stick:
            state.add_analog(stick.value().value)

    def unbind(mut self, action: Action):
        """Remove every binding from `action`, which then reads as never
        down, or as zero. Binding it again starts from none, in any way
        (a built-in action only as buttons), which is how a program changes
        an action's keys.

        ```mojo
        # In `create`: the jump key, read from a settings file.
        context.input.actions().unbind("jump")
        context.input.actions().bind("jump", Key.from_name(name).or_else(Key.SPACE))
        ```
        """
        var index = self._find(action)
        if index != -1:
            self._actions[index].bindings.clear()
            self._actions[index].pulls.clear()
            self._actions[index].analogs.clear()

    def bindings(self, action: Action) -> List[Binding]:
        """The keys and buttons bound to `action`, in the order they were
        bound; empty for an action that was never bound. A stick or a
        gamepad axis is not a `Binding`, so it isn't listed."""
        var index = self._find(action)
        if index == -1:
            return []
        return self._actions[index].bindings.copy()

    @always_inline
    def is_pressed(self, action: Action) -> Bool:
        """Whether one of `action`'s bindings is held right now: true every
        frame it stays down. An action never bound, or bound as an axis or
        a vector, stops the program."""
        return self._state(
            action, _BUTTONS, "ActionMap.is_pressed", call_location()
        ).held

    @always_inline
    def just_pressed(self, action: Action) -> Bool:
        """Whether `action` started this frame: true once, however many of
        its bindings went down. An action never bound, or bound as an axis
        or a vector, stops the program."""
        return self._state(
            action, _BUTTONS, "ActionMap.just_pressed", call_location()
        ).just_pressed

    @always_inline
    def just_released(self, action: Action) -> Bool:
        """Whether `action` ended this frame: the last of its held bindings
        came up. An action never bound, or bound as an axis or a vector,
        stops the program."""
        return self._state(
            action, _BUTTONS, "ActionMap.just_released", call_location()
        ).just_released

    def _started(self, action: Action) -> Bool:
        """Whether `action` started this frame, as `just_pressed` reads it;
        false for an action not in the map, as `Action.QUIT` isn't in
        player 1's until the program binds it there."""
        var index = self._find(action)
        return index != -1 and self._actions[index].just_pressed

    @always_inline
    def axis(self, action: Action) -> Float64:
        """The axis `action` reads this frame, from -1 to 1: the keys held
        and the gamepad axes added up, and capped at -1 and 1. Opposite keys
        held together cancel out. An action never bound, or not bound as an
        axis, stops the program."""
        return self._state(
            action, _AXIS, "ActionMap.axis", call_location()
        ).value.x

    @always_inline
    def vector(self, action: Action) -> Vector:
        """The vector `action` reads this frame: the keys held and the
        sticks added up, and shortened to a magnitude of 1 if longer, so
        two keys held on a diagonal move no faster than one. Use it as a
        velocity's direction:
        `position + context.input.actions().vector("move") * speed * delta`. An
        action never bound, or not bound as a vector, stops the program."""
        return self._state(
            action, _VECTOR, "ActionMap.vector", call_location()
        ).value

    def write_to[W: Writer](self, mut writer: W):
        writer.write("ActionMap(")
        for i in range(len(self._actions)):
            if i > 0:
                writer.write(", ")
            ref state = self._actions[i]
            writer.write(state.action.name, "=")
            if state.kind == _BUTTONS:
                _write_list(writer, state.bindings)
            elif state.kind == _AXIS:
                writer.write("axis(")
                _write_pulled(writer, state, "negative", Vector.LEFT, True)
                _write_pulled(writer, state, "positive", Vector.RIGHT, False)
                writer.write(", gamepad_axis=[")
                for j in range(len(state.analogs)):
                    if j > 0:
                        writer.write(", ")
                    writer.write(GamepadAxis(state.analogs[j]))
                writer.write("])")
            else:
                writer.write("vector(")
                _write_pulled(writer, state, "left", Vector.LEFT, True)
                _write_pulled(writer, state, "right", Vector.RIGHT, False)
                _write_pulled(writer, state, "down", Vector.DOWN, False)
                _write_pulled(writer, state, "up", Vector.UP, False)
                writer.write(", stick=[")
                for j in range(len(state.analogs)):
                    if j > 0:
                        writer.write(", ")
                    writer.write(Stick(state.analogs[j]))
                writer.write("])")
        writer.write(")")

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
                    " ActionMap.bind",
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
                        "; unbind it first with ActionMap.unbind",
                    ),
                    at,
                )
            state.kind = kind
            state.held = False
            state.just_pressed = False
            state.just_released = False
            state.value = Vector.ZERO
        return state

    def _state(
        self,
        action: Action,
        kind: Int,
        subject: StaticString,
        at: SourceLocation,
    ) -> ref[self._actions[0]] _ActionState:
        var index = self._find(action)
        if index == -1:
            _stop(
                subject,
                String(
                    'no action is named "',
                    action.name,
                    '"; bind it first with ActionMap.bind',
                ),
                at,
            )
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

    def _read(mut self, keyboard: Keyboard, mouse: Mouse, pad: Gamepad):
        """Read every action from the devices as they are this frame.

        An action starts when one of its bindings went down this frame, or
        became held, unless one of its bindings was held all along, so
        pressing Space while W holds "jump" is no second press. A key
        tapped within one frame both starts and ends it, and a key let go
        and pressed again between two frames ends it and starts it again,
        but one binding let go as another goes down, in the same frame,
        neither ends nor starts it. An axis or a vector adds up the pulls of
        its held bindings and its gamepad readings, capped.

        Of the key bindings that match on the same key, only those needing
        the most modifiers count, so Ctrl+S held doesn't also read as S."""
        for a in range(len(self._actions)):
            var any_held = False
            var any_pressed = False
            var held_along = False
            var handed_over = False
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
                handed_over = handed_over or (
                    not just_pressed
                    and binding._just_released(keyboard, mouse, pad)
                )
                if held:
                    value = value + self._actions[a].pulls[i]
            ref state = self._actions[a]
            for analog in state.analogs:
                if state.kind == _VECTOR:
                    value = value + _stick(pad, analog)
                else:
                    value = value + Vector(_gamepad_axis(pad, analog), 0)
            if state.kind == _AXIS:
                value = Vector(clamp(value.x, -1.0, 1.0), 0)
            else:
                value = value.limit(1)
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
            state.value = value

    def _keyboard_reading(
        self, action: Action, keyboard: Keyboard, mouse: Mouse
    ) -> _Reading:
        """What `action`'s key and mouse bindings read from the devices
        right now, leaving its gamepad bindings out: for a reader that
        tells the keyboard from a gamepad, as a `UI`'s focus does. Read live
        rather than kept from the loop's read, so it holds wherever in the
        frame it is called; an action not in the map reads nothing."""
        return self._live_reading(
            action, keyboard, mouse, Gamepad(), gamepad=False
        )

    def _gamepad_reading(
        self, action: Action, keyboard: Keyboard, pad: Gamepad
    ) -> _Reading:
        """What `action`'s gamepad bindings read from `pad` right now, as
        `_keyboard_reading` reads its keys."""
        return self._live_reading(action, keyboard, Mouse(), pad, gamepad=True)

    def _live_reading(
        self,
        action: Action,
        keyboard: Keyboard,
        mouse: Mouse,
        pad: Gamepad,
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

    def _outranked(self, binding: Binding, keyboard: Keyboard) -> Bool:
        """Whether a key binding on `binding`'s key that needs more
        modifiers matches right now, so `binding` doesn't count: Ctrl+S
        held doesn't also read as S. The map is searched only while
        `binding`'s own key is held or just pressed, which is seldom."""
        if not binding._is_key() or not binding._key_matches(keyboard):
            return False
        var count = binding._modifier_count()
        for ref state in self._actions:
            for ref other in state.bindings:
                if (
                    other._is_key()
                    and other._code == binding._code
                    and other._modifier_count() > count
                    and other._modifiers_held(keyboard)
                ):
                    return True
        return False


def _stick(pad: Gamepad, stick: Int) -> Vector:
    """Where the stick numbered as `Stick.value` points."""
    return pad.right_stick if stick == Stick.RIGHT.value else pad.left_stick


def _gamepad_axis(pad: Gamepad, axis: Int) -> Float64:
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


def _write_list[W: Writer](mut writer: W, bindings: List[Binding]):
    writer.write("[")
    for i in range(len(bindings)):
        if i > 0:
            writer.write(", ")
        writer.write(bindings[i])
    writer.write("]")


def _write_pulled[
    W: Writer
](
    mut writer: W,
    state: _ActionState,
    keyword: StaticString,
    pull: Vector,
    first: Bool,
):
    """Write `keyword=[...]`, the bindings of `state` that pull `pull`."""
    if not first:
        writer.write(", ")
    writer.write(keyword, "=[")
    var written = 0
    for i in range(len(state.bindings)):
        if state.pulls[i] == pull:
            if written > 0:
                writer.write(", ")
            writer.write(state.bindings[i])
            written += 1
    writer.write("]")
