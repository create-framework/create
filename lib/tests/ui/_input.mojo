"""Feeding the mouse in a UI test, as the run loop would between frames."""

from create import *
from create.input._input_state import _input
from create.app._run_state import _new_input_frame, _count_frame


def next_frame():
    """Start a new frame: clear last frame's presses and releases, and its
    requests, and count it, as the loop does."""
    _new_input_frame()
    _count_frame()


def point_at(position: Point):
    _input()[]._mouse_move(position)


def press(position: Point):
    _input()[]._mouse_button_down(Mouse.LEFT, position)


def release(position: Point):
    _input()[]._mouse_button_up(Mouse.LEFT, position)


def press_key(key: Key):
    _input()[]._key_down(key)


def release_key(key: Key):
    _input()[]._key_up(key)


def connect_pad(id: Int = 1):
    _input()[]._gamepads._connect(id, "Test pad")


def press_pad(button: Gamepad, id: Int = 1):
    """Press and let go of `button` within the frame: its press reads this
    frame, and nothing stays held."""
    _input()[]._gamepads._button_down(id, button)
    _input()[]._gamepads._button_up(id, button)
