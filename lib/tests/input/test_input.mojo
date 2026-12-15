"""`Input`'s own settings and the requests that last a frame."""

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create.input.input import Input
from create.input.gamepad_button import GamepadButton
from create.input.key import Key
from create.input.action import Action
from create.input.mouse_button import MouseButton
from create.math.point import Point
from create.math.vector import Vector


def test_the_switches_verbs_read_back_through_their_is_methods() raises -> None:
    var input = Input()
    assert_false(input.is_mouse_locked())
    input.lock_mouse()
    assert_true(input.is_mouse_locked())
    input.unlock_mouse()
    assert_false(input.is_mouse_locked())
    assert_false(input.is_text_input_enabled())
    input.enable_text_input()
    assert_true(input.is_text_input_enabled())
    input.disable_text_input()
    assert_false(input.is_text_input_enabled())


def test_the_clipboard_reads_back_and_counts_each_write() raises -> None:
    var input = Input()
    assert_equal(input.clipboard(), "")
    input.set_clipboard("mine")
    input.set_clipboard("mine")
    assert_equal(input.clipboard(), "mine")
    assert_equal(input._clipboard_writes, 2)


def test_a_widgets_text_input_request_lasts_its_frame() raises -> None:
    var input = Input()
    input._request_text_input()
    assert_true(input._takes_text_input())
    assert_false(input.is_text_input_enabled())
    input._start_frame()
    assert_false(input._takes_text_input())


def test_the_programs_text_input_outlasts_the_frame() raises -> None:
    var input = Input()
    input.enable_text_input()
    input._start_frame()
    assert_true(input._takes_text_input())


def test_a_widgets_use_of_the_keys_lasts_its_frame() raises -> None:
    var input = Input()
    input._use_keys()
    assert_true(input._keys_used)
    input._start_frame()
    assert_false(input._keys_used)


def test_each_claimant_gets_a_new_number() raises -> None:
    var input = Input()
    var first = input._new_claimant()
    assert_true(input._new_claimant() != first)


def test_each_press_reads_its_own_device_and_player() raises -> None:
    var input = Input()
    input._gamepads._connect(1, "One")
    input._gamepads._connect(2, "Two")
    input.bind("jump", Key.A)
    input.bind("fire", GamepadButton.SOUTH, player=1)
    input._key_down(Key.A)
    input._mouse_button_down(MouseButton.RIGHT, Point(0, 0))
    input._gamepads._button_down(2, GamepadButton.SOUTH)
    input._read_actions()
    assert_true(input.is_pressed(Key.A))
    assert_false(input.is_pressed(Key.B))
    assert_true(input.just_pressed(MouseButton.RIGHT))
    assert_false(input.is_pressed(MouseButton.LEFT))
    assert_false(input.is_pressed(GamepadButton.SOUTH))
    assert_true(input.just_pressed(GamepadButton.SOUTH, player=1))
    assert_true(input.is_pressed("jump"))
    assert_true(input.just_pressed("fire", player=1))


def test_a_slot_no_pad_holds_reads_as_nothing() raises -> None:
    var input = Input()
    assert_false(input.is_gamepad_connected(player=3))
    assert_false(input.is_pressed(GamepadButton.SOUTH, player=3))
    assert_equal(input.gamepad_left_stick(player=3), Vector.ZERO)
    assert_equal(input.gamepad_name(player=3), "")
    assert_equal(len(input.gamepad_events(player=3)), 0)


def test_a_connected_pads_player_reads_the_built_in_actions() raises -> None:
    var input = Input()
    input._gamepads._connect(1, "One")
    input._gamepads._connect(2, "Two")
    input._read_actions()
    input._gamepads._button_down(2, GamepadButton.SOUTH)
    input._read_actions()
    assert_true(input.just_pressed(Action.UI_ACCEPT, player=1))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
