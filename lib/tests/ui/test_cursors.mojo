"""The cursor a `UI` asks for: the hand over what can be clicked or dragged,
the I-beam over a text field, nothing over the rest, and the program's own
cursor wherever no widget asks, or while it is hidden or the mouse locked."""
from std.testing import TestSuite, assert_equal

from create import *
from _input import next_frame, point_at, press

comptime _LEFT = Rectangle((-100, 0), 160, 40)
comptime _RIGHT = Rectangle((100, 0), 160, 40)
comptime _AWAY = Point(0, 120)


def _canvas() raises -> Canvas:
    return Canvas(400, 300)


def _shown_at(mut ui: UI, mut app: App, at: Point) raises -> Cursor:
    """The cursor shown in a new frame with the pointer at `at`."""
    next_frame(app)
    point_at(app, at)
    var canvas = _canvas()
    ui.update(app, canvas)
    return app._shown_cursor()


def test_the_hand_shows_over_a_button_and_the_arrow_away() raises -> None:
    var ui = UI()
    _ = ui.add(Button("Play", _LEFT))
    var app = App()
    assert_equal(_shown_at(ui, app, _LEFT.position), Cursor.HAND)
    assert_equal(_shown_at(ui, app, _AWAY), Cursor.ARROW)


def test_the_i_beam_shows_over_a_text_field() raises -> None:
    var ui = UI()
    _ = ui.add(TextField("Ada", _LEFT))
    var app = App()
    assert_equal(_shown_at(ui, app, _LEFT.position), Cursor.TEXT)


def test_a_number_field_shows_both_cursors() raises -> None:
    # The I-beam on its field, and the hand on its buttons.
    # 300 x 40 from x = -150: the field up to 54, the minus button from 62
    # to 102, and the plus from 110.
    var ui = UI()
    _ = ui.add(NumberField(5, 0, 10, Rectangle((0, 0), 300, 40)))
    var app = App()
    assert_equal(_shown_at(ui, app, Point(0, 0)), Cursor.TEXT)
    assert_equal(_shown_at(ui, app, Point(130, 0)), Cursor.HAND)
    assert_equal(_shown_at(ui, app, Point(58, 0)), Cursor.ARROW)  # a gap


def test_the_hand_shows_over_each_kind_to_click_or_drag() raises -> None:
    var app = App()
    var rect = Rectangle((0, 0), 200, 120)
    for kind in range(7):
        var ui = UI()
        if kind == 0:
            _ = ui.add(Checkbox("Agree", rect))
        elif kind == 1:
            _ = ui.add(Switch("On", rect))
        elif kind == 2:
            _ = ui.add(ChoiceGroup(["A", "B", "C"], rect))
        elif kind == 3:
            _ = ui.add(Tabs(["A", "B"], rect))
        elif kind == 4:
            _ = ui.add(Slider(0.5, 0, 1, rect))
        elif kind == 5:
            _ = ui.add(Dropdown(["A", "B"], rect))
        else:
            _ = ui.add(Button("Go", rect))
        assert_equal(_shown_at(ui, app, Point(0, 0)), Cursor.HAND)


def test_a_label_a_panel_and_a_disabled_button_ask_for_nothing() raises -> None:
    var ui = UI()
    _ = ui.add(Panel(Rectangle((0, 0), 400, 300)))
    _ = ui.add(Label("Name", _LEFT))
    _ = ui.add(Button("Play", _RIGHT, enabled=False))
    var app = App()
    app.window.set_cursor(Cursor.CROSSHAIR)
    assert_equal(_shown_at(ui, app, _LEFT.position), Cursor.CROSSHAIR)
    assert_equal(_shown_at(ui, app, _RIGHT.position), Cursor.CROSSHAIR)
    assert_equal(_shown_at(ui, app, _AWAY), Cursor.CROSSHAIR)


def test_the_programs_cursor_comes_back_and_reads_back_unchanged() raises -> (
    None
):
    var ui = UI()
    _ = ui.add(Button("Play", _LEFT))
    var app = App()
    app.window.set_cursor(Cursor.CROSSHAIR)
    assert_equal(_shown_at(ui, app, _LEFT.position), Cursor.HAND)
    assert_equal(app.window.cursor(), Cursor.CROSSHAIR)
    # A frame the tree isn't updated in, the request has lapsed.
    next_frame(app)
    assert_equal(app._shown_cursor(), Cursor.CROSSHAIR)


def test_a_hidden_cursor_or_a_locked_mouse_wins() raises -> None:
    var ui = UI()
    _ = ui.add(Button("Play", _LEFT))
    var app = App()
    app.window.set_cursor(Cursor.HIDDEN)
    assert_equal(_shown_at(ui, app, _LEFT.position), Cursor.HIDDEN)
    app.window.set_cursor(Cursor.ARROW)
    app.input.lock_mouse()
    assert_equal(_shown_at(ui, app, _LEFT.position), Cursor.ARROW)


def test_a_ui_with_cursors_off_asks_for_nothing() raises -> None:
    var ui = UI()
    assert_equal(ui.is_cursors_enabled(), True)
    ui.disable_cursors()
    assert_equal(ui.is_cursors_enabled(), False)
    _ = ui.add(Button("Play", _LEFT))
    var app = App()
    assert_equal(_shown_at(ui, app, _LEFT.position), Cursor.ARROW)


def test_a_dragged_slider_keeps_the_hand_past_its_end() raises -> None:
    var ui = UI()
    _ = ui.add(Slider(0.5, 0, 1, _LEFT))
    var app = App()
    var canvas = _canvas()
    assert_equal(_shown_at(ui, app, _LEFT.position), Cursor.HAND)
    next_frame(app)
    press(app, _LEFT.position)
    ui.update(app, canvas)
    assert_equal(app._shown_cursor(), Cursor.HAND)
    assert_equal(_shown_at(ui, app, _AWAY), Cursor.HAND)  # still held


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
