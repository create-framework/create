"""The calls in `input` that stop the program, one case each, run by
test_input_stops.mojo (see lib/tests/README.md)."""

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
    elif which == "key-low":
        print(Key(-5))
    elif which == "key-high":
        print(Key(512))
    elif which == "mouse-low":
        print(Mouse(-1))
    elif which == "mouse-high":
        print(Mouse(256))
    elif which == "gamepad-low":
        print(Gamepad(-2))
    elif which == "gamepad-high":
        print(Gamepad(28))
    elif which == "gamepad-axis-low":
        print(GamepadAxis(-2))
    elif which == "gamepad-axis-high":
        print(GamepadAxis(6))
    elif which == "stick-low":
        print(Stick(-1))
    elif which == "stick-high":
        print(Stick(2))
