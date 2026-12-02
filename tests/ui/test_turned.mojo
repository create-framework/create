"""Widgets given a turned `rect`: drawn, hit and ringed in the rect's own
frame, text included, as if the whole widget were turned about its centre."""
from std.testing import TestSuite, assert_equal, assert_true

from create import *
from _input import next_frame, point_at, press, release

# A quarter turn: the 200 x 40 bar stands upright, 40 wide and 200 tall, its
# upright left end at the bottom.
comptime _UP = Rectangle((0, 0), 200, 40, rotation=PI / 2)


def _canvas() raises -> Canvas:
    """A white canvas, so a pixel nothing is drawn on reads as light."""
    var canvas = Canvas(300, 300, antialiasing=Antialiasing.OFF)
    canvas.background(Color.WHITE)
    return canvas^


def _away() -> Context:
    """A context with the pointer away from every widget."""
    var context = Context()
    point_at(context, (500, 500))
    return context^


def _inked(
    mut canvas: Canvas, start: Point, step: Vector, count: Int
) raises -> Int:
    """How many of `count` points from `start`, `step` apart, are dark."""
    var dark = 0
    for i in range(count):
        if canvas.color_at(start + step * Float64(i)).luminance() < 0.5:
            dark += 1
    return dark


# Button


def test_a_turned_button_is_drawn_along_its_turned_length() raises -> None:
    var context = _away()
    var canvas = _canvas()
    var button = Button("Up", _UP, style=Style(fill=Color.RED))
    button.update(context, canvas)
    canvas.draw(button)
    assert_equal(canvas.color_at((0, 90)), Color.RED)
    assert_equal(canvas.color_at((0, -90)), Color.RED)
    assert_equal(canvas.color_at((90, 0)), Color.WHITE)  # past its side


def test_a_turned_buttons_text_turns_with_it() raises -> None:
    var context = _away()
    var canvas = _canvas()
    var button = Button(
        "WWWWWWWW", _UP, style=Style(fill=Color.WHITE, text_color=Color.BLACK)
    )
    button.update(context, canvas)
    canvas.draw(button)
    # The text runs up the bar's middle, and not out across its sides, where
    # the upright text would reach.
    assert_true(_inked(canvas, Point(0, -60), Vector(0, 1), 121) > 20)
    assert_equal(_inked(canvas, Point(21, 0), Vector(1, 0), 60), 0)
    assert_equal(_inked(canvas, Point(-80, 0), Vector(1, 0), 60), 0)


def test_a_turned_button_is_clicked_where_it_is_drawn() raises -> None:
    var button = Button("Up", _UP)
    var context = Context()
    var canvas = _canvas()
    point_at(context, (0, 90))
    button.update(context, canvas)
    assert_true(button.hovered())
    next_frame(context)
    press(context, (0, 90))
    button.update(context, canvas)
    next_frame(context)
    release(context, (0, 90))
    button.update(context, canvas)
    assert_true(button.released())


def test_a_turned_buttons_ring_runs_round_it() raises -> None:
    var ui = UI()
    var button = ui.add(Button("Up", _UP))
    ui.focus(button)
    var context = _away()
    var canvas = _canvas()
    ui.update(context, canvas)
    canvas.draw(ui)
    var ring = ColorScheme.light().primary
    # 2 out from the button and 2 thick: beside its long side and past its
    # turned end, and not where the upright button's end would be.
    assert_equal(canvas.color_at((23, 0)), ring)
    assert_equal(canvas.color_at((0, 103)), ring)
    assert_equal(canvas.color_at((103, 0)), Color.WHITE)


# Label, panel and progress bar


def test_a_turned_labels_text_starts_at_its_turned_left_end() raises -> None:
    var context = Context()
    var canvas = _canvas()
    var label = Label(
        "WWWW", _UP, Align.LEFT, style=Style(text_color=Color.BLACK)
    )
    label.update(context, canvas)
    canvas.draw(label)
    # Against the upright left end, now at the bottom, and running up.
    assert_true(_inked(canvas, Point(0, -98), Vector(0, 1), 40) > 10)
    assert_equal(_inked(canvas, Point(0, 40), Vector(0, 1), 60), 0)


def test_a_turned_panel_is_drawn_turned() raises -> None:
    var context = Context()
    var canvas = _canvas()
    var panel = Panel(_UP, style=Style(fill=Color.RED))
    panel.update(context, canvas)
    canvas.draw(panel)
    assert_equal(canvas.color_at((0, 90)), Color.RED)
    assert_equal(canvas.color_at((90, 0)), Color.WHITE)


def test_a_turned_progress_bar_fills_from_its_turned_left_end() raises -> None:
    var colors = ColorScheme.light()
    var context = Context()
    var canvas = _canvas()
    var bar = ProgressBar(0.25, _UP)
    bar.update(context, canvas)
    canvas.draw(bar)
    assert_equal(canvas.color_at((0, -80)), colors.primary)
    assert_equal(canvas.color_at((0, 80)), colors.outline_variant)
    assert_equal(canvas.color_at((-80, 0)), Color.WHITE)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
