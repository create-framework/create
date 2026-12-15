"""Tooltips: shown after the pointer rests on a widget, hidden by a press,
shown for focus from the keyboard, and drawn over everything."""
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from _input import next_frame, point_at, press, release

comptime _BUTTON = Rectangle((0, 0), 120, 40)


def _frame(mut ui: UI, mut context: Context, time: Float64) raises:
    """A frame at `time` seconds by the real clock."""
    next_frame(context)
    context.time.real_elapsed = time
    var canvas = Canvas(400, 300)
    ui.update(context, canvas)


def test_it_shows_once_the_pointer_has_rested_a_moment() raises -> None:
    var ui = UI()
    var play = ui.add(Button("Play", _BUTTON))
    ui.set_tooltip(play, String("Start a new game"))
    var context = Context()
    point_at(context, (0, 0))
    _frame(ui, context, 0.0)
    assert_false(Bool(ui._tip))
    _frame(ui, context, 0.4)
    assert_false(Bool(ui._tip))
    _frame(ui, context, 0.6)
    assert_true(Bool(ui._tip))
    assert_equal(ui._tip.value().text, "Start a new game")
    point_at(context, (180, 140))  # away
    _frame(ui, context, 0.7)
    assert_false(Bool(ui._tip))


def test_a_waiting_tooltip_asks_for_a_frame_when_it_is_due() raises -> None:
    var ui = UI()
    var play = ui.add(Button("Play", _BUTTON))
    ui.set_tooltip(play, String("Start a new game"))
    var context = Context()
    point_at(context, (0, 0))
    _frame(ui, context, 0.1)
    assert_equal(context.time._frame_wanted_at.value(), 0.6)
    _frame(ui, context, 0.7)  # shown: nothing more to wait for
    assert_false(Bool(context.time._frame_wanted_at))
    point_at(context, (180, 140))  # on nothing
    _frame(ui, context, 0.8)
    assert_false(Bool(context.time._frame_wanted_at))


def test_a_press_hides_it_until_the_pointer_leaves() raises -> None:
    var ui = UI()
    var play = ui.add(Button("Play", _BUTTON))
    ui.set_tooltip(play, String("Start a new game"))
    var context = Context()
    point_at(context, (0, 0))
    _frame(ui, context, 0.0)
    _frame(ui, context, 0.6)
    assert_true(Bool(ui._tip))
    var canvas = Canvas(400, 300)
    next_frame(context)
    press(context, (0, 0))
    ui.update(context, canvas)
    next_frame(context)
    release(context, (0, 0))
    ui.update(context, canvas)
    _frame(ui, context, 2.0)
    assert_false(Bool(ui._tip))  # still on it, but hidden
    point_at(context, (180, 140))
    _frame(ui, context, 2.1)
    point_at(context, (0, 0))
    _frame(ui, context, 2.2)
    _frame(ui, context, 2.8)
    assert_true(Bool(ui._tip))  # back after resting again


def test_it_shows_at_once_for_focus_from_the_keyboard() raises -> None:
    var ui = UI()
    var play = ui.add(Button("Play", _BUTTON))
    ui.set_tooltip(play, String("Start a new game"))
    ui.focus(play)
    var context = Context()
    point_at(context, (180, 140))
    _frame(ui, context, 0.0)
    assert_true(Bool(ui._tip))


def test_none_takes_it_away() raises -> None:
    var ui = UI()
    var play = ui.add(Button("Play", _BUTTON))
    ui.set_tooltip(play, String("Start a new game"))
    ui.set_tooltip(play, None)
    assert_false(Bool(ui.tooltip(play)))
    ui.focus(play)
    var context = Context()
    _frame(ui, context, 0.0)
    assert_false(Bool(ui._tip))


def test_it_is_drawn_over_everything_outside_a_scroll_area() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 60)))
    var column = ui.add(Column(), window)
    var play = ui.add(Button("Play"), column)
    ui.set_tooltip(play, String("Start a new game"))
    ui.focus(play)
    var context = Context()
    point_at(context, (180, 140))
    next_frame(context)
    var canvas = Canvas(400, 300, antialiasing=Antialiasing.OFF)
    canvas.background(Color.WHITE)
    ui.update(context, canvas)
    canvas.draw(ui)
    var tip = ui._tip.value().rect
    assert_true(tip.bottom() < -34)  # past the window, which ends 30 down
    var fill = ui.color_scheme().on_surface
    assert_equal(canvas.color_at((tip.left() + 2, tip.bottom() + 2)), fill)


def test_a_label_and_a_progress_bar_show_theirs() raises -> None:
    # Neither takes the pointer, but each still shows its tooltip.
    var ui = UI()
    var label = ui.add(Label("Volume", Rectangle((0, 60), 120, 30)))
    var bar = ui.add(ProgressBar(0.5, Rectangle((0, -60), 120, 20)))
    ui.set_tooltip(label, String("Label: names what is beside it"))
    ui.set_tooltip(bar, String("Progress bar: a value the program sets"))
    var context = Context()
    point_at(context, (0, 60))
    _frame(ui, context, 0.0)
    _frame(ui, context, 0.6)
    assert_true(Bool(ui._tip))
    assert_equal(ui._tip.value().text, "Label: names what is beside it")
    point_at(context, (0, -60))
    _frame(ui, context, 0.7)
    _frame(ui, context, 1.3)
    assert_true(Bool(ui._tip))
    assert_equal(ui._tip.value().text, "Progress bar: a value the program sets")


def test_a_label_over_a_button_shows_its_own_and_lets_clicks_through() raises -> (
    None
):
    # The label is drawn last, so its tooltip shows; the button beneath it
    # still takes the click.
    var ui = UI()
    var play = ui.add(Button("", _BUTTON))
    var label = ui.add(Label("Play", _BUTTON))
    ui.set_tooltip(play, String("Button"))
    ui.set_tooltip(label, String("Label"))
    var context = Context()
    point_at(context, (0, 0))
    _frame(ui, context, 0.0)
    _frame(ui, context, 0.6)
    assert_equal(ui._tip.value().text, "Label")
    assert_true(ui[play].is_hovered())


def test_a_label_without_one_over_a_button_shows_the_buttons() raises -> None:
    # The label is drawn last but has no tooltip of its own, so the one of
    # the button beneath it, which takes the pointer, shows.
    var ui = UI()
    var panel = ui.add(Panel(Rectangle((0, 0), 300, 200)))
    var play = ui.add(Button("", _BUTTON), panel)
    _ = ui.add(Label("Play", _BUTTON), panel)
    ui.set_tooltip(panel, String("Panel"))
    ui.set_tooltip(play, String("Button"))
    var context = Context()
    point_at(context, (0, 0))
    _frame(ui, context, 0.0)
    _frame(ui, context, 0.6)
    assert_true(Bool(ui._tip))
    assert_equal(ui._tip.value().text, "Button")


def test_a_label_without_one_shows_its_columns() raises -> None:
    var ui = UI()
    var column = ui.add(Column(rect=Rectangle((0, 0), 200, 100)))
    _ = ui.add(Label("Volume"), column)
    ui.set_tooltip(column, String("Column"))
    var context = Context()
    point_at(context, (0, 38))  # on the label, at the column's top
    _frame(ui, context, 0.0)
    _frame(ui, context, 0.6)
    assert_true(Bool(ui._tip))
    assert_equal(ui._tip.value().text, "Column")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
