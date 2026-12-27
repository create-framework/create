"""The calls in `input` that stop the program, one case each, run by
test_input_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *
from create.app._run_state import _reset_run


def outside_a_run(which: String) raises:
    """The calls that need a running program, made without one."""
    if which == "outside-rumble":
        Input.rumble(0.2)
    elif which == "outside-bind":
        Input.bind("jump", Key.SPACE)
    elif which == "outside-bind-axis":
        Input.bind_axis("turn", negative=Key.Q)
    elif which == "outside-bind-vector":
        Input.bind_vector("move", left=Key.A)
    elif which == "outside-unbind":
        Input.unbind("jump")
    elif which == "outside-set-mouse-locked":
        Input.set_mouse_locked(True)
    elif which == "outside-lock-mouse":
        Input.lock_mouse()
    elif which == "outside-unlock-mouse":
        Input.unlock_mouse()
    elif which == "outside-set-text-input-enabled":
        Input.set_text_input_enabled(True)
    elif which == "outside-enable-text-input":
        Input.enable_text_input()
    elif which == "outside-disable-text-input":
        Input.disable_text_input()
    elif which == "outside-set-clipboard":
        Input.set_clipboard("early")


def main() raises:
    var which = String(argv()[1])
    if which.startswith("outside-"):
        outside_a_run(which)
        return
    _reset_run()
    Input.bind("jump", Key.SPACE)
    Input.bind_vector("move", left=Key.A)
    Input.bind_axis("turn", negative=Key.Q)
    if which == "is-down":
        _ = Input.is_pressed("jupm")
    elif which == "just-pressed":
        _ = Input.just_pressed("jupm")
    elif which == "just-released":
        _ = Input.just_released("jupm")
    elif which == "is-down-vector":
        _ = Input.is_pressed("move")
    elif which == "axis-of-buttons":
        _ = Input.axis("jump")
    elif which == "vector-of-axis":
        _ = Input.vector("turn")
    elif which == "bind-vector":
        Input.bind("move", Key.SPACE)
    elif which == "bind-axis-buttons":
        Input.bind_axis("jump", negative=Key.Q)
    elif which == "bind-vector-axis":
        Input.bind_vector("turn", left=Key.A)
    elif which == "axis-unbound":
        _ = Input.axis("nothing")
    elif which == "vector-unbound":
        _ = Input.vector("nothing")
    elif which == "bind-vector-built-in":
        Input.bind_vector(Action.QUIT, up=Key.Q)
    elif which == "bind-axis-built-in":
        Input.bind_axis(Action.FULLSCREEN, positive=Key.F11)
    elif which == "gamepad":
        _ = Input.gamepad_left_stick(player=-1)
    elif which == "actions":
        _ = Input.bindings("jump", player=-1)
    elif which == "actions-missing":
        _ = Input.is_pressed("jump", player=1)
    elif which == "gamepad-events":
        _ = len(Input.gamepad_events(player=-1))
    elif which == "is-gamepad-connected":
        _ = Input.is_gamepad_connected(player=-1)
    elif which == "gamepad-just-connected":
        _ = Input.gamepad_just_connected(player=-1)
    elif which == "gamepad-just-disconnected":
        _ = Input.gamepad_just_disconnected(player=-1)
    elif which == "gamepad-name":
        _ = Input.gamepad_name(player=-1)
    elif which == "gamepad-right-stick":
        _ = Input.gamepad_right_stick(player=-1)
    elif which == "gamepad-left-trigger":
        _ = Input.gamepad_left_trigger(player=-1)
    elif which == "gamepad-right-trigger":
        _ = Input.gamepad_right_trigger(player=-1)
    elif which == "gamepad-button":
        _ = Input.gamepad_button(player=-1)
    elif which == "rumble":
        Input.rumble(0.2, player=-1)
    elif which == "unbind":
        Input.unbind("jump", player=-1)
    elif which == "is-down-gamepad":
        _ = Input.is_pressed(Gamepad.SOUTH, player=-1)
