"""The calls in `input` that stop the program, one case each, run by
test_input_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *


def _read_missing_player(input: Input):
    """Read player 1's actions through an immutable `Input`."""
    _ = input.actions(1).is_pressed("jump")


def main() raises:
    var which = String(argv()[1])
    var input = Input()
    var actions = ActionMap()
    actions.bind("jump", Key.SPACE)
    actions.bind_vector("move", left=Key.A)
    actions.bind_axis("turn", negative=Key.Q)
    if which == "is-down":
        _ = actions.is_pressed("jupm")
    elif which == "just-pressed":
        _ = actions.just_pressed("jupm")
    elif which == "just-released":
        _ = actions.just_released("jupm")
    elif which == "is-down-vector":
        _ = actions.is_pressed("move")
    elif which == "axis-of-buttons":
        _ = actions.axis("jump")
    elif which == "vector-of-axis":
        _ = actions.vector("turn")
    elif which == "bind-vector":
        actions.bind("move", Key.SPACE)
    elif which == "bind-axis-buttons":
        actions.bind_axis("jump", negative=Key.Q)
    elif which == "bind-vector-axis":
        actions.bind_vector("turn", left=Key.A)
    elif which == "axis-unbound":
        _ = actions.axis("nothing")
    elif which == "vector-unbound":
        _ = actions.vector("nothing")
    elif which == "bind-vector-built-in":
        actions.bind_vector(Action.QUIT, up=Key.Q)
    elif which == "bind-axis-built-in":
        actions.bind_axis(Action.FULLSCREEN, positive=Key.F11)
    elif which == "gamepad":
        _ = input.gamepad(-1)
    elif which == "actions":
        _ = input.actions(-1).bindings("jump")
    elif which == "actions-missing":
        _read_missing_player(input)
