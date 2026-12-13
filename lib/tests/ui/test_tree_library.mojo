"""The compiled library's entry points for a `UI` tree: each refuses a `UI`
laid out differently from its own, the sign of a library built from other
source, rather than read it. A stop inside the tree's update still names the
program's line: `test_ui_stops.mojo`'s `negative-tree-slider-step` checks it.
"""
from std.reflection import call_location
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    entry,
    hand_over,
    take,
)
from create.ui._layout import _Placement
from create.ui._node import _kind_of
from create.ui.ui import (
    _AddNode,
    _DrawUI,
    _RemoveNode,
    _UI_LAYOUT,
    _UpdateUI,
)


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


def test_an_add_from_another_layout_is_refused() raises -> None:
    var ui = UI()
    var placement = _Placement()
    var widget = hand_over(Button("OK"))
    var index = entry[_AddNode, "create_ui_add_node"]()(
        address(ui),
        _kind_of[Button](),
        widget,
        -1,
        address(placement),
        _UI_LAYOUT + 1,
    )
    assert_equal(index, -1)
    # Refused, the library took nothing: the widget is still there to take.
    assert_equal(take[Button](widget).text, "OK")
    _ = placement^
    _ = ui^


def test_a_remove_from_another_layout_is_refused() raises -> None:
    var ui = UI()
    var ok = ui.add(Button("OK"))
    var remove = entry[_RemoveNode, "create_ui_remove"]()
    assert_false(remove(address(ui), ok._index, _UI_LAYOUT + 1))
    assert_equal(ui[ok].text, "OK")
    assert_true(remove(address(ui), ok._index, _UI_LAYOUT))
    _ = ui^


def test_a_tree_of_every_kind_is_built_removed_and_dropped() raises -> None:
    # Each kind of widget crosses into the library on `ui.add`, is dropped
    # there on `ui.remove`, and the rest go when the `UI` is dropped. With
    # assertions on, as the tests build, every removal checks the tree.
    for _ in range(3):
        var ui = UI()
        var panel = ui.add(Panel(Rectangle((0, 0), 300, 300)))
        var column = ui.add(Column(), panel)
        var button = ui.add(Button("Play"), column)
        _ = ui.add(TextField("Name"), column)
        _ = ui.add(Dropdown(["a", "b"]), column)
        var row = ui.add(Row(), column)
        _ = ui.add(Slider(0.5, 0, 1), row)
        _ = ui.add(Space(), row)
        ui.remove(button)
        # The place the button left is used again, by a newer generation.
        var again = ui.add(Button("Again"), column)
        assert_equal(again._index, button._index)
        assert_equal(again._generation, 1)
        assert_equal(ui[again].text, "Again")
        ui.remove(row)
        _ = ui^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
