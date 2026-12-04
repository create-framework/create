"""`_Pointer`, what the mouse did to a widget: a click from the mouse or
from the keyboard, and the pointer measured where the widget is drawn."""
from std.testing import TestSuite, assert_false, assert_true

from create import *
from create.ui._pointer import _Pointer
from _input import next_frame, point_at, press, release


def test_a_release_over_it_or_an_activation_is_a_click() raises -> None:
    var pointer = _Pointer()
    var context = Context()
    point_at(context, (0, 0))
    press(context, (0, 0))
    pointer.update(context.mouse, True, free=True, enabled=True)
    assert_false(pointer.clicked())
    next_frame(context)
    release(context, (0, 0))
    pointer.update(context.mouse, True, free=True, enabled=True)
    assert_true(pointer.clicked())
    next_frame(context)
    pointer.update(
        context.mouse, False, free=True, enabled=True, activated=True
    )
    assert_true(pointer.clicked())
    assert_false(pointer.released)  # not the mouse's click
    next_frame(context)
    pointer.update(context.mouse, False, free=True, enabled=True)
    assert_false(pointer.clicked())


def test_a_disabled_widget_ignores_an_activation() raises -> None:
    var pointer = _Pointer()
    var context = Context()
    pointer.update(
        context.mouse, False, free=True, enabled=False, activated=True
    )
    assert_false(pointer.clicked())


def test_update_over_measures_the_pointer_where_it_is_drawn() raises -> None:
    var pointer = _Pointer()
    var context = Context()
    var canvas = Canvas(400, 200)
    var shape = Rectangle((0, 0), 40, 40)
    point_at(context, (100, 0))
    pointer.update_over(shape, context, canvas, free=True, enabled=True)
    assert_false(pointer.hovered)
    with canvas.transform():
        canvas.translate(Vector(100, 0))
        pointer.update_over(shape, context, canvas, free=True, enabled=True)
    assert_true(pointer.hovered)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
