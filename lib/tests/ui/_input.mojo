"""Feeding the mouse in a UI test, as the run loop would between frames."""

from create import *


def next_frame(mut app: App):
    """Start a new frame: clear last frame's presses and releases, and its
    requests, and count it, as the loop does."""
    app._new_input_frame()
    app._count_frame()


def point_at(mut app: App, position: Point):
    app.input._mouse_move(position)


def press(mut app: App, position: Point):
    app.input._mouse_button_down(Mouse.LEFT, position)


def release(mut app: App, position: Point):
    app.input._mouse_button_up(Mouse.LEFT, position)


def press_key(mut app: App, key: Key):
    app.input._key_down(key)


def release_key(mut app: App, key: Key):
    app.input._key_up(key)


def connect_pad(mut app: App, id: Int = 1):
    app.input._gamepads._connect(id, "Test pad")


def press_pad(mut app: App, button: Gamepad, id: Int = 1):
    """Press and let go of `button` within the frame: its press reads this
    frame, and nothing stays held."""
    app.input._gamepads._button_down(id, button)
    app.input._gamepads._button_up(id, button)
