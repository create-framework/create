"""The compiled library's entry points for a `UI` tree: each refuses a `UI`
laid out differently from its own, the sign of a library built from other
source, rather than read it. A stop inside the tree's update still names the
program's line: `test_ui_stops.mojo`'s `negative-tree-slider-step` checks it.
"""
from std.reflection import call_location
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create._native import DIFFERENT_VERSION, Slot, address, entry
from create.ui.ui import _DrawUI, _UI_LAYOUT, _UpdateUI


def _update(mut ui: UI, layout: Int) raises -> Tuple[Bool, String]:
    """Call `create_ui_update` as a program compiled with `layout` would:
    whether it updated, and the error it wrote."""
    var context = Context()
    var canvas = Canvas(200, 100)
    var location = Slot(call_location())
    var error = Slot(String())
    var ok = entry[_UpdateUI, "create_ui_update"]()(
        address(ui),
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
    var ui = UI()
    _ = ui.add(Button("OK"))
    var (ok, error) = _update(ui, _UI_LAYOUT + 1)
    assert_false(ok)
    assert_equal(error, DIFFERENT_VERSION)


def test_an_update_from_the_same_layout_runs() raises -> None:
    var ui = UI()
    _ = ui.add(Button("OK"))
    var (ok, error) = _update(ui, _UI_LAYOUT)
    assert_true(ok)
    assert_equal(error, "")


def test_a_draw_from_another_layout_is_refused() raises -> None:
    var ui = UI()
    _ = ui.add(Button("OK"))
    var canvas = Canvas(200, 100)
    var draw = entry[_DrawUI, "create_ui_draw"]()
    assert_false(draw(address(ui), address(canvas), _UI_LAYOUT + 1))
    assert_true(draw(address(ui), address(canvas), _UI_LAYOUT))
    # Passed by address only, so kept alive past the calls by hand.
    _ = ui^
    _ = canvas^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
