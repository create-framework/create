"""The compiled library's entry points for a widget used on its own, outside
a `UI`: each refuses a widget laid out differently from its own, the sign of
a library built from other source, rather than read it. A stop inside a
widget's update still names the program's line: `test_ui_stops.mojo`'s
`zero-slider-step` checks it."""
from std.reflection import call_location
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create._native import DIFFERENT_VERSION, Slot, address, entry, layout_of
from create.ui._standalone import _STANDALONE_LAYOUT, _UpdateWidget


def _update(mut button: Button, layout: Int) raises -> Tuple[Bool, String]:
    """Call `create_widget_update` on `button` as a program compiled with
    `layout` would: whether it updated, and the error it wrote."""
    var context = Context()
    var canvas = Canvas(200, 100)
    var location = Slot(call_location())
    var error = Slot(String())
    var ok = entry[_UpdateWidget, "create_widget_update"]()(
        Button._KIND,
        address(button),
        address(context),
        address(canvas),
        location.address(),
        layout,
        error.address(),
    )
    # Passed by address only, so kept alive past the call by hand.
    _ = location^
    _ = context^
    _ = canvas^
    return (ok, error^.take())


def test_an_update_from_another_layout_is_refused() raises -> None:
    var button = Button("OK", enabled=False)
    var (ok, error) = _update(button, layout_of[Button](_STANDALONE_LAYOUT) + 1)
    assert_false(ok)
    assert_equal(error, DIFFERENT_VERSION)


def test_an_update_from_the_same_layout_runs() raises -> None:
    var button = Button("OK")
    var (ok, error) = _update(button, layout_of[Button](_STANDALONE_LAYOUT))
    assert_true(ok)
    assert_equal(error, "")


def test_every_kind_updates_on_its_own() raises -> None:
    # Each kind's own `update` crosses into the library with its kind's
    # number, which the library dispatches on.
    var context = Context()
    var canvas = Canvas(200, 100)
    var button = Button("OK")
    var checkbox = Checkbox("Sound")
    var switch = Switch("Music")
    var choices = ChoiceGroup(["Easy", "Hard"])
    var tabs = Tabs(["One", "Two"])
    var label = Label("Score")
    var panel = Panel()
    var slider = Slider(0.5, 0, 1)
    var field = TextField()
    var number = NumberField(3, 0, 10)
    var dropdown = Dropdown(["Red", "Blue"])
    var progress = ProgressBar(0.5)
    button.update(context, canvas)
    checkbox.update(context, canvas)
    switch.update(context, canvas)
    choices.update(context, canvas)
    tabs.update(context, canvas)
    label.update(context, canvas)
    panel.update(context, canvas)
    slider.update(context, canvas)
    field.update(context, canvas)
    number.update(context, canvas)
    dropdown.update(context, canvas)
    progress.update(context, canvas)
    assert_false(button.just_released())
    assert_equal(slider.value, 0.5)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
