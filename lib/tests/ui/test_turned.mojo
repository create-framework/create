"""Widgets given a turned `rect`: drawn, hit and ringed in the rect's own
frame, text included, as if the whole widget were turned about its centre."""
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_true,
)

from create import *
from create.ui.dropdown import _LIST_GAP
from _input import (
    connect_pad,
    next_frame,
    point_at,
    press,
    press_key,
    press_pad,
    release,
)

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


def _click[W: Widget](mut widget: W, at: Point) raises:
    """Point at `at`, press and let go there, updating `widget` each frame."""
    var context = _away()
    var canvas = _canvas()
    widget.update(context, canvas)
    next_frame(context)
    point_at(context, at)
    widget.update(context, canvas)
    next_frame(context)
    press(context, at)
    widget.update(context, canvas)
    next_frame(context)
    release(context, at)
    widget.update(context, canvas)


def _ringed[W: Copyable](var widget: W) raises -> Canvas:
    """`widget` alone in a `UI` that gives it focus, its ring shown."""
    var ui = UI()
    var handle = ui.add(widget^)
    ui.focus(handle)
    var context = _away()
    var canvas = _canvas()
    ui.update(context, canvas)
    canvas.draw(ui)
    return canvas^


def _keyed[W: Copyable](var widget: W, key: Key) raises -> W:
    """`widget` alone in a `UI` that gives it focus, after `key` is pressed
    once."""
    var ui = UI()
    var handle = ui.add(widget^)
    ui.focus(handle)
    var context = _away()
    var canvas = _canvas()
    ui.update(context, canvas)
    next_frame(context)
    press_key(context, key)
    ui.update(context, canvas)
    return ui[handle].copy()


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
    assert_true(button.is_hovered())
    next_frame(context)
    press(context, (0, 90))
    button.update(context, canvas)
    next_frame(context)
    release(context, (0, 90))
    button.update(context, canvas)
    assert_true(button.just_released())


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


# Checkbox and switch


def test_a_turned_checkboxs_box_sits_at_its_turned_left_end() raises -> None:
    var context = _away()
    var canvas = _canvas()
    var box = Checkbox(
        "Box", _UP, checked=True, checked_box=Style(fill=Color.RED)
    )
    box.update(context, canvas)
    canvas.draw(box)
    # 18 wide, against the upright left end, which is now at the bottom
    assert_equal(canvas.color_at((0, -91)), Color.RED)
    assert_equal(canvas.color_at((-91, 0)), Color.WHITE)


def test_a_turned_checkboxs_ring_runs_round_its_box() raises -> None:
    var canvas = _ringed(Checkbox("Box", _UP))
    var ring = ColorScheme.light().primary
    assert_equal(canvas.color_at((12, -91)), ring)
    assert_equal(canvas.color_at((-91, 12)), Color.WHITE)


def test_a_turned_switchs_track_and_ring_turn_with_it() raises -> None:
    var context = _away()
    var canvas = _canvas()
    var switch = Switch("On", _UP, track=Style(fill=Color.RED))
    switch.update(context, canvas)
    canvas.draw(switch)
    # 44 long, against the upright left end, and clear of its handle there
    assert_equal(canvas.color_at((0, -62)), Color.RED)
    assert_equal(canvas.color_at((-62, 0)), Color.WHITE)
    var ringed = _ringed(Switch("On", _UP))
    var ring = ColorScheme.light().primary
    assert_equal(ringed.color_at((15, -78)), ring)  # 12 across, then out
    assert_equal(ringed.color_at((-78, 15)), Color.WHITE)


# Choice group and tabs

# 120 wide and 150 tall upright, its three options 50 tall each from the
# top. A quarter turn puts the top at the left, so the options run from left
# to right.
comptime _CHOICES = Rectangle((0, 0), 120, 150, rotation=PI / 2)


def test_a_turned_choice_group_picks_the_option_drawn_there() raises -> None:
    var group = ChoiceGroup(["A", "B", "C"], _CHOICES)
    _click(group, Point(50, 0))  # the third option, turned to the right
    assert_equal(group.selected, 2)
    _click(group, Point(-50, 0))
    assert_equal(group.selected, 0)


def test_a_turned_choice_groups_ring_runs_round_its_circle() raises -> None:
    var canvas = _ringed(ChoiceGroup(["A", "B", "C"], _CHOICES))
    var ring = ColorScheme.light().primary
    # The first option's circle, upright at (-50, 50), turns to (-50, -50).
    assert_equal(canvas.color_at((-37, -50)), ring)
    assert_equal(canvas.color_at((-37, 50)), Color.WHITE)


def test_tabs_turned_at_an_angle_select_the_tab_drawn_there() raises -> None:
    # Three tabs 80 wide, turned a twelfth of a turn. Each click is off a
    # tab's centre, where measuring the pointer upright would pick its
    # neighbour.
    var turn = Rectangle((0, 0), 240, 40, rotation=PI / 6)
    var tabs = Tabs(["One", "Two", "Three"], turn)
    _click(tabs, turn._from_local(Vector(45, 15)))  # in the third tab
    assert_equal(tabs.selected, 2)
    _click(tabs, Point(80, 0))  # where the upright third tab was: off them
    assert_equal(tabs.selected, 2)
    _click(tabs, turn._from_local(Vector(-45, -15)))  # in the first
    assert_equal(tabs.selected, 0)


def test_turned_tabs_ring_runs_round_the_selected_tab() raises -> None:
    var canvas = _ringed(
        Tabs(
            ["One", "Two", "Three"], Rectangle((0, 0), 240, 40, rotation=PI / 2)
        )
    )
    var ring = ColorScheme.light().primary
    # The first tab, upright at (-80, 0), turns to (0, -80), 40 across.
    assert_equal(canvas.color_at((23, -80)), ring)
    assert_equal(canvas.color_at((-80, 23)), Color.WHITE)


# Slider

# 220 long and 32 across, turned a quarter: the handle's centre runs from
# y = -100 at 0 up to 100 at 1, the track inset by the handle's half width.
comptime _TRACK = Rectangle((0, 0), 220, 32, rotation=PI / 2)


def _dragged(var slider: Slider, to: Point) raises -> Float64:
    """`slider`'s value after it is pressed at its centre and dragged to
    `to`."""
    var context = _away()
    var canvas = _canvas()
    slider.update(context, canvas)
    next_frame(context)
    point_at(context, slider.rect.position)
    press(context, slider.rect.position)
    slider.update(context, canvas)
    next_frame(context)
    point_at(context, to)
    slider.update(context, canvas)
    return slider.value


def test_a_turned_slider_is_dragged_along_its_turned_track() raises -> None:
    assert_almost_equal(_dragged(Slider(0, 0, 1, _TRACK), Point(0, 50)), 0.75)
    # Across the track, the handle stays at the middle.
    assert_almost_equal(_dragged(Slider(0, 0, 1, _TRACK), Point(50, 0)), 0.5)


def test_a_slider_turned_at_an_angle_measures_along_its_track() raises -> None:
    var upright = Rectangle((0, 0), 220, 32)
    var turned = Rectangle((0, 0), 220, 32, rotation=PI / 6)
    var expected = _dragged(Slider(0, 0, 1, upright), Point(40, 10))
    assert_almost_equal(
        _dragged(Slider(0, 0, 1, turned), turned._from_local(Vector(40, 10))),
        expected,
    )


def test_a_turned_slider_draws_and_rings_its_handle_on_its_track() raises -> (
    None
):
    var canvas = _ringed(Slider(0, 0, 1, _TRACK))
    var ring = ColorScheme.light().primary
    # The handle, 20 wide, at 0: the bottom of the turned track.
    assert_equal(canvas.color_at((13, -100)), ring)
    assert_equal(canvas.color_at((-100, 13)), Color.WHITE)
    assert_equal(canvas.color_at((0, -100)), ColorScheme.light().primary)


def test_up_steps_a_slider_turned_a_quarter() raises -> None:
    var turned = Slider(0.5, 0, 1, _TRACK, step=0.1)
    assert_almost_equal(_keyed(turned.copy(), Key.UP).value, 0.6)
    assert_almost_equal(_keyed(turned.copy(), Key.DOWN).value, 0.4)
    # Right and left are across it now, so they leave it be.
    assert_almost_equal(_keyed(turned.copy(), Key.RIGHT).value, 0.5)


def test_right_steps_a_slider_turned_upside_down_towards_its_minimum() raises -> (
    None
):
    # Turned a half, its maximum is at the left, so the handle moves the
    # way the arrow points.
    var turned = Slider(
        0.5, 0, 1, Rectangle((0, 0), 220, 32, rotation=PI), step=0.1
    )
    assert_almost_equal(_keyed(turned.copy(), Key.RIGHT).value, 0.4)
    assert_almost_equal(_keyed(turned.copy(), Key.LEFT).value, 0.6)


def test_a_gamepad_steps_a_turned_slider_along_its_axis() raises -> None:
    var ui = UI()
    var slider = ui.add(Slider(0.5, 0, 1, _TRACK, step=0.1))
    var context = _away()
    connect_pad(context)
    var canvas = _canvas()
    ui.focus(slider)
    ui.update(context, canvas)
    next_frame(context)
    press_pad(context, GamepadButton.DPAD_UP)
    ui.update(context, canvas)
    assert_almost_equal(ui[slider].value, 0.6)
    assert_true(ui.is_focused(slider))


# Keys for turned tabs and choice groups


def test_up_selects_the_next_tab_of_tabs_turned_a_quarter() raises -> None:
    var tabs = Tabs(
        ["One", "Two", "Three"], Rectangle((0, 0), 240, 40, rotation=PI / 2)
    )
    assert_equal(_keyed(tabs.copy(), Key.UP).selected, 1)
    assert_equal(_keyed(tabs.copy(), Key.RIGHT).selected, 0)


def test_right_moves_a_quarter_turned_choice_group_on() raises -> None:
    # The options, top to bottom upright, run left to right turned.
    var group = ChoiceGroup(["A", "B", "C"], _CHOICES)
    assert_equal(_keyed(group.copy(), Key.RIGHT).selected, 1)
    assert_equal(_keyed(group.copy(), Key.DOWN).selected, 0)


# Text field and number field


def _caret_after_click(var field: TextField, at: Point) raises -> String:
    """The text before `field`'s caret after a click at `at`."""
    _click(field, at)
    return field.before_caret()


def test_a_click_in_a_turned_field_places_the_caret_there() raises -> None:
    # The text starts its padding in from the upright left end, which a
    # quarter turn puts at the bottom.
    var start = _caret_after_click(TextField("hello", _UP), Point(0, -88))
    assert_equal(start, "")
    # Partway along, at 30°, the caret lands where it does in the same place
    # on an upright field.
    var upright = Rectangle((0, 0), 200, 40)
    var turned = Rectangle((0, 0), 200, 40, rotation=PI / 6)
    var expected = _caret_after_click(
        TextField("hello", upright), Point(-70, 5)
    )
    assert_true(expected != "" and expected != "hello")
    assert_equal(
        _caret_after_click(
            TextField("hello", turned), turned._from_local(Vector(-70, 5))
        ),
        expected,
    )


def test_a_turned_fields_text_runs_along_it() raises -> None:
    var context = _away()
    var canvas = _canvas()
    var field = TextField(
        "WWWWWWWW", _UP, text_style=Style(text_color=Color.BLACK)
    )
    field.update(context, canvas)
    canvas.draw(field)
    assert_true(_inked(canvas, Point(0, -90), Vector(0, 1), 100) > 20)
    assert_equal(_inked(canvas, Point(21, -80), Vector(1, 0), 60), 0)


def test_a_turned_number_fields_buttons_step_it() raises -> None:
    # Its plus button's 40 square sits at the upright right end, now at the
    # top, centred at (0, 80); its minus button 48 below that.
    var number = NumberField(5, 0, 10, _UP)
    _click(number, Point(0, 80))
    assert_equal(number.value, 6)
    _click(number, Point(0, 32))
    _click(number, Point(0, 32))
    assert_equal(number.value, 4)


def test_up_still_steps_a_turned_number_field() raises -> None:
    # Its keys follow its text, not the screen: left and right move the
    # caret along the text, and up and down step the value.
    var number = NumberField(5, 0, 10, _UP)
    assert_equal(_keyed(number.copy(), Key.UP).value, 6)
    assert_equal(_keyed(number.copy(), Key.DOWN).value, 4)


# Dropdown


def test_a_turned_dropdowns_text_runs_along_it() raises -> None:
    var context = _away()
    var canvas = _canvas()
    var dropdown = Dropdown(
        ["WWWWWWWW"], _UP, field=Style(text_color=Color.BLACK)
    )
    dropdown.update(context, canvas)
    canvas.draw(dropdown)
    assert_true(_inked(canvas, Point(0, -90), Vector(0, 1), 100) > 20)
    assert_equal(_inked(canvas, Point(21, -80), Vector(1, 0), 60), 0)


def _item(dropdown: Dropdown, item: Int) -> Point:
    """The middle of `item` in `dropdown`'s open list, where it is drawn."""
    var list = dropdown._list_rect
    var top = list.height / 2 - _LIST_GAP
    var height = dropdown.rect.height
    return list._from_local(Vector(0, top - (Float64(item) + 0.5) * height))


def test_a_turned_dropdown_opens_below_in_its_own_frame() raises -> None:
    # Turned a quarter, its own "below" is to the right.
    var dropdown = Dropdown(
        ["A", "B", "C"], Rectangle((-60, 0), 200, 40, rotation=PI / 2)
    )
    _click(dropdown, Point(-60, 0))
    assert_true(dropdown.is_open())
    var list = dropdown._list_rect
    assert_true(list.position.x > -60)
    assert_almost_equal(list.position.y, 0, atol=1e-9)
    assert_almost_equal(list.rotation, PI / 2)


def test_a_turned_dropdown_picks_the_item_drawn_there() raises -> None:
    var turned = Rectangle((-60, 0), 200, 40, rotation=PI / 6)
    var dropdown = Dropdown(["A", "B", "C"], turned)
    _click(dropdown, turned.position)
    assert_true(dropdown.is_open())
    assert_almost_equal(dropdown._list_rect.rotation, PI / 6)
    _click(dropdown, _item(dropdown, 2))
    assert_equal(dropdown.selected, 2)
    assert_true(not dropdown.is_open())


def test_a_turned_dropdown_opens_above_when_below_sticks_out() raises -> None:
    # Near the right edge, its own "below" would run off the canvas.
    var dropdown = Dropdown(
        ["A", "B", "C"], Rectangle((100, 0), 200, 40, rotation=PI / 2)
    )
    _click(dropdown, Point(100, 0))
    assert_true(dropdown._list_rect.position.x < 100)


def test_the_arrow_along_a_turned_dropdown_marks_the_next_item() raises -> None:
    # Turned a quarter, its own "down" is to the right.
    var ui = UI()
    var dropdown = ui.add(
        Dropdown(["A", "B", "C"], Rectangle((-60, 0), 200, 40, rotation=PI / 2))
    )
    ui.focus(dropdown)
    var context = _away()
    var canvas = _canvas()
    ui.update(context, canvas)
    for key in [Key.ENTER, Key.RIGHT, Key.RIGHT, Key.LEFT, Key.ENTER]:
        next_frame(context)
        press_key(context, key)
        ui.update(context, canvas)
        context.input.keyboard._key_up(key)
    assert_equal(ui[dropdown].selected, 1)


# Picture


def test_a_turned_picture_in_a_ui_is_drawn_and_tipped_turned() raises -> None:
    # A red picture 200 x 40, turned a quarter: it stands upright, and its
    # tooltip shows where it is drawn, not where the upright one would be.
    var ui = UI()
    var picture = ui.add(
        Picture(Image.solid(4, 4, Color.RED), (0, 0), 200, 40, rotation=PI / 2)
    )
    ui.set_tooltip(picture, String("Picture"))
    var context = _away()
    point_at(context, (0, 90))
    var canvas = _canvas()
    ui.update(context, canvas)
    canvas.draw(ui)
    assert_equal(canvas.color_at((0, 90)), Color.RED)
    assert_equal(canvas.color_at((90, 0)), Color.WHITE)
    next_frame(context)
    context.time.real_elapsed = 1.0
    ui.update(context, canvas)
    assert_true(Bool(ui._tip))
    next_frame(context)
    point_at(context, (90, 0))
    context.time.real_elapsed = 2.0
    ui.update(context, canvas)
    next_frame(context)
    context.time.real_elapsed = 3.0
    ui.update(context, canvas)
    assert_true(not ui._tip)


# Layout


def _laid_out(mut ui: UI) raises:
    var context = _away()
    var canvas = _canvas()
    ui.update(context, canvas)


def _assert_near(got: Rectangle, expected: Rectangle) raises:
    assert_almost_equal(got.position.x, expected.position.x, atol=1e-9)
    assert_almost_equal(got.position.y, expected.position.y, atol=1e-9)
    assert_almost_equal(got.width, expected.width, atol=1e-9)
    assert_almost_equal(got.height, expected.height, atol=1e-9)
    assert_almost_equal(got.rotation, expected.rotation, atol=1e-9)


def test_a_turned_column_stacks_down_its_own_length() raises -> None:
    # 200 wide and 300 long upright, turned a quarter: its top is at the
    # left, so its buttons, 40 tall with 8 between, run from left to right.
    var ui = UI()
    var column = ui.add(Column(Rectangle((0, 0), 200, 300, rotation=PI / 2)))
    var first = ui.add(Button("One"), column)
    var second = ui.add(Button("Two"), column)
    _laid_out(ui)
    _assert_near(ui[first].rect, Rectangle((-130, 0), 200, 40, rotation=PI / 2))
    _assert_near(ui[second].rect, Rectangle((-82, 0), 200, 40, rotation=PI / 2))


def test_a_button_in_a_turned_column_is_clicked_where_it_is_drawn() raises -> (
    None
):
    var ui = UI()
    var column = ui.add(Column(Rectangle((0, 0), 200, 300, rotation=PI / 2)))
    _ = ui.add(Button("One"), column)
    var second = ui.add(Button("Two"), column)
    var context = _away()
    var canvas = _canvas()
    ui.update(context, canvas)
    next_frame(context)
    point_at(context, (-82, 60))  # along the second button, off its middle
    ui.update(context, canvas)
    assert_true(ui[second].is_hovered())


def _turned_by(panel: Rectangle, rect: Rectangle) -> Rectangle:
    """`rect`, laid out in the upright `panel`, turned with the turned one
    about its centre."""
    var moved = rect.copy()
    moved.position = panel._from_local(rect.position - panel.position)
    moved.rotation = rect.rotation + panel.rotation
    return moved^


struct _Board(Movable):
    """A panel holding a column, which holds a label and a row of two
    buttons and a picture: built upright or turned at the panel."""

    var ui: UI
    var label: WidgetHandle[Label]
    var buttons: List[WidgetHandle[Button]]
    var picture: WidgetHandle[Picture]

    def __init__(out self, panel: Rectangle) raises:
        self.ui = UI()
        var surface = self.ui.add(Panel(panel, padding=10))
        var column = self.ui.add(Column(), surface)
        self.label = self.ui.add(Label("Volume"), column)
        var row = self.ui.add(Row(), column)
        self.buttons = [
            self.ui.add(Button("Less"), row, width=0, grow=1),
            self.ui.add(Button("More"), row, width=0, grow=2),
        ]
        # with no size of its own, so the row places it
        self.picture = self.ui.add(
            Picture(Image.solid(4, 4, Color.RED), (0, 0), 0, 0),
            row,
            width=0,
            grow=1,
        )
        _laid_out(self.ui)


def test_everything_in_a_turned_panel_is_placed_turned_with_it() raises -> None:
    # Each widget lands where turning the upright layout about the panel's
    # centre puts it, however deep it is.
    var upright_panel = Rectangle((30, -20), 320, 160)
    var turned_panel = Rectangle((30, -20), 320, 160, rotation=PI / 6)
    var upright = _Board(upright_panel)
    var turned = _Board(turned_panel)

    _assert_near(
        turned.ui[turned.label].rect,
        _turned_by(turned_panel, upright.ui[upright.label].rect),
    )
    for i in range(2):
        _assert_near(
            turned.ui[turned.buttons[i]].rect,
            _turned_by(turned_panel, upright.ui[upright.buttons[i]].rect),
        )
    _assert_near(
        turned.ui[turned.picture].bounds(),
        _turned_by(turned_panel, upright.ui[upright.picture].bounds()),
    )


def test_a_turned_panel_turns_the_widgets_added_straight_onto_it() raises -> (
    None
):
    var upright_panel = Rectangle((30, -20), 320, 160)
    var turned_panel = Rectangle((30, -20), 320, 160, rotation=PI / 6)
    var upright = UI()
    var turned = UI()
    var upright_buttons = List[WidgetHandle[Button]]()
    var turned_buttons = List[WidgetHandle[Button]]()
    var upright_card = upright.add(Panel(upright_panel))
    var turned_card = turned.add(Panel(turned_panel))
    for name in ["A", "B"]:
        upright_buttons.append(upright.add(Button(name), upright_card))
        turned_buttons.append(turned.add(Button(name), turned_card))
    _laid_out(upright)
    _laid_out(turned)
    for i in range(2):
        _assert_near(
            turned[turned_buttons[i]].rect,
            _turned_by(turned_panel, upright[upright_buttons[i]].rect),
        )


def test_a_turned_panel_the_ui_sizes_stays_turned() raises -> None:
    # Given a place and a turn but no size, it fits round its column, keeps
    # its turn from frame to frame, and turns what it places with it.
    var ui = UI()
    var panel = ui.add(Panel(Rectangle((40, 30), 0, 0, rotation=PI / 6)))
    var column = ui.add(Column(), panel)
    var button = ui.add(Button("Buy"), column)
    _laid_out(ui)
    _laid_out(ui)
    var rect = ui[panel].rect
    assert_almost_equal(rect.position.x, 40.0, atol=1e-9)
    assert_almost_equal(rect.position.y, 30.0, atol=1e-9)
    assert_almost_equal(rect.rotation, PI / 6, atol=1e-9)
    assert_true(rect.width > 0 and rect.height > 0)
    assert_almost_equal(ui[button].rect.rotation, PI / 6, atol=1e-9)


def test_a_widget_placed_by_hand_turns_with_its_turned_panel() raises -> None:
    var ui = UI()
    var turned = Rectangle((300, 120), 240, 140, rotation=0.1)
    var sign = ui.add(Panel(turned))
    var close = ui.add(Button("x", Rectangle((105, 55), 24, 24)), sign)
    _laid_out(ui)
    _assert_near(
        ui[close].rect,
        _turned_by(turned, Rectangle((405, 175), 24, 24)),
    )


def test_a_rect_set_in_a_turned_panel_stays_there_then_turns() raises -> None:
    # Set on the canvas, it lands there, upright; turning the sign further
    # then turns it about the sign's centre by as much.
    var ui = UI()
    var sign = ui.add(Panel(Rectangle((300, 120), 240, 140, rotation=0.1)))
    var close = ui.add(Button("x", Rectangle((105, 55), 24, 24)), sign)
    _laid_out(ui)
    ui[close].rect = Rectangle((0, 0), 30, 30)
    _laid_out(ui)
    _assert_near(ui[close].rect, Rectangle((0, 0), 30, 30))
    ui[sign].rect.rotation = 0.3
    _laid_out(ui)
    _assert_near(
        ui[close].rect,
        _turned_by(
            Rectangle((300, 120), 240, 140, rotation=0.2),
            Rectangle((0, 0), 30, 30),
        ),
    )


def test_a_widget_placed_by_hand_turns_with_its_turned_column() raises -> None:
    # Its rect is measured from the column's centre, in its upright frame,
    # so it turns about that centre with the column.
    var ui = UI()
    var turned = Rectangle((20, 10), 200, 300, rotation=PI / 2)
    var column = ui.add(Column(turned))
    var own = Rectangle((50, 50), 80, 30)
    var button = ui.add(Button("Own", own), column)
    _laid_out(ui)
    _assert_near(
        ui[button].rect,
        Rectangle((20 - 50, 10 + 50), 80, 30, rotation=PI / 2),
    )


# Scroll area

# 200 x 100 upright, turned a quarter: its top is at the left. Its column of
# four buttons, 100 wide, 40 tall with 8 between, starts a ring's reach (4)
# below its top and is 12 narrower for the bar, so the buttons' middles are
# at (-6, 26), (-6, -22), (-6, -70) and (-6, -118) in its own frame; the
# window shows its frame from y = 50 down to -50, so C and D start hidden.
comptime _WINDOW = Rectangle((0, 0), 200, 100, rotation=PI / 2)


struct _Scroller(Movable):
    var ui: UI
    var window: WidgetHandle[ScrollArea]
    var buttons: List[WidgetHandle[Button]]

    def __init__(out self) raises:
        self.ui = UI()
        self.window = self.ui.add(ScrollArea(_WINDOW))
        var column = self.ui.add(Column(), self.window)
        self.buttons = []
        for name in ["A", "B", "C", "D"]:
            self.buttons.append(
                self.ui.add(
                    Button(name, style=Style(fill=Color.RED)),
                    column,
                    width=100,
                )
            )


def _in_window(x: Float64, y: Float64) -> Point:
    """The point at (x, y) in the turned window's own frame."""
    return _WINDOW._from_local(Vector(x, y))


def test_a_turned_scroll_areas_column_runs_along_it() raises -> None:
    var scroller = _Scroller()
    _laid_out(scroller.ui)
    for i in range(4):
        var rect = scroller.ui[scroller.buttons[i]].rect
        var expected = _in_window(-6, 26 - 48 * Float64(i))
        assert_almost_equal(rect.position.x, expected.x, atol=1e-9)
        assert_almost_equal(rect.position.y, expected.y, atol=1e-9)
        assert_almost_equal(rect.rotation, PI / 2)


def test_a_turned_scroll_area_shows_and_hits_only_its_window() raises -> None:
    var scroller = _Scroller()
    var context = _away()
    var canvas = _canvas()
    scroller.ui.update(context, canvas)
    canvas.draw(scroller.ui)
    # A shows; C, past the window's foot, is neither drawn nor hit.
    assert_equal(canvas.color_at(_in_window(-6, 26)), Color.RED)
    assert_equal(canvas.color_at(_in_window(-6, -70)), Color.WHITE)
    next_frame(context)
    point_at(context, _in_window(-6, -70))
    scroller.ui.update(context, canvas)
    assert_true(not scroller.ui[scroller.buttons[2]].is_hovered())
    next_frame(context)
    point_at(context, _in_window(-6, 26))
    scroller.ui.update(context, canvas)
    assert_true(scroller.ui[scroller.buttons[0]].is_hovered())


def test_the_wheel_scrolls_a_turned_scroll_area_along_it() raises -> None:
    var scroller = _Scroller()
    var context = _away()
    var canvas = _canvas()
    scroller.ui.update(context, canvas)
    next_frame(context)
    point_at(context, _in_window(-6, 0))
    context.input.mouse._scroll(Vector(0, -1))  # towards you: down the column
    scroller.ui.update(context, canvas)
    assert_true(scroller.ui[scroller.window].offset > 0)
    # C moved up its own frame, towards the window, not across it.
    var c = _WINDOW._to_local(scroller.ui[scroller.buttons[2]].rect.position)
    assert_almost_equal(c.x, -6, atol=1e-9)
    assert_true(c.y > -70)


def test_dragging_a_turned_scroll_areas_thumb_scrolls_it() raises -> None:
    # The thumb runs down the bar, 12 wide at the window's right edge, from
    # its top, inset by half the bar.
    var scroller = _Scroller()
    var context = _away()
    var canvas = _canvas()
    scroller.ui.update(context, canvas)
    var grab = _in_window(94, 40)
    next_frame(context)
    point_at(context, grab)
    scroller.ui.update(context, canvas)
    next_frame(context)
    press(context, grab)
    scroller.ui.update(context, canvas)
    next_frame(context)
    point_at(context, _in_window(94, 20))  # 20 down its own frame
    scroller.ui.update(context, canvas)
    assert_true(scroller.ui[scroller.window].offset > 0)
    next_frame(context)
    # Back to where it was taken, though beside the bar: only how far
    # along the bar counts.
    point_at(context, _in_window(74, 40))
    scroller.ui.update(context, canvas)
    assert_equal(scroller.ui[scroller.window].offset, 0)


def test_focus_brings_a_widget_into_a_turned_scroll_areas_view() raises -> None:
    var scroller = _Scroller()
    _laid_out(scroller.ui)
    scroller.ui.focus(scroller.buttons[3])
    _laid_out(scroller.ui)
    var d = scroller.ui[scroller.buttons[3]].rect
    var placed = _WINDOW._to_local(d.position)
    # D's foot, and its ring's reach, sit at the window's foot.
    assert_almost_equal(placed.y - 20 - 4, -50, atol=1e-9)
    assert_almost_equal(placed.x, -6, atol=1e-9)


# Navigation and tooltips


def _tipped(var button: Button) raises -> UI:
    """`button` alone in a `UI`, its tooltip shown after the pointer rested
    on it."""
    var ui = UI()
    var handle = ui.add(button^)
    ui.set_tooltip(handle, String("Button: a tip"))
    var context = _away()
    point_at(context, ui[handle].rect.position)
    var canvas = _canvas()
    ui.update(context, canvas)
    next_frame(context)
    context.time.real_elapsed = 1.0
    ui.update(context, canvas)
    return ui^


def test_a_turned_buttons_tooltip_turns_with_it_below_it() raises -> None:
    # Below the button in its own frame, which a quarter turn puts at its
    # right on the screen.
    var ui = _tipped(Button("Up", _UP))
    assert_true(Bool(ui._tip))
    var tip = ui._tip.value().rect
    assert_almost_equal(tip.rotation, PI / 2)
    assert_almost_equal(tip.position.y, 0, atol=1e-9)
    assert_true(tip.position.x > 20 + 6)


def test_a_turned_tooltip_goes_above_where_below_leaves_the_canvas() raises -> (
    None
):
    # Near the canvas's right edge, its own "below" would run off it.
    var ui = _tipped(
        Button("Up", Rectangle((120, 0), 200, 40, rotation=PI / 2))
    )
    var tip = ui._tip.value().rect
    assert_true(tip.position.x < 120)
    assert_almost_equal(tip.rotation, PI / 2)


def test_a_turned_tooltips_text_runs_along_its_box() raises -> None:
    # The light text on the dark box runs along the box's own length, and
    # not across it, wherever the box is turned.
    var ui = UI()
    var button = ui.add(Button("Up", _UP))
    ui.set_tooltip(button, String("WWWWWWWWWWWW"))
    var context = _away()
    point_at(context, (0, 0))
    var canvas = _canvas()
    ui.update(context, canvas)
    next_frame(context)
    context.time.real_elapsed = 1.0
    ui.update(context, canvas)
    canvas.draw(ui)
    var tip = ui._tip.value().rect
    assert_almost_equal(tip.rotation, PI / 2)
    var along = 0
    var half = Int(tip.width / 2) - 10
    for i in range(-half, half + 1):
        var p = tip._from_local(Vector(Float64(i), 0))
        if canvas.color_at(p).luminance() > 0.5:
            along += 1
    var across = 0
    var side = Int(tip.height / 2) - 2
    for i in range(-side, side + 1):
        var p = tip._from_local(Vector(Float64(i), Float64(i)))
        if canvas.color_at(p).luminance() > 0.5:
            across += 1
    assert_true(along > 15)
    assert_true(across < along / 3)


def test_an_arrow_moves_focus_along_a_turned_column_as_it_looks() raises -> (
    None
):
    # Turned a quarter, the column's buttons run left to right on screen.
    var ui = UI()
    var column = ui.add(Column(Rectangle((0, 0), 200, 300, rotation=PI / 2)))
    var first = ui.add(Button("One"), column)
    var second = ui.add(Button("Two"), column)
    ui.focus(first)
    var context = _away()
    var canvas = _canvas()
    ui.update(context, canvas)
    next_frame(context)
    press_key(context, Key.RIGHT)
    ui.update(context, canvas)
    assert_true(ui.is_focused(second))


def test_a_slider_in_a_turned_column_rings_its_turned_handle() raises -> None:
    var ui = UI()
    var column = ui.add(Column(Rectangle((0, 0), 300, 300, rotation=PI / 2)))
    var slider = ui.add(Slider(0, 0, 1), column)
    ui.focus(slider)
    _laid_out(ui)
    var ring = ui._describe(ui._focused.value()).ring.value()
    var track = ui[slider].rect
    assert_almost_equal(ring.rotation, PI / 2)
    # On the track's middle line, at its value-0 end.
    var along = track._to_local(ring.position)
    assert_almost_equal(along.y, 0, atol=1e-9)
    assert_true(along.x < -100)


# Every widget

# The same 200 x 40 rect upright, for drawing under a turn instead.
comptime _FLAT = Rectangle((0, 0), 200, 40)


def _drawn_in_ui[
    W: Copyable
](var widget: W, at: Point, turn: Transform) raises -> Canvas:
    """`widget` alone in a `UI`, focused with its ring shown and the pointer
    at `at`, updated and drawn under `turn`."""
    var ui = UI()
    var handle = ui.add(widget^)
    ui.focus(handle)
    var context = _away()
    var canvas = _canvas()
    ui.update(context, canvas)
    next_frame(context)
    point_at(context, at)
    with canvas.transform(turn):
        ui.update(context, canvas)
        canvas.draw(ui)
    return canvas^


def _assert_turns_whole[W: Copyable](flat: W, turned: W, at: Point) raises:
    """A widget given the turned rect `_UP` looks exactly as the same
    widget given the upright `_FLAT` and drawn turned a quarter, its ring
    and hover included: the pointer at `at`, a point in its upright frame,
    turned with it."""
    var quarter = Transform(rotation=PI / 2)
    var pointer = quarter.apply(at)
    var expected = _drawn_in_ui(flat.copy(), pointer, quarter)
    var actual = _drawn_in_ui(turned.copy(), pointer, Transform())
    for y in range(-150, 150):
        for x in range(-150, 150):
            assert_equal(
                actual.color_at((x, y)),
                expected.color_at((x, y)),
                String("at ", Point(x, y)),
            )


def test_every_widget_turns_whole() raises -> None:
    var at = Point(-90, 0)  # near its upright left end
    _assert_turns_whole(Button("Go", _FLAT), Button("Go", _UP), at)
    _assert_turns_whole(Checkbox("Box", _FLAT), Checkbox("Box", _UP), at)
    _assert_turns_whole(Switch("On", _FLAT), Switch("On", _UP), at)
    _assert_turns_whole(
        ChoiceGroup(["A", "B"], _FLAT), ChoiceGroup(["A", "B"], _UP), at
    )
    _assert_turns_whole(Tabs(["A", "B"], _FLAT), Tabs(["A", "B"], _UP), at)
    _assert_turns_whole(Slider(0.5, 0, 1, _FLAT), Slider(0.5, 0, 1, _UP), at)
    _assert_turns_whole(
        TextField("Name", _FLAT),
        TextField("Name", _UP),
        at,
    )
    _assert_turns_whole(
        NumberField(3, 0, 9, _FLAT), NumberField(3, 0, 9, _UP), at
    )
    _assert_turns_whole(
        Dropdown(["A", "B"], _FLAT), Dropdown(["A", "B"], _UP), at
    )
    _assert_turns_whole(Label("Text", _FLAT), Label("Text", _UP), at)
    _assert_turns_whole(Panel(_FLAT), Panel(_UP), at)
    _assert_turns_whole(ProgressBar(0.5, _FLAT), ProgressBar(0.5, _UP), at)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
