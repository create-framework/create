"""`Input`'s own settings and the requests that last a frame."""

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create.input.input import Input
from create.input.gamepad import Gamepad
from create.input.key import Key
from create.input.action import Action
from create.input.mouse import Mouse
from create.math.point import Point
from create.math.vector import Vector
from create.input._input_state import _input
from create.app._run_state import _reset_run


def test_the_switches_verbs_read_back_through_their_is_methods() raises -> None:
    _reset_run()
    assert_false(Input.is_mouse_locked())
    Input.lock_mouse()
    assert_true(Input.is_mouse_locked())
    Input.unlock_mouse()
    assert_false(Input.is_mouse_locked())
    assert_false(Input.is_text_input_enabled())
    Input.enable_text_input()
    assert_true(Input.is_text_input_enabled())
    Input.disable_text_input()
    assert_false(Input.is_text_input_enabled())


def test_the_clipboard_reads_back_and_counts_each_write() raises -> None:
    _reset_run()
    assert_equal(Input.clipboard(), "")
    Input.set_clipboard("mine")
    Input.set_clipboard("mine")
    assert_equal(Input.clipboard(), "mine")
    assert_equal(_input()[]._clipboard_writes, 2)


def test_a_widgets_text_input_request_lasts_its_frame() raises -> None:
    _reset_run()
    _input()[]._request_text_input()
    assert_true(_input()[]._takes_text_input())
    assert_false(Input.is_text_input_enabled())
    _input()[]._start_frame()
    assert_false(_input()[]._takes_text_input())


def test_the_programs_text_input_outlasts_the_frame() raises -> None:
    _reset_run()
    Input.enable_text_input()
    _input()[]._start_frame()
    assert_true(_input()[]._takes_text_input())


def test_a_widgets_use_of_the_keys_lasts_its_frame() raises -> None:
    _reset_run()
    _input()[]._use_keys()
    assert_true(_input()[]._keys_used)
    _input()[]._start_frame()
    assert_false(_input()[]._keys_used)


def test_each_claimant_gets_a_new_number() raises -> None:
    _reset_run()
    var first = _input()[]._new_claimant()
    assert_true(_input()[]._new_claimant() != first)


def test_each_press_reads_its_own_device_and_player() raises -> None:
    _reset_run()
    _input()[]._gamepads._connect(1, "One")
    _input()[]._gamepads._connect(2, "Two")
    Input.bind("jump", Key.A)
    Input.bind("fire", Gamepad.SOUTH, player=1)
    _input()[]._key_down(Key.A)
    _input()[]._mouse_button_down(Mouse.RIGHT, Point(0, 0))
    _input()[]._gamepads._button_down(2, Gamepad.SOUTH)
    _input()[]._read_actions()
    assert_true(Input.is_pressed(Key.A))
    assert_false(Input.is_pressed(Key.B))
    assert_true(Input.just_pressed(Mouse.RIGHT))
    assert_false(Input.is_pressed(Mouse.LEFT))
    assert_false(Input.is_pressed(Gamepad.SOUTH))
    assert_true(Input.just_pressed(Gamepad.SOUTH, player=1))
    assert_true(Input.is_pressed("jump"))
    assert_true(Input.just_pressed("fire", player=1))


def test_a_slot_no_pad_holds_reads_as_nothing() raises -> None:
    _reset_run()
    assert_false(Input.is_gamepad_connected(player=3))
    assert_false(Input.is_pressed(Gamepad.SOUTH, player=3))
    assert_equal(Input.gamepad_left_stick(player=3), Vector.ZERO)
    assert_equal(Input.gamepad_name(player=3), "")
    assert_equal(len(Input.gamepad_events(player=3)), 0)


def test_a_connected_pads_player_reads_the_built_in_actions() raises -> None:
    _reset_run()
    _input()[]._gamepads._connect(1, "One")
    _input()[]._gamepads._connect(2, "Two")
    _input()[]._read_actions()
    _input()[]._gamepads._button_down(2, Gamepad.SOUTH)
    _input()[]._read_actions()
    assert_true(Input.just_pressed(Action.UI_ACCEPT, player=1))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
