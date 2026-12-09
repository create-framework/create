from std.reflection import SourceLocation, call_location

from create._stop import _stop
from .action import Action
from .binding import Binding
from .keyboard import Keyboard
from .mouse import Mouse
from .gamepad import Gamepad


@fieldwise_init
struct _ActionState(Copyable, Movable):
    """One action's bindings, and what they read this frame."""

    var action: Action
    var bindings: List[Binding]
    var down: Bool
    var pressed: Bool
    var released: Bool


struct ActionMap(Copyable, Movable, Writable):
    """One player's actions and the keys and buttons bound to them, read as
    `context.actions(player)`.

    An action is read as a device is: `is_down` is true every frame one of
    its bindings is held, and `just_pressed` and `just_released` report the
    action starting and ending in this frame. Its bindings merge, so
    pressing Space while W already holds "jump" is not a second press.

    The loop reads the bindings once a frame, before `update`, so an action
    bound or unbound during `update` reads its new bindings from the next
    frame. A gamepad binding reads the pad of this map's player; a key or
    mouse button reads the keyboard or the mouse, whichever map holds it.

    Reading an action that was never bound stops the program, naming it,
    so a mistyped name is caught at once rather than reading as never
    pressed. An action unbound with `unbind` is still known, and reads as
    never down.

    It prints each action with its bindings:
    `ActionMap(jump=[Key.SPACE, GamepadButton.SOUTH])`.
    """

    var _actions: List[_ActionState]

    def __init__(out self):
        """A map with no actions."""
        self._actions = []

    def bind(mut self, action: Action, *bindings: Binding):
        """Bind each of `bindings` to `action`, beside any it already has.
        A binding it already has is not added twice.

        ```mojo
        # In `create`:
        context.actions().bind("jump", Key.SPACE, Key.W, GamepadButton.SOUTH)
        ```
        """
        var index = self._find(action)
        if index == -1:
            self._actions.append(
                _ActionState(
                    action,
                    [],
                    down=False,
                    pressed=False,
                    released=False,
                )
            )
            index = len(self._actions) - 1
        for binding in bindings:
            if binding not in self._actions[index].bindings:
                self._actions[index].bindings.append(binding)

    def unbind(mut self, action: Action):
        """Remove every binding from `action`, which then reads as never
        down. Binding it again starts from none, which is how a program
        changes an action's keys.

        ```mojo
        # In `create`: the jump key, read from a settings file.
        context.actions().unbind("jump")
        context.actions().bind("jump", Key.from_name(name).or_else(Key.SPACE))
        ```
        """
        var index = self._find(action)
        if index != -1:
            self._actions[index].bindings.clear()

    def bindings(self, action: Action) -> List[Binding]:
        """The bindings of `action`, in the order they were bound; empty
        for an action that was never bound."""
        var index = self._find(action)
        if index == -1:
            return []
        return self._actions[index].bindings.copy()

    @always_inline
    def is_down(self, action: Action) -> Bool:
        """Whether one of `action`'s bindings is held right now: true every
        frame it stays down. An action never bound stops the program."""
        return self._state(action, "ActionMap.is_down", call_location()).down

    @always_inline
    def just_pressed(self, action: Action) -> Bool:
        """Whether `action` started this frame: true once, however many of
        its bindings went down. An action never bound stops the program."""
        return self._state(
            action, "ActionMap.just_pressed", call_location()
        ).pressed

    @always_inline
    def just_released(self, action: Action) -> Bool:
        """Whether `action` ended this frame: the last of its held bindings
        came up. An action never bound stops the program."""
        return self._state(
            action, "ActionMap.just_released", call_location()
        ).released

    def write_to[W: Writer](self, mut writer: W):
        writer.write("ActionMap(")
        for i in range(len(self._actions)):
            if i > 0:
                writer.write(", ")
            ref state = self._actions[i]
            writer.write(state.action.name, "=[")
            for j in range(len(state.bindings)):
                if j > 0:
                    writer.write(", ")
                writer.write(state.bindings[j])
            writer.write("]")
        writer.write(")")

    def _find(self, action: Action) -> Int:
        """The index of `action`, or -1 when it was never bound."""
        for i in range(len(self._actions)):
            if self._actions[i].action == action:
                return i
        return -1

    def _state(
        self, action: Action, subject: StaticString, at: SourceLocation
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
        return self._actions[index]

    def _read(mut self, keyboard: Keyboard, mouse: Mouse, pad: Gamepad):
        """Read every action from the devices as they are this frame.

        An action starts when it was up last frame and one of its bindings
        is down or went down this frame, so a key tapped within one frame
        still presses it; it ends when it was down, or started this frame,
        and none of its bindings is down now.

        Of the key bindings that match on the same key, only those needing
        the most modifiers count, so Ctrl+S held doesn't also read as S."""
        var most = self._most_modifiers(keyboard, mouse, pad)
        for ref state in self._actions:
            var down = False
            var any_pressed = False
            for binding in state.bindings:
                if not _counts(binding, most):
                    continue
                down = down or binding._is_down(keyboard, mouse, pad)
                any_pressed = any_pressed or binding._just_pressed(
                    keyboard, mouse, pad
                )
            var was_down = state.down
            state.pressed = not was_down and (down or any_pressed)
            state.released = (was_down or state.pressed) and not down
            state.down = down

    def _most_modifiers(
        self, keyboard: Keyboard, mouse: Mouse, pad: Gamepad
    ) -> Dict[Int, Int]:
        """For each key with a matching binding this frame, the most
        modifiers any of its matching bindings needs."""
        var most = Dict[Int, Int]()
        for ref state in self._actions:
            for binding in state.bindings:
                if not binding._is_key():
                    continue
                if not (
                    binding._is_down(keyboard, mouse, pad)
                    or binding._just_pressed(keyboard, mouse, pad)
                ):
                    continue
                var count = binding._modifier_count()
                if count > most.get(binding._code, -1):
                    most[binding._code] = count
        return most^


def _counts(binding: Binding, most: Dict[Int, Int]) -> Bool:
    """Whether `binding` counts this frame: a key binding needing fewer
    modifiers than another that matches on its key doesn't."""
    if not binding._is_key():
        return True
    return binding._modifier_count() >= most.get(binding._code, 0)
