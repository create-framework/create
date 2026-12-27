"""What the pointer hits: a widget drawn rounded is hit only inside its rounded
shape, on its own and in a `UI`, upright and turned; a row such as a
checkbox's is hit along its whole rect, text included."""
from std.testing import TestSuite, assert_false, assert_true

from create import *
from _input import next_frame, point_at, press, release
from create.app._run_state import _reset_run

# 100 x 40 and rounded by 20: a pill. (48, 18) is inside its rect, in the
# empty space of its top right corner.
comptime _PILL = Rectangle((0, 0), 100, 40)
comptime _ROUND = Style(corner_radius=20)
comptime _CORNER = Point(48, 18)


def _canvas() raises -> Canvas:
    return Canvas(300, 300)


def _clicked[W: Widget](mut widget: W, at: Point) raises:
    """Point at `at`, press and let go there, updating `widget` each frame."""
    _reset_run()
    var canvas = _canvas()
    point_at(at)
    widget.update(canvas)
    next_frame()
    press(at)
    widget.update(canvas)
    next_frame()
    release(at)
    widget.update(canvas)


def test_a_rounded_buttons_empty_corner_misses_it() raises -> None:
    var button = Button("OK", _PILL, style=_ROUND)
    _clicked(button, _CORNER)
    assert_false(button.is_hovered())
    assert_false(button.just_clicked())
    _clicked(button, Point(40, 0))  # inside the rounding
    assert_true(button.just_clicked())


def test_a_turned_rounded_buttons_empty_corner_misses_it() raises -> None:
    # Turned a quarter, the corner at (48, 18) turns to (-18, 48).
    var turned = Rectangle((0, 0), 100, 40, rotation=PI / 2)
    var button = Button("OK", turned, style=_ROUND)
    _clicked(button, Point(-18, 48))
    assert_false(button.is_hovered())
    _clicked(button, Point(0, 40))
    assert_true(button.just_clicked())


def test_a_rounded_fields_empty_corner_misses_it() raises -> None:
    var field = TextField("hi", _PILL, container=_ROUND)
    _clicked(field, _CORNER)
    assert_false(field.is_focused())
    _clicked(field, Point(40, 0))
    assert_true(field.is_focused())


def test_a_rounded_corner_lets_the_widget_beneath_have_it() raises -> None:
    var ui = UI()
    var beneath = ui.add(Button("Beneath", Rectangle((0, 0), 200, 100)))
    var above = ui.add(Button("Above", _PILL, style=_ROUND))
    _reset_run()
    var canvas = _canvas()
    point_at(_CORNER)
    ui.update(canvas)
    assert_true(ui[beneath].is_hovered())
    assert_false(ui[above].is_hovered())
    next_frame()
    point_at(Point(40, 0))
    ui.update(canvas)
    assert_true(ui[above].is_hovered())
    assert_false(ui[beneath].is_hovered())


def test_the_gaps_between_a_number_fields_parts_miss_it() raises -> None:
    # 300 x 40, from x = -150 to 150: the plus button's 40 square at the
    # right end, from 110, the minus button's 8 before it, from 62 to 102,
    # and the field 8 before that, up to 54. So the gaps are at x = 54 to 62
    # and 102 to 110.
    var ui = UI()
    var beneath = ui.add(Button("Beneath", Rectangle((0, 0), 300, 100)))
    _ = ui.add(NumberField(0, 0, 10, Rectangle((0, 0), 300, 40)))
    _reset_run()
    var canvas = _canvas()
    for x in [58.0, 106.0]:
        point_at(Point(x, 0))
        ui.update(canvas)
        assert_true(ui[beneath].is_hovered())
        next_frame()
    for x in [0.0, 80.0, 130.0]:  # on the field, the minus and the plus
        point_at(Point(x, 0))
        ui.update(canvas)
        assert_false(ui[beneath].is_hovered())
        next_frame()


def test_a_checkbox_is_still_hit_on_its_text() raises -> None:
    var box = Checkbox("Agree", Rectangle((0, 0), 200, 40))
    _clicked(box, Point(50, 0))
    assert_true(box.checked)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
