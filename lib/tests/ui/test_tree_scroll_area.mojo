"""`ScrollArea` in the widget tree: a window onto a taller stack of widgets,
its size, its offset, and what it leaves undrawn and unclicked."""
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from _input import next_frame, point_at, press, press_key, release

# The defaults: `spacing` 8, `control_height` 40.
comptime _GAP = 8.0
comptime _CONTROL = 40.0
comptime _CONTENT = 4 * _CONTROL + 3 * _GAP
"""Four buttons and the gaps between them."""
comptime _REACH = 4.0
"""How far the focus ring reaches outside a widget, its gap and thickness:
the room a scroll area leaves round its column."""
comptime _RUN = _CONTENT + 2 * _REACH
"""How far a scroll area of the four buttons scrolls through."""


def _list(
    mut ui: UI, window: WidgetHandle[ScrollArea]
) -> List[WidgetHandle[Button]]:
    """Four buttons in a column inside `window`."""
    var column = ui.add(Column(), window)
    var buttons = List[WidgetHandle[Button]]()
    for name in ["A", "B", "C", "D"]:
        buttons.append(ui.add(Button(name), column, width=100))
    return buttons^


def _straight_list(
    mut ui: UI, window: WidgetHandle[ScrollArea]
) -> List[WidgetHandle[Button]]:
    """Four buttons added straight into `window`."""
    var buttons = List[WidgetHandle[Button]]()
    for name in ["A", "B", "C", "D"]:
        buttons.append(ui.add(Button(name), window, width=100))
    return buttons^


def _laid_out(mut ui: UI) raises:
    var app = App()
    point_at(app, (500, 500))
    var canvas = Canvas(400, 300)
    ui.update(app, canvas)


def test_max_height_caps_a_scroll_and_a_short_column_fits() raises -> None:
    var ui = UI()
    var capped = ui.add(ScrollArea(max_height=100))
    _ = _list(ui, capped)
    var roomy = ui.add(ScrollArea(max_height=500))
    _ = _list(ui, roomy)
    _laid_out(ui)
    assert_equal(ui[capped].rect.height, 100.0)
    assert_equal(ui[capped].rect.width, 100.0 + 2 * _REACH + _BAR)
    assert_equal(ui[roomy].rect.width, 100.0 + 2 * _REACH)  # no bar
    assert_equal(ui[roomy].rect.height, _RUN)


def test_the_offset_moves_the_column_up() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    var buttons = _list(ui, window)
    _laid_out(ui)
    assert_equal(ui[buttons[0]].rect.top(), 50.0 - _REACH)
    ui[window].offset = 30
    _laid_out(ui)
    assert_equal(ui[buttons[0]].rect.top(), 80.0 - _REACH)
    assert_equal(ui[buttons[1]].rect.top(), 80.0 - _REACH - _CONTROL - _GAP)


def test_widgets_added_straight_in_scroll_as_a_column_s_do() raises -> None:
    # The same four buttons, in a column and straight in the area, land in
    # the same places, and the area is as big, before and after scrolling.
    var in_column = UI()
    var column_window = in_column.add(ScrollArea(max_height=100))
    var column_buttons = _list(in_column, column_window)
    var straight = UI()
    var straight_window = straight.add(ScrollArea(max_height=100))
    var straight_buttons = _straight_list(straight, straight_window)
    for offset in [0.0, 30.0]:
        in_column[column_window].offset = offset
        straight[straight_window].offset = offset
        _laid_out(in_column)
        _laid_out(straight)
        assert_equal(
            straight[straight_window].rect, in_column[column_window].rect
        )
        for i in range(4):
            assert_equal(
                straight[straight_buttons[i]].rect,
                in_column[column_buttons[i]].rect,
            )
    assert_equal(straight[straight_window].offset, 30.0)


def test_a_scroll_area_s_gap_sets_its_widgets_apart() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100), gap=20))
    var buttons = _straight_list(ui, window)
    _laid_out(ui)
    assert_equal(ui[buttons[1]].rect.top(), ui[buttons[0]].rect.bottom() - 20)


def test_scroll_to_shows_a_widget_added_straight_in() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    var buttons = _straight_list(ui, window)
    _laid_out(ui)
    ui.scroll_to(buttons[3])
    _laid_out(ui)
    assert_true(ui[window].offset > 0)
    assert_true(ui[buttons[3]].rect.bottom() >= -50.0)


def test_the_offset_is_kept_within_the_column() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    var buttons = _list(ui, window)
    ui[window].offset = 1000
    _laid_out(ui)
    assert_equal(ui[window].offset, _RUN - 100)
    # the last a ring's reach above the foot
    assert_equal(ui[buttons[3]].rect.bottom(), -50.0 + _REACH)
    ui[window].offset = -20
    _laid_out(ui)
    assert_equal(ui[window].offset, 0.0)


def test_a_widget_scrolled_out_of_view_is_not_clicked() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    var buttons = _list(ui, window)
    # C starts below the window's foot, at 50 down
    var at = Point(0.0, 50 - _REACH - 2 * (_CONTROL + _GAP) - _CONTROL / 2)
    var app = App()
    var canvas = Canvas(400, 300)
    point_at(app, at)
    press(app, at)
    ui.update(app, canvas)
    next_frame(app)
    release(app, at)
    ui.update(app, canvas)
    assert_false(ui[buttons[2]].just_clicked())
    assert_false(ui.wants_mouse(app))


def test_a_widget_placed_by_hand_in_a_scroll_area_scrolls() raises -> None:
    # Measured from the window's centre as it is at the top, so 30 down the
    # stack moves it up 30, out past the window's top at 50 and unclicked.
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    _ = _straight_list(ui, window)
    var aside = ui.add(Button("Aside", Rectangle((0, 30), 80, 20)), window)
    _laid_out(ui)
    assert_equal(ui[aside].rect, Rectangle((0, 30), 80, 20))
    ui[window].offset = 30
    _laid_out(ui)
    assert_equal(ui[aside].rect, Rectangle((0, 60), 80, 20))

    var at = Point(0, 55)  # on it, above the window
    var app = App()
    var canvas = Canvas(400, 300)
    point_at(app, at)
    press(app, at)
    ui.update(app, canvas)
    next_frame(app)
    release(app, at)
    ui.update(app, canvas)
    assert_false(ui[aside].just_clicked())


def test_a_scroll_draws_only_inside_its_window() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    var buttons = _list(ui, window)
    ui[window].offset = 10
    var app = App()
    point_at(app, (500, 500))
    var canvas = Canvas(400, 300, antialiasing=Antialiasing.OFF)
    ui.update(app, canvas)
    canvas.draw(ui)
    # C straddles the window's foot, at 50 down
    var c = ui[buttons[2]].rect
    assert_true(c.top() > -50 and c.bottom() < -50)
    var away = canvas.color_at((180, -48))  # beside the list
    assert_true(canvas.color_at((0, -48)) != away)  # in the window
    assert_equal(canvas.color_at((0, -60)), canvas.color_at((180, -60)))


comptime _BAR = 0.3 * _CONTROL
"""The scroll bar's width: a share of `control_height`."""


def test_the_wheel_over_a_scroll_area_scrolls_it() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    _ = _list(ui, window)
    var app = App()
    var canvas = Canvas(400, 300)
    point_at(app, (180, 140))  # away from it
    app.input._mouse_scroll(Vector(0, -1))
    ui.update(app, canvas)
    assert_equal(ui[window].offset, 0.0)
    next_frame(app)
    point_at(app, (0, 0))
    app.input._mouse_scroll(Vector(0, -1))  # towards you: down the column
    ui.update(app, canvas)
    assert_equal(ui[window].offset, _CONTROL)
    assert_true(ui.wants_mouse(app))


def test_the_inner_of_two_scroll_areas_takes_the_wheel() raises -> None:
    var ui = UI()
    var outer = ui.add(ScrollArea(Rectangle((0, 0), 300, 200)))
    var column = ui.add(Column(), outer)
    var inner = ui.add(ScrollArea(max_height=100), column)
    _ = _list(ui, inner)
    _ = ui.add(Space(300), column)  # makes the outer column taller too
    var app = App()
    var canvas = Canvas(400, 300)
    ui.update(app, canvas)
    next_frame(app)
    point_at(app, ui[inner].rect.position)
    app.input._mouse_scroll(Vector(0, -1))
    ui.update(app, canvas)
    assert_equal(ui[inner].offset, _CONTROL)
    assert_equal(ui[outer].offset, 0.0)


def test_dragging_the_thumb_scrolls_and_holds_the_mouse() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    var buttons = _list(ui, window)
    var app = App()
    var canvas = Canvas(400, 300)
    ui.update(app, canvas)
    # the thumb starts at the top of the bar, down the window's right edge
    var x = 100 - _BAR / 2
    var start = Point(x, 50 - _BAR)
    next_frame(app)
    point_at(app, start)
    press(app, start)
    ui.update(app, canvas)
    next_frame(app)
    point_at(app, (300, start.y - 1000))  # far below, and off it
    ui.update(app, canvas)
    assert_equal(ui[window].offset, _RUN - 100)  # as far as it goes
    assert_equal(ui[buttons[3]].rect.bottom(), -50.0 + _REACH)  # this frame
    assert_true(ui.wants_mouse(app))  # held, though not over it
    release(app, (300, start.y - 1000))


def test_a_thumb_that_fills_its_track_doesnt_jump_when_dragged() raises -> None:
    # The track runs the window's height less a bar's width, so a window two
    # bars tall leaves a track one bar long: the shortest a thumb is.
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200.0, 2 * _BAR)))
    _ = _list(ui, window)
    var app = App()
    var canvas = Canvas(400, 300)
    point_at(app, (180, 140))
    ui.update(app, canvas)
    var thumb = Point(100 - _BAR / 2, 0.0)
    next_frame(app)
    point_at(app, thumb)
    press(app, thumb)
    ui.update(app, canvas)
    next_frame(app)
    point_at(app, thumb - Vector(0, 3))
    ui.update(app, canvas)
    assert_equal(ui[window].offset, 0.0)
    release(app, thumb - Vector(0, 3))


def test_a_column_that_fits_has_no_bar_and_the_full_width() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 250)))
    var list = ui.add(Column(), window)
    var a = ui.add(Button("A"), list)
    _laid_out(ui)
    assert_equal(ui[a].rect.width, 200.0 - 2 * _REACH)
    var tall = UI()
    var short = tall.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    var column = tall.add(Column(), short)
    var b = tall.add(Button("B"), column)
    for _ in range(3):
        _ = tall.add(Button("More"), column)
    _laid_out(tall)
    assert_equal(tall[b].rect.width, 200.0 - _BAR - 2 * _REACH)  # and the bar


def test_ui_style_colours_the_thumb() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    _ = _list(ui, window)
    ui.set_style(scroll_area_thumb=Style(stroke=Color.RED))
    var app = App()
    point_at(app, (180, 140))
    var canvas = Canvas(400, 300, antialiasing=Antialiasing.OFF)
    ui.update(app, canvas)
    canvas.draw(ui)
    assert_equal(canvas.color_at((100 - _BAR / 2, 40)), Color.RED)


def _tab(mut ui: UI, mut app: App, shift: Bool = False) raises:
    """Press Tab, or Shift+Tab, for a frame."""
    next_frame(app)
    if shift:
        app.input._key_down(Key.LEFT_SHIFT)
    press_key(app, Key.TAB)
    var canvas = Canvas(400, 300)
    ui.update(app, canvas)
    next_frame(app)
    app.input._key_up(Key.TAB)
    if shift:
        app.input._key_up(Key.LEFT_SHIFT)


def test_tab_scrolls_the_focused_widget_into_view() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    var buttons = _list(ui, window)
    var app = App()
    point_at(app, (180, 140))
    for _ in range(3):  # A, B, then C, which starts below the window
        _tab(ui, app)
    assert_true(ui.is_focused(buttons[2]))
    # by the least: the foot of C's ring on the window's
    assert_equal(ui[buttons[2]].rect.bottom(), -50.0 + _REACH)
    var shown = 3 * _CONTROL + 2 * _GAP + 2 * _REACH - 100
    assert_equal(ui[window].offset, shown)
    _tab(ui, app, shift=True)  # B: in view already
    assert_equal(ui[window].offset, shown)
    _tab(ui, app, shift=True)  # A: above the window, so back up
    assert_equal(ui[window].offset, 0.0)


def test_scroll_to_shows_a_widget_at_the_next_update() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    var buttons = _list(ui, window)
    _laid_out(ui)
    ui.scroll_to(buttons[3])
    assert_equal(ui[window].offset, 0.0)  # not until the update
    _laid_out(ui)
    assert_equal(ui[window].offset, _RUN - 100)
    assert_equal(ui[buttons[3]].rect.bottom(), -50.0 + _REACH)
    ui.scroll_to(buttons[2])  # in view: nothing moves
    _laid_out(ui)
    assert_equal(ui[window].offset, _RUN - 100)


def test_nested_scroll_areas_both_scroll_to_show_a_widget() raises -> None:
    var ui = UI()
    var outer = ui.add(ScrollArea(Rectangle((0, 0), 300, 120)))
    var column = ui.add(Column(), outer)
    _ = ui.add(Space(200), column)  # pushes the inner area out of view
    var inner = ui.add(ScrollArea(max_height=100), column)
    var buttons = _list(ui, inner)
    _laid_out(ui)
    ui.scroll_to(buttons[3])
    _laid_out(ui)
    assert_true(ui[inner].offset > 0)
    assert_true(ui[outer].offset > 0)
    var d = ui[buttons[3]].rect
    assert_true(d.bottom() >= -60 and d.top() <= 60)  # in the outer window


def test_a_focused_widget_s_ring_shows_whole_in_a_scroll_area() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    var column = ui.add(Column(), window)
    var buttons = List[WidgetHandle[Button]]()
    for name in ["A", "B", "C", "D"]:
        buttons.append(ui.add(Button(name), column))  # across the window
    var app = App()
    point_at(app, (180, 140))
    for _ in range(4):  # to D, the last
        _tab(ui, app)
    var canvas = Canvas(400, 300, antialiasing=Antialiasing.OFF)
    ui.update(app, canvas)
    canvas.draw(ui)
    var ring = ui.color_scheme().primary
    var d = ui[buttons[3]].rect
    # the middle of the ring, beneath D and at its left
    assert_equal(canvas.color_at((0, d.bottom() - 3.5)), ring)
    assert_equal(canvas.color_at((d.left() - 3.5, d.position.y)), ring)


def test_a_scroll_area_with_no_size_refits_as_its_stack_changes() raises:
    var ui = UI()
    var window = ui.add(ScrollArea(max_height=100))
    _ = ui.add(Button("A"), window, width=100)
    _laid_out(ui)
    assert_equal(ui[window].rect.height, _CONTROL + 2 * _REACH)
    var second = ui.add(Button("B"), window, width=100)
    _laid_out(ui)
    assert_equal(ui[window].rect.height, 2 * _CONTROL + _GAP + 2 * _REACH)
    ui.remove(second)
    _laid_out(ui)
    assert_equal(ui[window].rect.height, _CONTROL + 2 * _REACH)


def test_a_capped_scroll_area_leaves_its_widest_widget_its_width() raises:
    var ui = UI()
    var row = ui.add(Row(align=RowAlign.TOP))
    # capped by its `max_height`, and by the `height` it is added with
    var capped = ui.add(ScrollArea(max_height=100), row)
    var given = ui.add(ScrollArea(), row, height=100)
    var widest = List[WidgetHandle[Slider]]()
    for window in [capped, given]:
        widest.append(ui.add(Slider(0.5, 0, 1), window))
        _ = _straight_list(ui, window)
    _laid_out(ui)
    for slider in widest:
        assert_equal(ui[slider].rect.width, 200.0)


def test_a_scroll_area_grown_past_its_stack_has_no_room_for_a_bar() raises:
    for starts_at_0 in [True, False]:
        var ui = UI()
        var column = ui.add(
            Column(Rectangle((0, 0), 300, 400), align=ColumnAlign.LEFT)
        )
        var window: WidgetHandle[ScrollArea]
        if starts_at_0:
            window = ui.add(ScrollArea(), column, height=0, grow=1)
        else:
            window = ui.add(ScrollArea(max_height=100), column, grow=1)
        _ = _straight_list(ui, window)
        _laid_out(ui)
        assert_equal(ui[window].rect.height, 400.0)
        assert_equal(ui[window].rect.width, 100.0 + 2 * _REACH)
        # what is left is shorter than the stack: the bar comes back
        var below = ui.add(Space(), column, height=300)
        _laid_out(ui)
        assert_true(ui[window].rect.height < _RUN)
        assert_equal(ui[window].rect.width, 100.0 + 2 * _REACH + _BAR)
        ui.remove(below)
        _laid_out(ui)
        assert_equal(ui[window].rect.width, 100.0 + 2 * _REACH)


def test_a_row_s_height_decides_a_scroll_area_s_bar() raises:
    # A row stretches what is in it to its own height, whatever it measured.
    for height in [100.0, 250.0]:
        var ui = UI()
        var row = ui.add(Row(Rectangle((0, 0), 400, height)))
        var window = ui.add(ScrollArea(), row)
        _ = _straight_list(ui, window)
        _laid_out(ui)
        var bar = _BAR if height < _RUN else 0.0
        assert_equal(ui[window].rect.width, 100.0 + 2 * _REACH + bar)


def test_a_new_widget_isnt_scrolled_to_for_the_one_it_replaced() raises:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 100)))
    var buttons = _straight_list(ui, window)
    _laid_out(ui)
    ui.scroll_to(buttons[3])
    ui.remove(buttons[3])
    var new = ui.add(Button("New"), window, width=100)
    assert_equal(new._index, buttons[3]._index)  # in its place in the list
    _laid_out(ui)
    assert_equal(ui[window].offset, 0.0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
