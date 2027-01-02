"""A control's own `label`: the room it takes at the top of the control's
rect, where the control goes beneath it, and its style."""
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)

from create import *
from create.ui._control_label import _LABEL_GAP, _below_label
from _input import next_frame, point_at, press, release

comptime _LINE = 23.0
"""A line of a label's text, 16 in the packaged font."""
comptime _ROOM = _LINE + _LABEL_GAP


def _update(mut ui: UI) raises:
    var app = App()
    var canvas = Canvas(400, 400)
    ui.update(app, canvas)


def _click(mut ui: UI, mut app: App, at: Point) raises:
    """Press and let go at `at`, in a frame of their own each."""
    var canvas = Canvas(400, 400)
    next_frame(app)
    point_at(app, at)
    press(app, at)
    ui.update(app, canvas)
    next_frame(app)
    release(app, at)
    ui.update(app, canvas)


def test_a_labelled_control_is_taller_by_its_label() raises -> None:
    var ui = UI()
    var slider = ui.add(Slider(0.5, label="Volume"))
    var bar = ui.add(ProgressBar(0.5, label="Loading"))
    var field = ui.add(TextField(label="Name"))
    var number = ui.add(NumberField(1, 0, 9, label="Lives"))
    var dropdown = ui.add(Dropdown(["A", "B"], label="Size"))
    var group = ui.add(ChoiceGroup(["A", "B"], label="Mode"))
    var bare = ui.add(Slider(0.5))
    _update(ui)
    assert_equal(ui[slider].rect.height, 40 + _ROOM)
    assert_equal(ui[bar].rect.height, 20 + _ROOM)
    assert_equal(ui[field].rect.height, 40 + _ROOM)
    assert_equal(ui[number].rect.height, 40 + _ROOM)
    assert_equal(ui[dropdown].rect.height, 40 + _ROOM)
    assert_equal(ui[group].rect.height, 80 + _ROOM)
    assert_equal(ui[bare].rect.height, 40.0)


def test_a_control_is_as_wide_as_a_long_label() raises -> None:
    var ui = UI()
    var label = String("A label much longer than the slider beneath it is")
    var slider = ui.add(Slider(0.5, label=label))
    var plain = ui.add(Label(label))
    _update(ui)
    assert_equal(ui[slider].rect.width, ui[plain].rect.width)


def test_the_control_goes_beneath_its_label() raises -> None:
    var control = _below_label(Rectangle((10, 20), 100, 60), 20)
    assert_equal(control.top(), 30.0)
    assert_equal(control.bottom(), -10.0)
    assert_equal(control.width, 100.0)
    # a rect with no room for it leaves the control none, rather than less
    assert_equal(_below_label(Rectangle((0, 0), 100, 10), 20).height, 0.0)


def test_only_the_control_is_pressed_not_its_label() raises -> None:
    var ui = UI()
    var rect = Rectangle((0, 0), 200, 40 + _ROOM)
    var slider = ui.add(Slider(0, label="Volume", rect=rect))
    var app = App()
    var top = rect.top() - 5
    _click(ui, app, (50, top))
    assert_equal(ui[slider].value, 0.0)
    _click(ui, app, (0, rect.bottom() + 20))
    assert_almost_equal(ui[slider].value, 0.5)


def test_a_labelled_choice_group_picks_the_option_drawn_there() raises -> None:
    var ui = UI()
    var rect = Rectangle((0, 0), 200, 80 + _ROOM)
    var group = ui.add(ChoiceGroup(["A", "B"], rect, label="Mode"))
    var app = App()
    _click(ui, app, (0, rect.bottom() + 20))
    assert_equal(ui[group].selected, 1)
    _click(ui, app, (0, rect.bottom() + 60))
    assert_equal(ui[group].selected, 0)
    _click(ui, app, (0, rect.top() - 5))  # the label
    assert_equal(ui[group].selected, 0)


def test_a_labelled_dropdown_opens_below_its_field() raises -> None:
    var ui = UI()
    var rect = Rectangle((0, 100), 200, 40 + _ROOM)
    var dropdown = ui.add(Dropdown(["A", "B"], rect, label="Size"))
    var app = App()
    _click(ui, app, (0, rect.top() - 5))
    assert_false(ui[dropdown].is_open())
    _click(ui, app, (0, rect.bottom() + 20))
    assert_true(ui[dropdown].is_open())
    assert_equal(ui[dropdown]._item_height(), 40.0)
    assert_almost_equal(ui[dropdown]._list_rect.top(), rect.bottom() - 4)
    # the second item
    _click(ui, app, (0, rect.bottom() - 4 - 4 - 60))
    assert_equal(ui[dropdown].selected, 1)


def test_a_labelled_field_takes_a_click_beneath_its_label() raises -> None:
    var ui = UI()
    var rect = Rectangle((0, 0), 240, 40 + _ROOM)
    var field = ui.add(TextField(label="Name", rect=rect))
    _update(ui)  # a widget is hit where it was last drawn
    var app = App()
    _click(ui, app, (0, rect.top() - 5))
    assert_false(ui[field].is_focused())
    _click(ui, app, (0, rect.bottom() + 20))
    assert_true(ui[field].is_focused())


def test_a_labelled_number_field_keeps_its_buttons_square() raises -> None:
    var ui = UI()
    var rect = Rectangle((0, 0), 240, 40 + _ROOM)
    var number = ui.add(NumberField(1, 0, 9, rect, label="Lives"))
    var app = App()
    _click(ui, app, (100, rect.bottom() + 20))  # the + button
    assert_equal(ui[number].value, 2.0)
    assert_equal(ui[number]._plus.rect.width, 40.0)
    assert_equal(ui[number]._plus.rect.height, 40.0)


def test_a_label_is_drawn_in_the_style_of_labels() raises -> None:
    var ui = UI()
    ui.set_style(label=Style(text_color=Color.RED))
    var slider = ui.add(Slider(0.5, label="Volume"))
    var field = ui.add(
        TextField(label="Name", label_style=Style(text_color=Color.BLUE))
    )
    var number = ui.add(
        NumberField(1, 0, 9, label="Lives", label_style=Style(font_size=30))
    )
    _update(ui)
    assert_equal(ui[slider]._look[].label.text_color, Color.RED)
    assert_equal(ui[field]._look[].label.text_color, Color.BLUE)
    assert_equal(ui[number]._field._look[].label.font_size, 30.0)
    assert_true(ui[number].rect.height > 40 + _ROOM)


def _label_shows(mut ui: UI, rect: Rectangle) raises -> Bool:
    """Whether a red label is drawn in the line at the top of `rect`, and
    nowhere beneath it."""
    var app = App()
    var canvas = Canvas(400, 200)
    ui.update(app, canvas)
    canvas.draw(ui)
    var in_line = False
    for down in range(Int(rect.height)):
        for across in range(80):
            var color = canvas.color_at(
                (rect.left() + Float64(across), rect.top() - Float64(down))
            )
            if color.red > 200 and color.green < 100 and color.blue < 100:
                if Float64(down) > _LINE:
                    return False
                in_line = True
    return in_line


def test_every_label_is_drawn_at_the_top_of_its_rect() raises -> None:
    var red = Style(text_color=Color.RED)
    var rect = Rectangle((0, 0), 300, 120)
    var slider = UI()
    _ = slider.add(Slider(0.5, label="Ham", label_style=red, rect=rect))
    assert_true(_label_shows(slider, rect))
    var bar = UI()
    _ = bar.add(ProgressBar(0.5, label="Ham", label_style=red, rect=rect))
    assert_true(_label_shows(bar, rect))
    var field = UI()
    _ = field.add(TextField(label="Ham", label_style=red, rect=rect))
    assert_true(_label_shows(field, rect))
    var number = UI()
    _ = number.add(NumberField(1, 0, 9, rect, label="Ham", label_style=red))
    assert_true(_label_shows(number, rect))
    var dropdown = UI()
    _ = dropdown.add(Dropdown(["A"], rect, label="Ham", label_style=red))
    assert_true(_label_shows(dropdown, rect))
    var group = UI()
    _ = group.add(ChoiceGroup(["A"], rect, label="Ham", label_style=red))
    assert_true(_label_shows(group, rect))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
