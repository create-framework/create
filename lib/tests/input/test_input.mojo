"""`Input`'s own settings and the requests that last a frame."""

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create.input.input import Input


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


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
