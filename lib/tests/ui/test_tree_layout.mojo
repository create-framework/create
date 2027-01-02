"""Layout in the widget tree: a widget with no size takes the size it
prefers, a `Column` stacks, a `Row` sets side by side, a `Space` leaves room,
and a `Panel` stacks what is in it down its inside as a column does, or sets
it side by side as a row does when it is horizontal, and, with no size of its
own, fits round it."""
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_true,
)

from create import *
from _input import next_frame, point_at, press, release

# The defaults: `spacing` 8, `control_height` 40, a label's text 16.
comptime _GAP = 8.0
comptime _CONTROL = 40.0
comptime _LABEL = 23.0
"""A line of a label's text, 16 in the packaged font."""


def _laid_out(mut ui: UI) raises:
    var app = App()
    point_at(app, (500, 500))
    var canvas = Canvas(400, 300)
    ui.update(app, canvas)


def test_a_widget_with_no_size_takes_the_size_it_prefers() raises -> None:
    var ui = UI()
    var play = ui.add(Button("Play"))
    var placed = ui.add(Button("Placed", Rectangle((50, 50), 120, 30)))
    _laid_out(ui)
    var canvas = Canvas(10, 10)
    canvas.font_size(16)
    canvas.font_weight(FontWeight.MEDIUM)
    assert_almost_equal(ui[play].rect.width, canvas.text_width("Play") + 48)
    assert_equal(ui[play].rect.height, _CONTROL)
    assert_equal(ui[placed].rect, Rectangle((50, 50), 120, 30))  # kept


def test_layout_number_fields_take_integers() raises -> None:
    var gap = 8
    var column = Column()
    column.gap = gap
    var row = Row()
    row.gap = 4
    var panel = Panel()
    panel.padding = 6
    var space = Space()
    space.amount = 10
    var area = ScrollArea()
    area.max_height = 300
    assert_equal(column.gap.value(), 8.0)
    assert_equal(row.gap.value(), 4.0)
    assert_equal(panel.padding.value(), 6.0)
    assert_equal(space.amount.value(), 10.0)
    assert_equal(area.max_height.value(), 300.0)


def test_a_column_stacks_from_the_top_across_its_width() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    var title = ui.add(Label("Title"), list)
    var first = ui.add(Button("A"), list)
    var second = ui.add(Slider(0.5, 0, 1), list)
    _laid_out(ui)
    assert_equal(ui[title].rect.top(), 150.0)
    assert_equal(ui[title].rect.height, _LABEL)
    assert_equal(ui[title].rect.width, 200.0)
    assert_equal(ui[first].rect.top(), 150.0 - _LABEL - _GAP)
    assert_equal(ui[first].rect.width, 200.0)
    assert_equal(ui[second].rect.top(), 150.0 - _LABEL - _GAP - _CONTROL - _GAP)


def test_a_space_leaves_room_in_a_column() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    _ = ui.add(Button("A"), list)
    _ = ui.add(Space(30), list)
    var after = ui.add(Button("B"), list)
    _laid_out(ui)
    assert_equal(ui[after].rect.top(), 150.0 - _CONTROL - _GAP - 30 - _GAP)


def test_a_row_shares_what_is_left_over_by_grow() raises -> None:
    # widths 80, 100, and 0 start the row, and its 300 left over is shared
    # 1 : 3 between the last two
    var ui = UI()
    var line = ui.add(Row(rect=Rectangle((0, 0), 500, 40), gap=10))
    var a = ui.add(Button("A"), line, width=80)
    var b = ui.add(Button("B"), line, width=100, grow=1)
    var c = ui.add(Button("C"), line, width=0, grow=3)
    _laid_out(ui)
    assert_equal(ui[a].rect.width, 80.0)
    assert_equal(ui[b].rect.width, 175.0)
    assert_equal(ui[c].rect.width, 225.0)
    assert_equal(ui[a].rect.left(), -250.0)
    assert_equal(ui[c].rect.right(), 250.0)


def test_a_width_of_0_and_a_grow_give_exact_shares() raises -> None:
    var ui = UI()
    var line = ui.add(Row(rect=Rectangle((0, 0), 408, 40)))
    var name = ui.add(Label("Volume"), line, width=0, grow=1)
    var volume = ui.add(Slider(0.5, 0, 1), line, width=0, grow=3)
    _laid_out(ui)
    assert_equal(ui[name].rect.width, 100.0)  # (408 - 8) / 4
    assert_equal(ui[volume].rect.width, 300.0)
    assert_equal(ui[name].rect.left(), -204.0)
    assert_equal(ui[volume].rect.right(), 204.0)


def test_a_row_with_no_grow_packs_from_the_left() raises -> None:
    var ui = UI()
    var line = ui.add(Row(rect=Rectangle((0, 0), 400, 40)))
    var a = ui.add(Button("A"), line, width=60)
    var b = ui.add(Button("B"), line, width=70)
    _laid_out(ui)
    assert_equal(ui[a].rect.left(), -200.0)
    assert_equal(ui[a].rect.width, 60.0)
    assert_equal(ui[b].rect.left(), -200.0 + 60 + _GAP)
    assert_equal(ui[b].rect.width, 70.0)


def test_a_growing_space_pushes_what_follows_to_the_bottom() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    _ = ui.add(Button("A"), list)
    _ = ui.add(Space(), list, grow=1)
    var last = ui.add(Button("B"), list)
    _laid_out(ui)
    assert_equal(ui[last].rect.bottom(), -150.0)


def test_nothing_grows_when_nothing_is_left_over() raises -> None:
    var ui = UI()
    var line = ui.add(Row(rect=Rectangle((0, 0), 100, 40)))
    var a = ui.add(Button("A"), line, width=80)
    var b = ui.add(Button("B"), line, width=80, grow=1)
    _laid_out(ui)
    assert_equal(ui[a].rect.width, 80.0)
    assert_equal(ui[b].rect.width, 80.0)  # overflows, as it is


def test_a_row_in_a_column_is_as_tall_as_its_tallest() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    var line = ui.add(Row(), list)
    var a = ui.add(Label("A"), line)
    _ = ui.add(Button("B"), line)
    var under = ui.add(Button("C"), list)
    _laid_out(ui)
    assert_equal(ui[a].rect.height, _CONTROL)  # the button's height
    assert_equal(ui[under].rect.top(), 150.0 - _CONTROL - _GAP)


def test_a_panel_with_no_size_fits_round_its_column() raises -> None:
    var ui = UI()
    var card = ui.add(Panel())
    var list = ui.add(Column(), card)
    var first = ui.add(Slider(0.5, 0, 1), list)
    _ = ui.add(Slider(0.5, 0, 1), list)
    _laid_out(ui)
    # two sliders, 200 by 40, a gap between, inset by twice the spacing
    var inset = 2 * 2 * _GAP
    assert_equal(ui[card].rect.width, 200.0 + inset)
    assert_equal(ui[card].rect.height, 2 * _CONTROL + _GAP + inset)
    assert_equal(ui[first].rect.top(), ui[card].rect.top() - inset / 2)
    assert_equal(ui[first].rect.left(), ui[card].rect.left() + inset / 2)


def test_a_sized_panel_places_its_column_in_its_inside() raises -> None:
    var ui = UI()
    var card = ui.add(Panel(Rectangle((0, 0), 300, 200)))
    var list = ui.add(Column(), card)
    var ok = ui.add(Button("OK"), list)
    _laid_out(ui)
    assert_equal(ui[card].rect.width, 300.0)
    assert_equal(ui[ok].rect.width, 300.0 - 4 * _GAP)
    assert_equal(ui[ok].rect.top(), 100.0 - 2 * _GAP)


def test_a_panel_s_padding_sets_how_far_in_its_column_is() raises -> None:
    var ui = UI()
    var card = ui.add(Panel(padding=8))
    var list = ui.add(Column(), card)
    var first = ui.add(Slider(0.5, 0, 1), list)
    _laid_out(ui)
    assert_equal(ui[card].rect.width, 200.0 + 2 * 8)
    assert_equal(ui[card].rect.height, _CONTROL + 2 * 8)
    assert_equal(ui[first].rect.top(), ui[card].rect.top() - 8)
    assert_equal(ui[first].rect.left(), ui[card].rect.left() + 8)


def test_a_widget_added_straight_onto_a_panel_sits_in_its_inside() raises -> (
    None
):
    var ui = UI()
    var card = ui.add(Panel(Rectangle((50, 20), 300, 200)))
    var ok = ui.add(Button("OK"), card)
    _laid_out(ui)
    # the top of the inside, across its whole width, 16 in from each edge
    assert_equal(ui[ok].rect.top(), 120.0 - 2 * _GAP)
    assert_equal(ui[ok].rect.left(), -100.0 + 2 * _GAP)
    assert_equal(ui[ok].rect.width, 300.0 - 4 * _GAP)
    assert_equal(ui[ok].rect.height, _CONTROL)


def test_a_horizontal_panel_fits_round_widgets_side_by_side() raises -> None:
    var ui = UI()
    var bar = ui.add(
        Panel(orientation=Orientation.HORIZONTAL, padding=10, gap=6)
    )
    var first = ui.add(Slider(0.5, 0, 1), bar)
    var second = ui.add(Slider(0.5, 0, 1), bar)
    _laid_out(ui)
    # two sliders, 200 by 40, a gap between, inset by the padding
    assert_equal(ui[bar].rect, Rectangle((0, 0), 426, 60))
    assert_equal(ui[first].rect, Rectangle((-103, 0), 200, 40))
    assert_equal(ui[second].rect, Rectangle((103, 0), 200, 40))


def test_a_sized_horizontal_panel_grows_and_aligns_as_a_row() raises -> None:
    var ui = UI()
    var bar = ui.add(
        Panel(
            Rectangle((0, 0), 420, 120),
            orientation=Orientation.HORIZONTAL,
            padding=10,
            gap=0,
            align=Align.TOP,
        )
    )
    var fixed = ui.add(Slider(0.5, 0, 1), bar, width=100)
    var growing = ui.add(Slider(0.5, 0, 1), bar, width=0, grow=1)
    _laid_out(ui)
    # 400 by 100 inside: 100, then the 300 left over, against the top
    assert_equal(ui[fixed].rect, Rectangle((-150, 30), 100, 40))
    assert_equal(ui[growing].rect, Rectangle((50, 30), 300, 40))


def test_a_panel_turned_horizontal_lays_out_again() raises -> None:
    var ui = UI()
    var card = ui.add(Panel(padding=0, gap=0))
    _ = ui.add(Slider(0.5, 0, 1), card)
    _ = ui.add(Slider(0.5, 0, 1), card)
    assert_equal(ui[card].orientation, Orientation.VERTICAL)
    _laid_out(ui)
    assert_equal(ui[card].rect, Rectangle((0, 0), 200, 80))
    ui[card].orientation = Orientation.HORIZONTAL
    _laid_out(ui)
    assert_equal(ui[card].rect, Rectangle((0, 0), 400, 40))


def test_an_orientation_prints_as_its_name() raises -> None:
    assert_equal(String(Orientation.VERTICAL), "Orientation.VERTICAL")
    assert_equal(String(Orientation.HORIZONTAL), "Orientation.HORIZONTAL")


def test_a_panel_with_no_size_fits_round_the_widgets_in_it() raises -> None:
    var ui = UI()
    var card = ui.add(Panel())
    var title = ui.add(Label("Title"), card)
    var first = ui.add(Slider(0.5, 0, 1), card)
    _laid_out(ui)
    var inset = 2 * 2 * _GAP
    assert_equal(ui[card].rect.width, 200.0 + inset)
    assert_equal(ui[card].rect.height, _LABEL + _GAP + _CONTROL + inset)
    assert_equal(ui[title].rect.top(), ui[card].rect.top() - inset / 2)
    assert_equal(ui[first].rect.top(), ui[title].rect.bottom() - _GAP)


def test_two_columns_in_a_panel_are_stacked_not_overlapped() raises -> None:
    var ui = UI()
    var card = ui.add(Panel(Rectangle((0, 0), 300, 300)))
    var upper = ui.add(Column(), card)
    var a = ui.add(Button("A"), upper)
    var lower = ui.add(Column(), card)
    var b = ui.add(Button("B"), lower)
    _laid_out(ui)
    assert_equal(ui[upper].rect.height, _CONTROL)
    assert_equal(ui[lower].rect.top(), ui[upper].rect.bottom() - _GAP)
    assert_equal(ui[b].rect.top(), ui[a].rect.bottom() - _GAP)


def test_a_panel_s_gap_and_align_set_its_widgets() raises -> None:
    var ui = UI()
    var card = ui.add(
        Panel(Rectangle((0, 0), 300, 300), gap=20, align=Align.LEFT)
    )
    var a = ui.add(Button("A"), card, width=100)
    var b = ui.add(Button("B"), card, width=100)
    _laid_out(ui)
    assert_equal(ui[b].rect.top(), ui[a].rect.bottom() - 20)
    assert_equal(ui[a].rect.left(), -150.0 + 2 * _GAP)
    assert_equal(ui[a].rect.width, 100.0)


def test_a_growing_column_fills_what_is_left_of_a_panel() raises -> None:
    # 300 tall, 268 inside: a button, a gap, then the column takes the rest
    var ui = UI()
    var card = ui.add(Panel(Rectangle((0, 0), 300, 300)))
    _ = ui.add(Button("Title"), card)
    var list = ui.add(Column(), card, grow=1)
    _ = ui.add(Space(), list, grow=1)
    var last = ui.add(Button("Last"), list)
    _laid_out(ui)
    assert_equal(ui[list].rect.height, 300.0 - 4 * _GAP - _CONTROL - _GAP)
    assert_equal(ui[last].rect.bottom(), -150.0 + 2 * _GAP)


def test_a_width_given_to_add_replaces_the_one_preferred() raises -> None:
    var ui = UI()
    var list = ui.add(Column())  # as wide as its widest
    var ok = ui.add(Button("OK"), list, width=120)
    var cancel = ui.add(Button("Cancel"), list, width=120)
    _laid_out(ui)
    assert_equal(ui[list].rect.width, 120.0)
    assert_equal(ui[ok].rect.width, 120.0)
    assert_equal(ui[cancel].rect.width, 120.0)


def test_a_height_given_to_add_sets_a_row_s_strip() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    var line = ui.add(Row(), list, height=60)
    var a = ui.add(Button("A"), line)
    var under = ui.add(Button("B"), list)
    _laid_out(ui)
    assert_equal(ui[a].rect.height, 60.0)
    assert_equal(ui[under].rect.top(), 150.0 - 60 - _GAP)


def test_a_column_aligned_sets_its_widgets_at_their_width() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300), align=Align.CENTER))
    var ok = ui.add(Button("OK"), list, width=80)
    var title = ui.add(Label("Title"), list, align=Align.LEFT)
    _laid_out(ui)
    assert_equal(ui[ok].rect.width, 80.0)
    assert_equal(ui[ok].rect.position.x, 0.0)
    assert_equal(ui[title].rect.left(), -100.0)  # its own align wins
    assert_true(ui[title].rect.width < 200)


def test_a_row_aligned_to_the_bottom_sets_its_widgets_there() raises -> None:
    var ui = UI()
    var line = ui.add(Row(Rectangle((0, 0), 300, 100), align=Align.BOTTOM))
    var ok = ui.add(Button("OK"), line)
    _laid_out(ui)
    assert_equal(ui[ok].rect.height, _CONTROL)
    assert_equal(ui[ok].rect.bottom(), -50.0)


def test_a_width_given_with_no_align_is_centred() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    var ok = ui.add(Button("OK"), list, width=80)
    var wide = ui.add(Button("Wide"), list)
    _laid_out(ui)
    assert_equal(ui[ok].rect.width, 80.0)
    assert_equal(ui[ok].rect.position.x, 0.0)
    assert_equal(ui[wide].rect.width, 200.0)  # stretched, as by default


def test_a_placed_widget_is_clicked_where_it_is_placed() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    _ = ui.add(Button("A"), list)
    var b = ui.add(Button("B"), list)
    var app = App()
    var canvas = Canvas(400, 300)
    var at = Point(0.0, 150 - _CONTROL - _GAP - _CONTROL / 2)  # B's centre
    point_at(app, at)
    press(app, at)
    ui.update(app, canvas)
    next_frame(app)
    release(app, at)
    ui.update(app, canvas)
    assert_true(ui[b].just_clicked())


def test_a_widget_with_its_own_rect_keeps_it_in_a_column() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    var first = ui.add(Button("A"), list)
    var aside = ui.add(Button("Aside", Rectangle((150, -100), 80, 30)), list)
    var second = ui.add(Button("B"), list)
    _laid_out(ui)
    assert_equal(ui[aside].rect, Rectangle((150, -100), 80, 30))
    # it takes no room: B comes straight after A
    assert_equal(ui[second].rect.top(), ui[first].rect.bottom() - _GAP)


def test_place_moves_a_widget_at_the_next_update() raises -> None:
    var ui = UI()
    var own = ui.add(Button("Own", Rectangle((0, 0), 80, 30)))
    _laid_out(ui)
    ui.place(own, Rectangle((50, 60), 100, 40))
    assert_equal(ui[own].rect, Rectangle((0, 0), 80, 30))  # not yet
    _laid_out(ui)
    assert_equal(ui[own].rect, Rectangle((50, 60), 100, 40))
    _laid_out(ui)
    assert_equal(ui[own].rect, Rectangle((50, 60), 100, 40))  # kept there


def test_a_widget_placed_in_a_column_takes_no_room_there() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    var first = ui.add(Button("A"), list)
    var aside = ui.add(Button("Aside"), list)
    var second = ui.add(Button("B"), list)
    _laid_out(ui)
    assert_equal(ui[second].rect.top(), ui[aside].rect.bottom() - _GAP)
    ui.place(aside, Rectangle((150, -100), 80, 30))
    _laid_out(ui)
    assert_equal(ui[aside].rect, Rectangle((150, -100), 80, 30))
    # B closes up straight after A
    assert_equal(ui[second].rect.top(), ui[first].rect.bottom() - _GAP)


def test_a_child_s_rect_is_measured_from_its_parent_s_centre() raises -> None:
    var ui = UI()
    var sign = ui.add(Panel(Rectangle((300, 120), 240, 140)))
    var close = ui.add(Button("x", Rectangle((105, 55), 24, 24)), sign)
    _laid_out(ui)
    assert_equal(ui[close].rect, Rectangle((405, 175), 24, 24))


def test_moving_a_panel_moves_what_is_placed_by_hand_on_it() raises -> None:
    var ui = UI()
    var sign = ui.add(Panel(Rectangle((300, 120), 240, 140)))
    var close = ui.add(Button("x", Rectangle((105, 55), 24, 24)), sign)
    _laid_out(ui)
    ui[sign].rect.position = Point(-100, 0)
    _laid_out(ui)
    assert_equal(ui[close].rect, Rectangle((5, 55), 24, 24))


def test_a_child_s_rect_set_directly_moves_it_there() raises -> None:
    var ui = UI()
    var sign = ui.add(Panel(Rectangle((300, 120), 240, 140)))
    var close = ui.add(Button("x", Rectangle((105, 55), 24, 24)), sign)
    _laid_out(ui)
    ui[close].rect = Rectangle((0, 0), 50, 50)
    _laid_out(ui)
    assert_equal(ui[close].rect, Rectangle((0, 0), 50, 50))
    # from there, it moves with the sign
    ui[sign].rect.position = Point(400, 120)
    _laid_out(ui)
    assert_equal(ui[close].rect, Rectangle((100, 0), 50, 50))


def test_a_rect_set_on_a_stacked_widget_takes_it_out() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    var first = ui.add(Button("A"), list)
    var aside = ui.add(Button("Aside"), list)
    var second = ui.add(Button("B"), list)
    _laid_out(ui)
    ui[aside].rect = Rectangle((150, -100), 80, 30)
    _laid_out(ui)
    assert_equal(ui[aside].rect, Rectangle((150, -100), 80, 30))
    # B closes up straight after A
    assert_equal(ui[second].rect.top(), ui[first].rect.bottom() - _GAP)


def test_a_rect_set_before_any_update_is_from_the_parent() raises -> None:
    var ui = UI()
    var sign = ui.add(Panel(Rectangle((300, 120), 240, 140)))
    var close = ui.add(Button("x", Rectangle((105, 55), 24, 24)), sign)
    # until the first update, it reads what it was added with
    assert_equal(ui[close].rect, Rectangle((105, 55), 24, 24))
    ui[close].rect.position = Point(-105, 55)
    _laid_out(ui)
    assert_equal(ui[close].rect, Rectangle((195, 175), 24, 24))


def test_place_overrides_a_rect_set_in_the_same_frame() raises -> None:
    var ui = UI()
    var sign = ui.add(Panel(Rectangle((300, 120), 240, 140)))
    var close = ui.add(Button("x", Rectangle((105, 55), 24, 24)), sign)
    _laid_out(ui)
    ui[close].rect = Rectangle((0, 0), 50, 50)
    ui.place(close, Rectangle((-105, 55), 24, 24))
    _laid_out(ui)
    assert_equal(ui[close].rect, Rectangle((195, 175), 24, 24))


def test_moving_a_widget_the_ui_sizes_keeps_its_size() raises -> None:
    var ui = UI()
    var ok = ui.add(Button("OK"))
    _laid_out(ui)
    var width = ui[ok].rect.width
    ui[ok].rect = Rectangle((100, 50), 500, 500)
    _laid_out(ui)
    assert_equal(ui[ok].rect.position, Point(100, 50))
    assert_equal(ui[ok].rect.width, width)
    assert_equal(ui[ok].rect.height, _CONTROL)


def test_place_takes_a_child_s_rect_measured_from_its_parent() raises -> None:
    var ui = UI()
    var sign = ui.add(Panel(Rectangle((300, 120), 240, 140)))
    var ok = ui.add(Button("OK"), sign)
    ui.place(ok, Rectangle((-80, -40), 60, 30))
    _laid_out(ui)
    assert_equal(ui[ok].rect, Rectangle((220, 80), 60, 30))
    ui[sign].rect.position = Point(0, 0)
    _laid_out(ui)
    assert_equal(ui[ok].rect, Rectangle((-80, -40), 60, 30))


def test_a_column_with_its_own_rect_keeps_it_in_a_panel() raises -> None:
    var ui = UI()
    var card = ui.add(Panel(Rectangle((0, 0), 300, 200)))
    var list = ui.add(Column(Rectangle((50, 0), 100, 100)), card)
    var ok = ui.add(Button("OK"), list)
    _laid_out(ui)
    assert_equal(ui[list].rect, Rectangle((50, 0), 100, 100))
    assert_equal(ui[ok].rect.width, 100.0)


def test_a_panel_with_no_size_refits_as_what_is_in_it_changes() raises -> None:
    var ui = UI()
    var card = ui.add(Panel())
    var first = ui.add(Slider(0.5, 0, 1), card)
    var inset = 2 * 2 * _GAP
    _laid_out(ui)
    assert_equal(ui[card].rect.height, _CONTROL + inset)
    var second = ui.add(Slider(0.5, 0, 1), card, width=300)
    _laid_out(ui)
    assert_equal(ui[card].rect.width, 300.0 + inset)
    assert_equal(ui[card].rect.height, 2 * _CONTROL + _GAP + inset)
    ui.remove(second)
    _laid_out(ui)
    assert_equal(ui[card].rect.width, 200.0 + inset)
    assert_equal(ui[card].rect.height, _CONTROL + inset)
    assert_equal(ui[first].rect.top(), ui[card].rect.top() - inset / 2)


def test_a_new_widget_with_no_rect_takes_the_old_ones_place() raises -> None:
    var ui = UI()
    var list = ui.add(Column(Rectangle((0, 0), 200, 300)))
    _ = ui.add(Button("A"), list)
    var stacked = ui.add(Button("B"), list)
    var by_hand = ui.add(Button("C", Rectangle((20, -100), 80, 30)), list)
    var alone = ui.add(Button("D"))
    var placed = ui.add(Button("E", Rectangle((150, 90), 60, 30)))
    _laid_out(ui)
    ui[alone].rect.position = Point(-150, 60)
    _laid_out(ui)
    var handles = [stacked, by_hand, alone, placed]
    var before = List[Rectangle]()
    for handle in handles:
        before.append(ui[handle].rect.copy())
        ui[handle] = Button("F", style=Button.TONAL)
    # between the layouts, none is drawn at the origin
    var canvas = Canvas(400, 300, antialiasing=Antialiasing.OFF)
    canvas.background(Color.WHITE)
    canvas.draw(ui)
    for x in range(-10, 11):
        assert_equal(canvas.color_at(Point(x, 0)), Color.WHITE)
    _laid_out(ui)
    for i in range(len(handles)):
        var now = ui[handles[i]].rect.copy()
        assert_equal(now.position, before[i].position)
        assert_equal(now.height, before[i].height)
        assert_true(now.width > 0)
    assert_equal(ui[stacked].rect, before[0])
    # still stacked: it closes up as the others do
    assert_true(ui._nodes[stacked._index].sized_by_ui)


def test_an_empty_column_moves_back_to_the_centre() raises -> None:
    # It is 0 by 0, so its rect there is that of a widget given none, but
    # the program moved it rather than replaced it.
    var ui = UI()
    var empty = ui.add(Column())
    var hidden = ui.add(Column())
    var inside = ui.add(Button("A"), hidden)
    ui.hide(inside)
    _laid_out(ui)
    for position in [Point(100, 0), Point(0, 0)]:
        ui[empty].rect.position = position
        ui[hidden].rect.position = position
        _laid_out(ui)
        assert_equal(ui[empty].rect.position, position)
        assert_equal(ui[hidden].rect.position, position)
    # one that is replaced keeps its place
    ui[empty].rect.position = Point(100, 0)
    _laid_out(ui)
    ui[empty] = Column()
    _laid_out(ui)
    assert_equal(ui[empty].rect.position, Point(100, 0))


comptime _STORY = (
    "The caves run deeper than the old maps show, and nobody came back."
)


def _height_at(width: Float64) raises -> Float64:
    """How tall `_STORY` is in a label's style, wrapped at `width`."""
    var canvas = Canvas(400, 300)
    with canvas.style(font_size=16):
        return canvas.text_height(_STORY, width=width)


def test_a_label_is_as_tall_as_its_lines() raises -> None:
    var ui = UI()
    var one = ui.add(Label("One"))
    var two = ui.add(Label("One\nTwo"))
    var empty = ui.add(Label(""))
    _laid_out(ui)
    assert_equal(ui[one].rect.height, _LABEL)
    assert_true(ui[two].rect.height > 1.9 * _LABEL)
    assert_equal(ui[empty].rect.height, _LABEL)


def test_a_wrapping_label_is_as_tall_as_its_width_makes_it() raises -> None:
    var ui = UI()
    var column = ui.add(Column(Rectangle((0, 0), 160, 260)))
    var story = ui.add(Label(_STORY, wrap=True), column)
    var after = ui.add(Button("Next"), column)
    _laid_out(ui)
    assert_equal(ui[story].rect.width, 160.0)
    assert_equal(ui[story].rect.height, _height_at(160))
    assert_true(ui[story].rect.height > 2 * _LABEL)
    assert_equal(ui[after].rect.top(), ui[story].rect.bottom() - _GAP)


def test_a_panel_fits_round_a_wrapping_label_given_a_width() raises -> None:
    var ui = UI()
    var card = ui.add(Panel())
    var story = ui.add(Label(_STORY, wrap=True), card, width=200)
    _laid_out(ui)
    assert_equal(ui[story].rect.width, 200.0)
    assert_equal(ui[card].rect.width, 200.0 + 4 * _GAP)
    assert_equal(ui[card].rect.height, _height_at(200) + 4 * _GAP)


def test_an_aligned_wrapping_label_stays_in_its_column() raises -> None:
    var ui = UI()
    var column = ui.add(Column(Rectangle((0, 0), 160, 260), align=Align.CENTER))
    var story = ui.add(Label(_STORY, wrap=True), column)
    _laid_out(ui)
    assert_equal(ui[story].rect.width, 160.0)
    assert_equal(ui[story].rect.height, _height_at(160))


def test_a_wrapping_label_makes_room_for_the_bar_it_brings() raises -> None:
    var ui = UI()
    var window = ui.add(ScrollArea(Rectangle((0, 0), 200, 60)))
    var story = ui.add(Label(_STORY, wrap=True), window)
    _laid_out(ui)
    assert_true(ui[window]._overflows())
    assert_equal(ui[story].rect.height, _height_at(ui[story].rect.width))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
