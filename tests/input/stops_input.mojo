"""The calls in `input` that stop the program, one case each, run by
test_input_stops.mojo (see tests/README.md)."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    var actions = ActionMap()
    actions.bind("jump", Key.SPACE)
    if which == "is-down":
        _ = actions.is_down("jupm")
    elif which == "just-pressed":
        _ = actions.just_pressed("jupm")
    elif which == "just-released":
        _ = actions.just_released("jupm")
