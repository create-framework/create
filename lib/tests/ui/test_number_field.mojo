"""`NumberField`: typing a number, stepping it with the buttons, the arrows,
and a gamepad, and keeping it within its range."""
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create.ui.number_field import _places
from _input import (
    connect_pad,
    next_frame,
    point_at,
    press,
    press_key,
    press_pad,
    release,
)

comptime _RECT = Rectangle((0, 0), 216, 40)
"""Its text from 108 left of the centre to 12 right of it, then the −
button centred 40 right of it and the + button 88 right of it."""
comptime _FIELD = Point(-50, 0)
comptime _MINUS = Point(40, 0)
comptime _PLUS = Point(88, 0)


struct _Driver:
    """A number field on its own, and the input that drives it."""

    var field: NumberField
    var app: App

    def __init__(out self, var field: NumberField):
        self.field = field^
        self.app = App()
        point_at(self.app, (300, 300))

    def frame(mut self) raises:
        var canvas = Canvas(400, 300)
        self.field.update(self.app, canvas)

    def click(mut self, at: Point) raises:
        next_frame(self.app)
        point_at(self.app, at)
        press(self.app, at)
        self.frame()
        next_frame(self.app)
        release(self.app, at)
        self.frame()

    def type(mut self, text: String) raises:
        next_frame(self.app)
        self.app.input._type_text(text)
        self.frame()

    def key(mut self, key: Key) raises:
        next_frame(self.app)
        press_key(self.app, key)
        self.frame()
        self.app.input._key_up(key)


def test_a_typed_number_counts_on_enter() raises -> None:
    var driver = _Driver(NumberField(2, 1, 8, _RECT))
    driver.click(_FIELD)
    driver.key(Key.BACKSPACE)
    driver.type("5")
    assert_equal(driver.field.value, 2.0)  # not until Enter
    driver.key(Key.ENTER)
    assert_equal(driver.field.value, 5.0)
    assert_true(driver.field.just_changed())


def test_text_that_isnt_a_number_puts_the_value_back() raises -> None:
    var driver = _Driver(NumberField(2, 1, 8, _RECT))
    driver.click(_FIELD)
    driver.key(Key.BACKSPACE)
    driver.type("lots")
    driver.key(Key.ENTER)
    assert_equal(driver.field.value, 2.0)
    assert_false(driver.field.just_changed())


def test_a_typed_number_is_kept_in_range_and_rounded() raises -> None:
    var driver = _Driver(NumberField(0.5, 0, 1, _RECT, decimals=1))
    driver.click(_FIELD)
    for _ in range(3):
        driver.key(Key.BACKSPACE)
    driver.type("7")
    driver.key(Key.ENTER)
    assert_equal(driver.field.value, 1.0)  # kept to the maximum
    for _ in range(3):
        driver.key(Key.BACKSPACE)
    driver.type("0.26")
    driver.key(Key.ENTER)
    assert_equal(driver.field.value, 0.3)  # rounded to one place


def test_leaving_the_field_takes_what_was_typed() raises -> None:
    var driver = _Driver(NumberField(2, 1, 8, _RECT))
    driver.click(_FIELD)
    driver.key(Key.BACKSPACE)
    driver.type("6")
    driver.click((180, 140))  # somewhere else
    assert_equal(driver.field.value, 6.0)


def test_the_buttons_step_it_and_stop_at_the_ends() raises -> None:
    var driver = _Driver(NumberField(7, 1, 8, _RECT))
    driver.click(_PLUS)
    assert_equal(driver.field.value, 8.0)
    assert_true(driver.field.just_changed())
    driver.click(_PLUS)
    assert_equal(driver.field.value, 8.0)
    driver.click(_MINUS)
    assert_equal(driver.field.value, 7.0)


def test_the_arrows_and_a_gamepad_step_it_in_a_ui() raises -> None:
    var ui = UI()
    var players = ui.add(NumberField(2, 1, 8, _RECT))
    ui.focus(players)
    var app = App()
    point_at(app, (300, 300))
    connect_pad(app)
    var canvas = Canvas(400, 300)
    next_frame(app)
    press_key(app, Key.UP)
    ui.update(app, canvas)
    app.input._key_up(Key.UP)
    assert_equal(ui[players].value, 3.0)
    assert_true(ui.is_focused(players))  # the arrow didn't move focus
    next_frame(app)
    press_pad(app, Gamepad.DPAD_LEFT)
    ui.update(app, canvas)
    assert_equal(ui[players].value, 2.0)
    assert_true(ui.is_focused(players))


def test_a_disabled_field_ignores_its_buttons() raises -> None:
    var driver = _Driver(NumberField(2, 1, 8, _RECT, enabled=False))
    driver.click(_PLUS)
    assert_equal(driver.field.value, 2.0)
    assert_false(driver.field._plus.enabled and driver.field._plus.is_hovered())


def test_a_value_set_by_the_program_is_shown_but_no_change() raises -> None:
    var driver = _Driver(NumberField(2, 1, 8, _RECT, decimals=2))
    driver.field.value = 4.5
    driver.frame()
    assert_equal(driver.field._field.text(), "4.50")
    assert_false(driver.field.just_changed())


def test_leaving_an_untouched_field_keeps_the_programs_value() raises -> None:
    var driver = _Driver(NumberField(2, 1, 8, _RECT))
    driver.click(_FIELD)
    driver.field.value = 5
    driver.frame()
    driver.click((180, 140))  # somewhere else
    assert_equal(driver.field.value, 5.0)
    assert_equal(driver.field._field.text(), "5")
    assert_false(driver.field.just_changed())


def test_typing_the_shown_number_again_wins_over_the_programs() raises -> None:
    # The field still shows the 2 it had when the program sets 5.
    var driver = _Driver(NumberField(2, 1, 8, _RECT))
    driver.click(_FIELD)
    driver.field.value = 5
    driver.key(Key.BACKSPACE)
    driver.type("2")
    driver.key(Key.ENTER)
    assert_equal(driver.field.value, 2.0)
    # Typed over the selected text, so the text never changes.
    driver.field.value = 5
    driver.field._field.select_all()
    driver.type("2")
    driver.key(Key.ENTER)
    assert_equal(driver.field.value, 2.0)


def test_a_key_that_edits_nothing_keeps_the_programs_value() raises -> None:
    var driver = _Driver(NumberField(2, 1, 8, _RECT))
    driver.click(_FIELD)
    driver.field.value = 5
    driver.key(Key.END)
    driver.key(Key.DELETE)  # nothing after the caret to delete
    driver.key(Key.ENTER)
    assert_equal(driver.field.value, 5.0)


def test_typing_that_isnt_finite_puts_the_value_back() raises -> None:
    for text in ["nan", "inf", "-inf"]:
        var driver = _Driver(NumberField(2, 1, 8, _RECT))
        driver.click(_FIELD)
        driver.key(Key.BACKSPACE)
        driver.type(text)
        driver.key(Key.ENTER)
        assert_equal(driver.field.value, 2.0)
        assert_equal(driver.field._field.text(), "2")


def test_a_step_counts_from_what_was_typed() raises -> None:
    # In a `UI`, a click on a button keeps focus on the field.
    var ui = UI()
    var field = ui.add(NumberField(5, 0, 100, _RECT))
    var app = App()
    var canvas = Canvas(400, 300)
    for at in [_FIELD, _PLUS]:
        next_frame(app)
        point_at(app, at)
        press(app, at)
        ui.update(app, canvas)
        next_frame(app)
        release(app, at)
        ui.update(app, canvas)
        if at == _FIELD:
            ui[field]._field.select_all()
            next_frame(app)
            app.input._type_text("50")
            ui.update(app, canvas)
    assert_equal(ui[field].value, 51.0)
    assert_equal(ui[field]._field.text(), "51")


def test_an_arrow_steps_from_what_was_typed() raises -> None:
    var driver = _Driver(NumberField(5, 0, 100, _RECT))
    driver.click(_FIELD)
    driver.type("0")
    driver.key(Key.UP)
    assert_equal(driver.field.value, 51.0)


def test_an_arrow_onto_it_doesnt_step_it() raises -> None:
    var ui = UI()
    var above = ui.add(Button("OK", Rectangle((0, 80), 216, 40)))
    var field = ui.add(NumberField(5, 0, 100, _RECT))
    var app = App()
    point_at(app, (300, 300))
    var canvas = Canvas(400, 300)
    ui.focus(above)
    for expected in [5.0, 4.0]:  # the first arrives, the second steps
        next_frame(app)
        press_key(app, Key.DOWN)
        ui.update(app, canvas)
        app.input._key_up(Key.DOWN)
        assert_true(ui.is_focused(field))
        assert_equal(ui[field].value, expected)


def test_a_gamepad_goes_past_it_in_a_column() raises -> None:
    var ui = UI()
    var column = ui.add(Column())
    var above = ui.add(Button("Above"), column)
    var field = ui.add(NumberField(5, 0, 100), column)
    var below = ui.add(Button("Below"), column)
    var app = App()
    point_at(app, (300, 300))
    connect_pad(app)
    var canvas = Canvas(400, 300)
    ui.focus(above)
    for _ in range(2):
        next_frame(app)
        press_pad(app, Gamepad.DPAD_DOWN)
        ui.update(app, canvas)
    assert_true(ui.is_focused(below))
    assert_equal(ui[field].value, 5.0)


def test_a_key_bound_to_step_it_isnt_typed() raises -> None:
    var driver = _Driver(NumberField(5, 0, 100, _RECT))
    driver.app.input.bind(Action.UI_UP, Key.NUMPAD_EIGHT)
    driver.app.input.bind(Action.UI_DOWN, Key.S)
    driver.click(_FIELD)
    next_frame(driver.app)
    press_key(driver.app, Key.NUMPAD_EIGHT)
    driver.app.input._type_text("8")
    driver.frame()
    assert_equal(driver.field.value, 6.0)
    driver.app.input._key_up(Key.NUMPAD_EIGHT)
    # what other keys typed before it, in the same frame too, still counts
    driver.field._field.select_all()
    driver.type("5")
    next_frame(driver.app)
    press_key(driver.app, Key.ZERO)
    driver.app.input._type_text("0")
    press_key(driver.app, Key.S)
    driver.app.input._type_text("s")
    driver.frame()
    assert_equal(driver.field.value, 49.0)
    assert_equal(driver.field._field.text(), "49")


def test_typing_and_steps_in_one_frame_apply_in_order() raises -> None:
    var driver = _Driver(NumberField(5, 0, 100, _RECT))
    driver.click(_FIELD)
    next_frame(driver.app)
    press_key(driver.app, Key.UP)
    press_key(driver.app, Key.SEVEN)
    driver.app.input._type_text("7")
    driver.frame()
    # the 5 steps to 6, and the 7 is typed after it
    assert_equal(driver.field.value, 6.0)
    assert_equal(driver.field._field.text(), "67")
    driver.app.input._key_up(Key.UP)
    driver.app.input._key_up(Key.SEVEN)
    next_frame(driver.app)
    press_key(driver.app, Key.DOWN)
    press_key(driver.app, Key.BACKSPACE)
    press_key(driver.app, Key.ENTER)
    driver.frame()
    # 67 steps to 66, loses its last digit, and Enter takes the 6
    assert_equal(driver.field.value, 6.0)
    assert_equal(driver.field._field.text(), "6")


def test_the_caret_is_measured_after_a_step() raises -> None:
    var driver = _Driver(NumberField(9, 0, 100, _RECT))
    driver.click(_FIELD)
    driver.key(Key.UP)
    var after_step = driver.field._field._caret_x
    next_frame(driver.app)
    driver.frame()
    assert_equal(driver.field._field.text(), "10")
    assert_equal(after_step, driver.field._field._caret_x)


def test_a_mouse_button_bound_to_step_it_steps_it() raises -> None:
    var driver = _Driver(NumberField(5, 0, 100, _RECT))
    driver.app.input.bind(Action.UI_UP, Mouse.RIGHT)
    driver.click(_FIELD)
    next_frame(driver.app)
    driver.app.input._mouse_button_down(Mouse.RIGHT, _FIELD)
    driver.frame()
    assert_equal(driver.field.value, 6.0)


def test_a_fractional_step_moves_it_and_shows_its_places() raises -> None:
    var driver = _Driver(NumberField(0.5, 0, 1, _RECT, step=0.25))
    assert_equal(driver.field._field.text(), "0.50")
    driver.click(_PLUS)
    assert_equal(driver.field.value, 0.75)
    assert_equal(driver.field._field.text(), "0.75")
    driver.click(_MINUS)
    driver.click(_MINUS)
    assert_equal(driver.field.value, 0.25)


def test_a_tenth_step_gathers_no_error() raises -> None:
    var driver = _Driver(NumberField(0, 0, 1, _RECT, step=0.1))
    for _ in range(3):
        driver.click(_PLUS)
    assert_equal(driver.field.value, 0.3)


def test_decimals_win_over_the_places_of_the_step() raises -> None:
    var driver = _Driver(NumberField(1, 0, 9, _RECT, step=0.5, decimals=2))
    driver.click(_PLUS)
    assert_equal(driver.field._field.text(), "1.50")


def test_the_places_of_a_step() raises -> None:
    assert_equal(_places(1, None), 0)
    assert_equal(_places(20, None), 0)
    assert_equal(_places(0.5, None), 1)
    assert_equal(_places(0.01, None), 2)
    assert_equal(_places(2.125, None), 3)
    assert_equal(_places(1e-9, None), 9)
    assert_equal(_places(0.5, 0), 0)


def test_a_range_given_either_way_round_is_the_same() raises -> None:
    var driver = _Driver(NumberField(7, 8, 1, _RECT))
    driver.click(_PLUS)
    driver.click(_PLUS)
    assert_equal(driver.field.value, 8.0)
    driver.field.minimum = 6  # either end can change later too
    driver.field.maximum = 3
    driver.click(_PLUS)
    assert_equal(driver.field.value, 6.0)


def test_an_infinite_range_has_no_limit() raises -> None:
    var endless = Float64(1) / Float64(0)
    var driver = _Driver(NumberField(0, -endless, endless, _RECT, step=1000))
    driver.click(_MINUS)
    assert_equal(driver.field.value, -1000.0)


def test_focus_from_the_program_lets_typing_in() raises -> None:
    var driver = _Driver(NumberField(2, 1, 8, _RECT))
    driver.field.focus()
    assert_true(driver.field.is_focused())
    driver.key(Key.BACKSPACE)
    driver.type("6")
    driver.field.clear_focus()
    next_frame(driver.app)
    driver.frame()
    assert_false(driver.field.is_focused())
    assert_equal(driver.field.value, 6.0)  # taken as focus left
    driver.field.enabled = False
    driver.field.focus()
    assert_false(driver.field.is_focused())


def test_focus_on_it_in_a_ui_is_the_trees() raises -> None:
    var ui = UI()
    var players = ui.add(NumberField(2, 1, 8, _RECT))
    var app = App()
    var canvas = Canvas(400, 300)
    ui.update(app, canvas)
    ui[players].focus()
    next_frame(app)
    ui.update(app, canvas)
    assert_true(ui.is_focused(players))
    ui[players].clear_focus()
    next_frame(app)
    ui.update(app, canvas)
    assert_false(ui.is_focused(players))


def test_its_placeholder_shows_once_its_number_is_deleted() raises -> None:
    var driver = _Driver(NumberField(2, 1, 8, _RECT, placeholder="1 to 8"))
    driver.click(_FIELD)
    driver.key(Key.BACKSPACE)
    assert_equal(driver.field._field.text(), "")
    assert_equal(driver.field._field.placeholder, "1 to 8")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
