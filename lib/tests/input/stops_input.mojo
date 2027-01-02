"""The calls in `input` that stop the program, one case each, run by
test_input_stops.mojo (see lib/tests/README.md)."""

from std.math import nan
from std.sys import argv

from create import *


def _read_missing_player(input: Input):
    """Read player 1's actions through an immutable `Input`."""
    _ = input.is_pressed("jump", player=1)


def main() raises:
    var which = String(argv()[1])
    var input = Input()
    input.bind("jump", Key.SPACE)
    input.bind_vector("move", left=Key.A)
    input.bind_axis("turn", negative=Key.Q)
    if which == "is-down":
        _ = input.is_pressed("jupm")
    elif which == "just-pressed":
        _ = input.just_pressed("jupm")
    elif which == "just-released":
        _ = input.just_released("jupm")
    elif which == "is-down-vector":
        _ = input.is_pressed("move")
    elif which == "axis-of-buttons":
        _ = input.axis("jump")
    elif which == "vector-of-axis":
        _ = input.vector("turn")
    elif which == "bind-vector":
        input.bind("move", Key.SPACE)
    elif which == "bind-axis-buttons":
        input.bind_axis("jump", negative=Key.Q)
    elif which == "bind-vector-axis":
        input.bind_vector("turn", left=Key.A)
    elif which == "axis-unbound":
        _ = input.axis("nothing")
    elif which == "vector-unbound":
        _ = input.vector("nothing")
    elif which == "bind-vector-built-in":
        input.bind_vector(Action.QUIT, up=Key.Q)
    elif which == "bind-axis-built-in":
        input.bind_axis(Action.FULLSCREEN, positive=Key.F11)
    elif which == "gamepad":
        _ = input.gamepad_left_stick(player=-1)
    elif which == "actions":
        _ = input.bindings("jump", player=-1)
    elif which == "actions-missing":
        _read_missing_player(input)
    elif which == "gamepad-events":
        _ = len(input.gamepad_events(player=-1))
    elif which == "is-gamepad-connected":
        _ = input.is_gamepad_connected(player=-1)
    elif which == "gamepad-just-connected":
        _ = input.gamepad_just_connected(player=-1)
    elif which == "gamepad-just-disconnected":
        _ = input.gamepad_just_disconnected(player=-1)
    elif which == "gamepad-name":
        _ = input.gamepad_name(player=-1)
    elif which == "gamepad-right-stick":
        _ = input.gamepad_right_stick(player=-1)
    elif which == "gamepad-left-trigger":
        _ = input.gamepad_left_trigger(player=-1)
    elif which == "gamepad-right-trigger":
        _ = input.gamepad_right_trigger(player=-1)
    elif which == "gamepad-button":
        _ = input.gamepad_button(player=-1)
    elif which == "rumble":
        input.rumble(0.2, player=-1)
    elif which == "unbind":
        input.unbind("jump", player=-1)
    elif which == "is-down-gamepad":
        _ = input.is_pressed(Gamepad.SOUTH, player=-1)
    elif which == "is-down-anyone":
        _ = input.is_pressed("jupm", player=None)
    elif which == "axis-anyone":
        _ = input.axis("jump", player=None)
    elif which == "gamepad-stick":
        _ = input.gamepad_stick(Stick.LEFT, player=-1)
    elif which == "dead-zone":
        input.set_gamepad_stick_dead_zone(1)
    elif which == "dead-zone-nan":
        input.set_gamepad_stick_dead_zone(nan[DType.float64]())
    elif which == "typed-unbound":
        _ = input.just_typed("jupm")
    elif which == "shortcut-player":
        _ = input.is_pressed(Binding(Gamepad.SOUTH), player=-1)
    elif which == "shortcut-player-pressed":
        _ = input.just_pressed(Binding(Gamepad.SOUTH), player=-1)
    elif which == "shortcut-player-typed":
        _ = input.just_typed(Binding(Gamepad.SOUTH), player=-1)
