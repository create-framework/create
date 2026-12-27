"""`ChoiceGroup`: choosing by a click, the arrows, and a gamepad, and how it
is drawn."""
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from _input import (
    connect_pad,
    next_frame,
    point_at,
    press,
    press_key,
    press_pad,
    release,
)
from create.input._input_state import _input
from create.app._run_state import _reset_run

comptime _RECT = Rectangle((0, 0), 200, 120)
"""Three options, 40 tall each: their middles 40 above the centre, at it,
and 40 below it, their circles 90 left of it."""


def _group() -> ChoiceGroup:
    return ChoiceGroup(["Easy", "Normal", "Hard"], _RECT, selected=1)


def _click(mut group: ChoiceGroup, down: Point, up: Point) raises:
    """Press the mouse at `down` and let go at `up`, a frame each."""
    var canvas = Canvas(400, 300)
    next_frame()
    point_at(down)
    press(down)
    group.update(canvas)
    next_frame()
    point_at(up)
    release(up)
    group.update(canvas)


def test_a_click_on_an_option_chooses_it() raises -> None:
    var group = _group()
    _reset_run()
    _click(group, (0, -40), (0, -40))
    assert_equal(group.selected, 2)
    assert_true(group.just_changed())
    assert_equal(group.selected_text(), "Hard")


def test_a_press_and_a_release_on_different_options_choose_none() raises:
    var group = _group()
    _reset_run()
    _click(group, (0, 40), (0, -40))
    assert_equal(group.selected, 1)
    assert_false(group.just_changed())


def _in_a_ui(mut ui: UI) raises -> WidgetHandle[ChoiceGroup]:
    var handle = ui.add(_group())
    ui.focus(handle)
    point_at((300, 300))
    connect_pad()
    return handle


def test_the_arrows_move_the_choice_and_stop_at_the_ends() raises -> None:
    var ui = UI()
    _reset_run()
    var group = _in_a_ui(ui)
    var canvas = Canvas(400, 300)
    for expected in [2, 2, 1, 0, 0]:
        next_frame()
        var key = Key.DOWN if expected == 2 else Key.UP
        press_key(key)
        ui.update(canvas)
        _input()[]._key_up(key)
        assert_equal(ui[group].selected, expected)
        assert_true(ui.is_focused(group))  # the arrows don't move focus away


def test_a_gamepad_push_moves_the_choice() raises -> None:
    var ui = UI()
    _reset_run()
    var group = _in_a_ui(ui)
    var canvas = Canvas(400, 300)
    next_frame()
    press_pad(Gamepad.DPAD_UP)
    ui.update(canvas)
    assert_equal(ui[group].selected, 0)
    assert_true(ui[group].just_changed())
    assert_true(ui.is_focused(group))


def test_its_ring_goes_round_the_chosen_option() raises -> None:
    var group = _group()
    assert_equal(group._ring().position, Point(-90, 0))
    group.selected = 0
    assert_equal(group._ring().position, Point(-90, 40))


def test_the_chosen_option_has_a_dot() raises -> None:
    var colors = ColorScheme.light()
    var group = ChoiceGroup(["Easy", "Normal", "Hard"], _RECT, selected=0)
    _reset_run()
    point_at((300, 300))
    var canvas = Canvas(400, 300, antialiasing=Antialiasing.OFF)
    canvas.background(Color.WHITE)
    group.update(canvas)
    canvas.draw(group)
    assert_equal(canvas.color_at((-90, 40)), colors.primary)  # the dot
    assert_equal(canvas.color_at((-90, 0)), Color.WHITE)  # an empty circle


def test_a_halo_shows_behind_the_option_under_the_pointer() raises -> None:
    var group = _group()
    _reset_run()
    point_at((-90, -40))  # on Hard's circle
    var canvas = Canvas(400, 300, antialiasing=Antialiasing.OFF)
    canvas.background(Color.WHITE)
    group.update(canvas)
    canvas.draw(group)
    assert_true(canvas.color_at((-90, -40)) != Color.WHITE)  # in Hard's halo
    assert_equal(canvas.color_at((-90, 40)), Color.WHITE)  # Easy: none


def test_a_ui_measures_an_option_a_control_tall() raises -> None:
    var ui = UI()
    var group = ui.add(ChoiceGroup(["A", "B", "C", "D"]))
    _reset_run()
    point_at((300, 300))
    var canvas = Canvas(400, 300)
    ui.update(canvas)
    assert_equal(ui[group].rect.height, 4 * 40.0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
