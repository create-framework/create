"""A `UI` asks for the next frame after a widget is clicked or changes, so
an on-demand loop shows what the program does in response at once."""

from std.testing import TestSuite, assert_false, assert_true

from create import *
from _input import next_frame, point_at, press, release
from create._running import _running
from create.time._time_state import _time
from create.app._run_state import _reset_run


def test_a_click_asks_for_the_next_frame() raises -> None:
    var ui = UI()
    var button = ui.add(Button("OK", Rectangle((0, 0), 120, 40)))
    _reset_run()
    var canvas = Canvas(400, 200)
    point_at((0, 0))
    ui.update(canvas)
    assert_false(_time()[]._frame_requested, "only hovered")

    next_frame()
    press((0, 0))
    ui.update(canvas)
    assert_false(_time()[]._frame_requested, "pressed, not yet clicked")

    next_frame()
    release((0, 0))
    ui.update(canvas)
    assert_true(ui[button].just_clicked())
    assert_true(_time()[]._frame_requested, "clicked")

    next_frame()
    ui.update(canvas)
    assert_false(_time()[]._frame_requested, "nothing since")


def test_a_change_asks_for_the_next_frame() raises -> None:
    var ui = UI()
    var switch = ui.add(Switch("Dark theme", Rectangle((0, 0), 200, 40)))
    _reset_run()
    var canvas = Canvas(400, 200)
    point_at((0, 0))
    press((0, 0))
    ui.update(canvas)
    next_frame()
    release((0, 0))
    ui.update(canvas)
    assert_true(ui[switch].just_changed())
    assert_true(_time()[]._frame_requested)


def test_a_drag_asks_for_the_next_frame() raises -> None:
    var ui = UI()
    var slider = ui.add(Slider(0, 0, 100, Rectangle((0, 0), 200, 40)))
    _reset_run()
    var canvas = Canvas(400, 200)
    point_at((80, 0))
    press((80, 0))
    ui.update(canvas)
    assert_true(ui[slider].just_changed())
    assert_true(_time()[]._frame_requested)


def test_a_tree_updates_outside_a_run() raises -> None:
    var ui = UI()
    var button = ui.add(Button("OK", Rectangle((0, 0), 120, 40)))
    _reset_run()
    _running()[] = False
    var canvas = Canvas(400, 200)
    point_at((0, 0))
    press((0, 0))
    ui.update(canvas)
    next_frame()
    release((0, 0))
    ui.update(canvas)
    assert_true(ui[button].just_clicked())


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
