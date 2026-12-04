"""`UI._tree_fault`, the check behind the tree's `debug_assert`: a tree built
and changed through the API agrees with itself, and each kind of broken link,
made by hand, is found and named."""
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *


def _tree() -> UI:
    """A column holding a row, which holds a button, and a label at the top
    level: nodes 0 to 3."""
    var ui = UI()
    var column = ui.add(Column())
    var row = ui.add(Row(), column)
    _ = ui.add(Button("Go"), row)
    _ = ui.add(Label("Hi"))
    return ui^


def _fault(ui: UI) raises -> String:
    var fault = ui._tree_fault()
    assert_true(Bool(fault), "the broken link went unnoticed")
    return fault.value()


def test_a_tree_built_and_changed_agrees() raises -> None:
    var ui = _tree()
    assert_false(Bool(ui._tree_fault()))
    var column = ui.add(Column())
    _ = ui.add(Button("Stop"), column)
    ui.remove(column)
    assert_false(Bool(ui._tree_fault()))
    _ = ui.add(Label("Again"))  # takes a free place
    assert_false(Bool(ui._tree_fault()))


def test_a_child_that_names_another_parent() raises -> None:
    var ui = _tree()
    ui._nodes[2].parent = 0
    assert_equal(
        _fault(ui),
        (
            "node 1 lists node 2 among its children, but node 2 doesn't name"
            " it as its parent"
        ),
    )


def test_a_child_listed_twice() raises -> None:
    var ui = _tree()
    ui._nodes[1].children.append(2)
    assert_equal(_fault(ui), "node 2 is reached twice from the roots")


def test_a_cycle_cut_off_from_the_roots() raises -> None:
    var ui = _tree()
    _ = ui._nodes[0].children.pop()
    ui._nodes[1].parent = 2
    ui._nodes[2].children.append(1)
    assert_equal(
        _fault(ui), "node 1 is in use but can't be reached from the roots"
    )


def test_a_root_listed_twice() raises -> None:
    var ui = _tree()
    ui._roots.append(3)
    assert_equal(_fault(ui), "node 3 is reached twice from the roots")


def test_a_root_with_a_parent() raises -> None:
    var ui = _tree()
    ui._roots.append(2)
    assert_equal(
        _fault(ui),
        "node 2 is listed among the roots, but names node 1 as its parent",
    )


def test_a_removed_node_still_linked() raises -> None:
    var ui = _tree()
    ui._nodes[3].removed = True
    ui._nodes[3].parent = 0
    ui._free.append(3)
    assert_equal(_fault(ui), "removed node 3 is still linked to the tree")


def test_a_removed_node_not_free() raises -> None:
    var ui = _tree()
    _ = ui._roots.pop()
    ui._nodes[3].removed = True
    assert_equal(
        _fault(ui),
        "removed node 3 is listed 0 times among the free places, not once",
    )


def test_a_node_in_use_listed_as_free() raises -> None:
    var ui = _tree()
    ui._free.append(3)
    assert_equal(
        _fault(ui), "node 3 is in use but listed among the free places"
    )


def test_a_removed_root() raises -> None:
    var ui = _tree()
    ui._nodes[3].removed = True
    ui._free.append(3)
    assert_equal(_fault(ui), "removed node 3 is listed among the roots")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
