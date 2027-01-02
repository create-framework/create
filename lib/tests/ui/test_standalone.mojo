"""The compiled library's entry points for a widget used on its own, outside
a `UI`: each refuses a widget laid out differently from its own, the sign of
a library built from other source, rather than read it. A stop inside a
widget's update still names the program's line: `test_ui_stops.mojo`'s
`zero-slider-step` checks it."""
from std.reflection import call_location
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create._native import DIFFERENT_VERSION, Slot, address, entry, layout_of
from create.ui._standalone import (
    _DrawWidget,
    _STANDALONE_LAYOUT,
    _SettleLook,
    _UpdateWidget,
)

comptime _RECT = Rectangle((0, 0), 120, 40)


def _update(mut button: Button, layout: Int) raises -> Tuple[Bool, String]:
    """Call `create_widget_update` on `button` as a program compiled with
    `layout` would: whether it updated, and the error it wrote."""
    var app = App()
    var canvas = Canvas(200, 100)
    var location = Slot(call_location())
    var error = Slot(String())
    var ok = entry[_UpdateWidget, "create_widget_update"]()(
        Button._KIND,
        address(button),
        address(app),
        address(canvas),
        location.address(),
        layout,
        error.address(),
    )
    # Passed by address only, so kept alive past the call by hand.
    _ = location^
    _ = app^
    _ = canvas^
    return (ok, error^.take())


def test_an_update_from_another_layout_is_refused() raises -> None:
    var button = Button("OK", _RECT, enabled=False)
    var (ok, error) = _update(button, layout_of[Button](_STANDALONE_LAYOUT) + 1)
    assert_false(ok)
    assert_equal(error, DIFFERENT_VERSION)


def test_an_update_from_the_same_layout_runs() raises -> None:
    var button = Button("OK", _RECT)
    var (ok, error) = _update(button, layout_of[Button](_STANDALONE_LAYOUT))
    assert_true(ok)
    assert_equal(error, "")


def test_a_draw_from_another_layout_is_refused() raises -> None:
    var button = Button("OK", _RECT)
    var canvas = Canvas(200, 100)
    var draw = entry[_DrawWidget, "create_widget_draw"]()
    var layout = layout_of[Button](_STANDALONE_LAYOUT)
    assert_false(
        draw(Button._KIND, address(button), address(canvas), layout + 1)
    )
    assert_true(draw(Button._KIND, address(button), address(canvas), layout))
    # Passed by address only, so kept alive past the calls by hand.
    _ = button^
    _ = canvas^


def test_a_look_from_another_layout_is_refused() raises -> None:
    var button = Button("OK", _RECT)
    var settle = entry[_SettleLook, "create_widget_look"]()
    var layout = layout_of[Button](_STANDALONE_LAYOUT)
    assert_false(settle(Button._KIND, address(button), layout + 1))
    assert_true(settle(Button._KIND, address(button), layout))
    _ = button^  # passed by address only: kept alive past the calls


def test_a_widget_is_built_with_its_look() raises -> None:
    # The constructor has the library work out the look, so a widget drawn
    # before its first update is drawn in its own style.
    var button = Button("OK", style=Style(corner_radius=7))
    assert_equal(button._look[].corner_radius, 7.0)


def test_every_kind_updates_and_draws_on_its_own() raises -> None:
    # Each kind's own `update` and `draw` cross into the library with
    # its kind's number, which the library dispatches on.
    var app = App()
    var canvas = Canvas(200, 100)
    var button = Button("OK", _RECT)
    var checkbox = Checkbox("Sound", _RECT)
    var switch = Switch("Music", _RECT)
    var choices = ChoiceGroup(["Easy", "Hard"], _RECT)
    var tabs = Tabs(["One", "Two"], _RECT)
    var label = Label("Score", _RECT)
    var panel = Panel(_RECT)
    var slider = Slider(0.5, 0, 1, _RECT)
    var field = TextField(rect=_RECT)
    var number = NumberField(3, 0, 10, _RECT)
    var dropdown = Dropdown(["Red", "Blue"], _RECT)
    var progress = ProgressBar(0.5, rect=_RECT)
    button.update(app, canvas)
    checkbox.update(app, canvas)
    switch.update(app, canvas)
    choices.update(app, canvas)
    tabs.update(app, canvas)
    label.update(app, canvas)
    panel.update(app, canvas)
    slider.update(app, canvas)
    field.update(app, canvas)
    number.update(app, canvas)
    dropdown.update(app, canvas)
    progress.update(app, canvas)
    canvas.draw(button)
    canvas.draw(checkbox)
    canvas.draw(switch)
    canvas.draw(choices)
    canvas.draw(tabs)
    canvas.draw(label)
    canvas.draw(panel)
    canvas.draw(slider)
    canvas.draw(field)
    canvas.draw(number)
    canvas.draw(dropdown)
    canvas.draw(progress)
    assert_false(button.just_clicked())
    assert_equal(slider.value, 0.5)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
