"""Feeding the mouse in a UI test, as the run loop would between frames."""

from create import *


def next_frame(mut context: Context):
    """Start a new frame: clear last frame's presses and releases, and its
    requests, and count it, as the loop does."""
    context._new_input_frame()
    context._count_frame()


def point_at(mut context: Context, position: Point):
    context.input.mouse._move(position)


def press(mut context: Context, position: Point):
    context.input.mouse._button_down(MouseButton.LEFT, position)


def release(mut context: Context, position: Point):
    context.input.mouse._button_up(MouseButton.LEFT, position)


def press_key(mut context: Context, key: Key):
    context.input.keyboard._key_down(key)


def release_key(mut context: Context, key: Key):
    context.input.keyboard._key_up(key)


def connect_pad(mut context: Context, id: Int = 1):
    context.input._gamepads._connect(id, "Test pad")


def press_pad(mut context: Context, button: GamepadButton, id: Int = 1):
    """Press and let go of `button` within the frame: its press reads this
    frame, and nothing stays held."""
    context.input._gamepads._button_down(id, button)
    context.input._gamepads._button_up(id, button)
