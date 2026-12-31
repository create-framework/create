"""A `UI` asks for the next frame after a widget is clicked or changes, so
an on-demand loop shows what the program does in response at once."""

from std.testing import TestSuite, assert_false, assert_true

from create import *
from _input import next_frame, point_at, press, release


def test_a_click_asks_for_the_next_frame() raises -> None:
    var ui = UI()
    var button = ui.add(Button("OK", Rectangle((0, 0), 120, 40)))
    var app = App()
    var canvas = Canvas(400, 200)
    point_at(app, (0, 0))
    ui.update(app, canvas)
    assert_false(app.time._frame_requested, "only hovered")

    next_frame(app)
    press(app, (0, 0))
    ui.update(app, canvas)
    assert_false(app.time._frame_requested, "pressed, not yet clicked")

    next_frame(app)
    release(app, (0, 0))
    ui.update(app, canvas)
    assert_true(ui[button].just_clicked())
    assert_true(app.time._frame_requested, "clicked")

    next_frame(app)
    ui.update(app, canvas)
    assert_false(app.time._frame_requested, "nothing since")


def test_a_change_asks_for_the_next_frame() raises -> None:
    var ui = UI()
    var switch = ui.add(Switch("Dark theme", Rectangle((0, 0), 200, 40)))
    var app = App()
    var canvas = Canvas(400, 200)
    point_at(app, (0, 0))
    press(app, (0, 0))
    ui.update(app, canvas)
    next_frame(app)
    release(app, (0, 0))
    ui.update(app, canvas)
    assert_true(ui[switch].just_changed())
    assert_true(app.time._frame_requested)


def test_a_drag_asks_for_the_next_frame() raises -> None:
    var ui = UI()
    var slider = ui.add(Slider(0, 0, 100, Rectangle((0, 0), 200, 40)))
    var app = App()
    var canvas = Canvas(400, 200)
    point_at(app, (80, 0))
    press(app, (80, 0))
    ui.update(app, canvas)
    assert_true(ui[slider].just_changed())
    assert_true(app.time._frame_requested)


def test_a_widget_shown_after_update_asks_from_any_canvas() raises -> None:
    var ui = UI()
    var button = ui.add(Button("OK", Rectangle((0, 0), 120, 40)))
    ui.hide(button)
    var app = App()
    app.time.set_frame_mode(FrameMode.ON_DEMAND)
    var canvas = Canvas(400, 200)
    var offscreen = Canvas(400, 200)
    next_frame(app)
    ui.update(app, canvas)
    ui.show(button)
    assert_true(Bool(app.time._wake_time(False)), "nothing drawn yet")
    offscreen.draw(ui)
    assert_false(
        Bool(app.time._wake_time(False)), "runs the next frame at once"
    )

    next_frame(app)
    ui.update(app, canvas)
    offscreen.draw(ui)
    assert_true(Bool(app.time._wake_time(False)), "laid out")


def test_a_ui_drawn_without_update_lets_the_loop_wait() raises -> None:
    var ui = UI()
    var button = ui.add(Button("OK", Rectangle((0, 0), 120, 40)))
    ui.hide(button)
    var app = App()
    app.time.set_frame_mode(FrameMode.ON_DEMAND)
    var canvas = Canvas(400, 200)
    canvas.draw(ui)  # never updated
    assert_true(Bool(app.time._wake_time(False)))
    next_frame(app)
    ui.update(app, canvas)
    next_frame(app)
    ui.show(button)
    canvas.draw(ui)  # updated in the last frame, not in this one
    assert_true(Bool(app.time._wake_time(False)))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
