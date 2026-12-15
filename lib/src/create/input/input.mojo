from std.reflection import call_location

from create.math import Number
from create._stop import _stop
from .keyboard import Keyboard
from .mouse import Mouse
from .gamepad import Gamepad, _Gamepads
from .action_map import ActionMap


@fieldwise_init
struct _Rumble(ImplicitlyCopyable, Movable):
    """One `rumble` call, addressed to the pad by SDL's id rather than its
    slot, so the slot it named when called is the one that rumbles."""

    var id: Int
    var low_frequency: Float64
    var high_frequency: Float64
    var seconds: Float64


struct Input(Copyable, Movable):
    """The run's input: the keyboard, the mouse, every player's gamepad and
    actions, and the input settings, such as the mouse lock, text input and
    the clipboard.

    Before each `update`, the loop folds the frame's events into the
    devices and reads every player's actions from them, so all of it is
    settled for the whole frame.
    """

    var keyboard: Keyboard
    """The keyboard: keys and typed text. The run loop folds each frame's
    events into it before `update`, so it is settled for the whole frame.
    Read it, don't write it: the loop carries it into the next frame."""
    var mouse: Mouse
    """The mouse: position, buttons and wheel, in screen space. Settled
    before `update` and carried between frames, like `keyboard`."""
    var _gamepads: _Gamepads
    var _actions: List[ActionMap]
    """Each player's actions, by player; grown by `actions`."""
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
        self.keyboard = Keyboard()
        self.mouse = Mouse()
        self._gamepads = _Gamepads()
        self._actions = [ActionMap._for_player(0)]
        self._lock_mouse = False
        self._text_input = False
        self._text_input_requested = False
        self._keys_used = False
        self._clipboard = ""
        self._clipboard_writes = 0
        self._rumbles = []
        self._claimants = 0

    @always_inline
    def gamepad(self, player: Int = 0) -> Gamepad:
        """Player `player`'s gamepad, a copy of its state this frame:
        player one is 0, the default, so a one-player program needs no
        argument.

        Each pad takes the lowest free slot as it connects and keeps it until
        it disconnects. A slot no pad holds reads as a disconnected
        `Gamepad()`, all zero and nothing down, so a program needs no check
        first. A negative `player` stops the program.
        """
        if player < 0:
            _stop(
                "Input.gamepad",
                String("player must be 0 or more, got ", player),
                call_location(),
            )
        return self._gamepads.get(player)

    @always_inline
    def actions[
        mut: Bool, origin: Origin[mut=mut], //
    ](ref[origin] self, player: Int = 0) -> ref[self._actions[0]] ActionMap:
        """Player `player`'s actions, to bind keys and buttons to and to
        read: player one is 0, the default, so a one-player program needs
        no argument.

        ```mojo
        # In `create`:
        context.input.actions().bind("jump", Key.SPACE, GamepadButton.SOUTH)

        # In `update`:
        if context.input.actions().just_pressed("jump"):
            self.jump()
        ```

        A gamepad binding reads this player's pad, `gamepad(player)`; a key
        or mouse button reads the keyboard or the mouse. Every player
        starts with the built-in actions (see `Action`): player 0's with
        their keys, and every player's with their gamepad buttons.

        It reads through any `Input`, so a function that takes the input
        without `mut` can read actions too; binding needs `mut`. A `mut`
        input makes a player's actions the first time they are asked for.
        One without `mut` can't, so asking it for a player's actions that
        nothing has made yet stops the program, as a negative `player`
        does.
        """
        if player < 0:
            _stop(
                "Input.actions",
                String("player must be 0 or more, got ", player),
                call_location(),
            )
        comptime if mut:
            # Only when `self` is mutable: the cast restores what `ref`
            # hides from a method shared by both kinds of caller.
            Pointer(to=self).unsafe_mut_cast[True]()[]._grow_actions(player + 1)
        if player >= len(self._actions):
            _stop(
                "Input.actions",
                String(
                    "player ",
                    player,
                    " has no actions yet; bind them first with ActionMap.bind",
                ),
                call_location(),
            )
        return self._actions[player]

    def rumble(
        mut self,
        seconds: Number,
        low_frequency: Number = 1.0,
        high_frequency: Number = 1.0,
        player: Int = 0,
    ):
        """Shake player `player`'s gamepad for `seconds`.

        Most pads have two motors: `low_frequency` is the heavy one, a thud
        or an engine, and `high_frequency` the light buzz; each is 0 (off) to
        1 (full). Both at full by default, so `context.input.rumble(0.2)` is
        a short jolt. A new rumble replaces the one running, so
        `context.input.rumble(0, 0, 0)` stops it early. Sent after `update`
        returns; a pad without motors, an empty slot and a headless run
        ignore it.
        """
        var pad = self.gamepad(player)
        if pad.connected:
            self._rumbles.append(
                _Rumble(
                    pad._id,
                    Float64(low_frequency),
                    Float64(high_frequency),
                    Float64(seconds),
                )
            )

    def is_mouse_locked(self) -> Bool:
        """Whether the program has asked to lock the mouse pointer. Starts
        off and reads back as soon as `set_mouse_locked` returns. The loop
        applies the request to the window with the frame it was made in."""
        return self._lock_mouse

    def set_mouse_locked(mut self, enabled: Bool):
        """Lock the pointer to the window, for a first-person camera or an
        endless drag: it is hidden and held in place, and the mouse reports
        only `mouse.movement`, which keeps counting where a free pointer
        would stop at the screen's edge. `False` lets it go.

        Applied with the frame it is set in. Unlock it for a pause menu,
        where the pointer is needed again. A headless run, and a video
        driver without a pointer, ignore it. For a fixed choice,
        `lock_mouse()` and `unlock_mouse()` read better.
        """
        self._lock_mouse = enabled

    def lock_mouse(mut self):
        """Lock the pointer to the window: it is hidden and held in place,
        and the mouse reports only `mouse.movement`. Applied with the frame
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

        Off by default. Switch it on to read `keyboard.text` in a windowed
        run. A `TextField` with focus takes typed text whatever this says,
        and leaves it as the program set it when focus moves away. While
        text input is on, the system may show an input method's composition
        window or an on-screen keyboard.

        Applied with the frame it is set in. A headless run ignores it:
        there, text is whatever the program feeds in. For a fixed choice,
        `enable_text_input()` and `disable_text_input()` read better.
        """
        self._text_input = enabled

    def enable_text_input(mut self):
        """Take typed text, to read `keyboard.text` in a windowed run.
        Applied with the frame it is set in. See `set_text_input_enabled`.
        """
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
        """Clear every device's edges, keeping what is held, before a
        frame's events are folded in."""
        self.keyboard._new_frame()
        self.mouse._new_frame()
        self._gamepads._new_frame()

    def _release_held(mut self, time: Float64 = 0.0):
        """Let go of every key and button on every device, each with its
        released edge and a release event at `time`: the window lost focus,
        and what is released while it is away is never reported to it."""
        self.keyboard._release_all(time)
        self.mouse._release_all(time)
        self._gamepads._release_all(time)

    def _grow_actions(mut self, players: Int):
        """Make sure the first `players` players have their actions, with
        the built-ins' gamepad buttons, so a `UI` that every pad moves is
        moved by a pad whose player the program never named."""
        while len(self._actions) < players:
            self._actions.append(ActionMap._for_player(len(self._actions)))

    def _read_actions(mut self):
        """Read every player's actions from the devices, once they hold this
        frame's events, before `update`. The pads are read in place: a copy
        of a pad copies its list of events."""
        var no_pad = Gamepad()
        ref slots = self._gamepads._slots
        for player in range(len(self._actions)):
            if player < len(slots):
                self._actions[player]._read(
                    self.keyboard, self.mouse, slots[player]
                )
            else:
                self._actions[player]._read(self.keyboard, self.mouse, no_pad)
