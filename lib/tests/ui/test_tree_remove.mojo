"""Changing the widget tree while it runs: `remove` takes a widget and what
is inside it out for good, and `visible` hides a part of the tree, which then
takes no room, reacts to nothing, and loses focus, until it is shown again."""
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_true,
)

from create import *
from _input import next_frame, point_at, press, press_key, release

# The defaults: `spacing` 8, `control_height` 40.
comptime _GAP = 8.0
comptime _CONTROL = 40.0


def _canvas() raises -> Canvas:
    return Canvas(400, 300, antialiasing=Antialiasing.OFF)


def _click(mut ui: UI, mut app: App, at: Point) raises:
    """Press and let go at `at` within one frame, then update the tree."""
    next_frame(app)
    point_at(app, at)
    press(app, at)
    release(app, at)
    var canvas = _canvas()
    ui.update(app, canvas)


def _tab(mut ui: UI, mut app: App) raises:
    next_frame(app)
    press_key(app, Key.TAB)
    var canvas = _canvas()
    ui.update(app, canvas)
    next_frame(app)
    app.input._key_up(Key.TAB)


def test_a_removed_widget_leaves_its_column_closed_up() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    var first = ui.add(Button("A"), list)
    var second = ui.add(Button("B"), list)
    var third = ui.add(Button("C"), list)
    ui.remove(second)
    var app = App()
    var canvas = _canvas()
    ui.update(app, canvas)
    assert_equal(ui[first].rect.top(), 150.0)
    assert_equal(ui[third].rect.top(), 150.0 - _CONTROL - _GAP)


def test_removing_a_panel_removes_what_is_inside_it() raises -> None:
    var ui = UI()
    var card = ui.add(Panel(Rectangle((0, 0), 200, 100)))
    var ok = ui.add(Button("OK", Rectangle((0, 0), 100, 40)), card)
    var app = App()
    _tab(ui, app)
    assert_true(ui.is_focused(ok))
    ui.remove(card)
    assert_false(Bool(ui._focused))  # the focus left with it
    var canvas = _canvas()
    canvas.background(Color.WHITE)
    ui.update(app, canvas)
    canvas.draw(ui)
    assert_equal(canvas.color_at((0, 0)), Color.WHITE)  # nothing drawn
    assert_equal(len(ui._free), 2)


def test_a_new_widget_takes_a_removed_ones_place_not_its_handle() raises -> (
    None
):
    var ui = UI()
    var old = ui.add(Button("Old", Rectangle((0, 0), 100, 40)))
    ui.remove(old)
    var new = ui.add(Button("New", Rectangle((0, 0), 100, 40)))
    assert_equal(new._index, old._index)  # the same place in the list
    assert_true(new != old)  # but a handle of its own
    assert_equal(ui[new].text, "New")


def test_a_hidden_widget_takes_no_room_and_comes_back() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    var first = ui.add(Button("A"), list)
    var second = ui.add(Button("B"), list)
    var third = ui.add(Button("C"), list)
    ui.set_visible(second, False)
    assert_false(ui.is_visible(second))
    var app = App()
    var canvas = _canvas()
    ui.update(app, canvas)
    assert_equal(ui[third].rect.top(), 150.0 - _CONTROL - _GAP)
    ui.set_visible(second, True)
    ui.update(app, canvas)
    assert_equal(ui[second].rect.top(), 150.0 - _CONTROL - _GAP)
    assert_equal(ui[third].rect.top(), 150.0 - 2 * (_CONTROL + _GAP))
    assert_equal(ui[first].rect.top(), 150.0)


def test_a_hidden_part_is_not_drawn_or_clicked() raises -> None:
    var ui = UI()
    var card = ui.add(Panel(Rectangle((0, 0), 200, 100)))
    var ok = ui.add(Button("OK", Rectangle((0, 0), 100, 40)), card)
    ui.hide(card)
    var app = App()
    _click(ui, app, (0, 0))
    assert_false(ui[ok].just_clicked())
    assert_false(ui.wants_mouse(app))
    var canvas = _canvas()
    canvas.background(Color.WHITE)
    canvas.draw(ui)
    assert_equal(canvas.color_at((0, 0)), Color.WHITE)


def test_a_button_hidden_as_it_is_clicked_reports_the_click_once() raises -> (
    None
):
    var ui = UI()
    var ok = ui.add(Button("OK", Rectangle((0, 0), 100, 40)))
    var app = App()
    _click(ui, app, (0, 0))
    assert_true(ui[ok].just_clicked())
    ui.hide(ok)
    next_frame(app)
    var canvas = _canvas()
    ui.update(app, canvas)
    assert_false(ui[ok].just_clicked())  # not again, every frame it is hidden


def test_a_hidden_widget_loses_focus_and_tab_skips_it() raises -> None:
    var ui = UI()
    var first = ui.add(Button("A", Rectangle((0, 50), 100, 40)))
    var second = ui.add(Button("B", Rectangle((0, -50), 100, 40)))
    var app = App()
    _tab(ui, app)
    assert_true(ui.is_focused(first))
    ui.hide(first)
    var canvas = _canvas()
    ui.update(app, canvas)
    assert_false(ui.is_focused(first))
    _tab(ui, app)
    assert_true(ui.is_focused(second))
    _tab(ui, app)
    assert_true(ui.is_focused(second))  # the only one shown
    ui.focus(first)
    assert_true(ui.is_focused(second))  # a hidden widget takes no focus


def _is_blank(ui: UI) raises -> Bool:
    """Whether drawing `ui` now draws nothing round the canvas's middle,
    where a widget no layout has placed would be."""
    var canvas = _canvas()
    canvas.background(Color.WHITE)
    canvas.draw(ui)
    for x in range(-60, 61, 2):
        for y in range(-24, 25, 2):
            if canvas.color_at(Point(x, y)) != Color.WHITE:
                return False
    return True


def test_a_widget_shown_or_added_after_update_waits_for_the_next() raises -> (
    None
):
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    var first = ui.add(Button("A"), list)
    var hidden = ui.add(Button("B", Rectangle((0, -100), 100, 40)), list)
    ui.hide(hidden)
    var app = App()
    point_at(app, (180, 140))
    var canvas = _canvas()
    ui.update(app, canvas)
    assert_true(_is_blank(ui))
    ui.show(hidden)
    ui.focus(hidden)  # nor does its ring show yet
    _ = ui.add(Label("New"), list)
    assert_true(_is_blank(ui))
    next_frame(app)
    canvas.background(Color.WHITE)
    ui.update(app, canvas)
    canvas.draw(ui)
    assert_true(canvas.color_at((-40, -100)) != Color.WHITE)
    _ = first


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
