"""`Tabs`: selecting by a click, the arrows, and a gamepad, the indicator,
and the pages they show."""
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from _input import (
    connect_pad,
    next_frame,
    point_at,
    press,
    press_key,
    press_pad,
    release,
)

comptime _RECT = Rectangle((0, 0), 300, 40)
"""Three tabs, 100 wide each: their middles 100 left of the centre, at it,
and 100 right of it."""


def _tabs() -> Tabs:
    return Tabs(["General", "Audio", "Video"], _RECT)


def _click(mut tabs: Tabs, mut app: App, at: Point) raises:
    var canvas = Canvas(400, 300)
    next_frame(app)
    point_at(app, at)
    press(app, at)
    tabs.update(app, canvas)
    next_frame(app)
    release(app, at)
    tabs.update(app, canvas)


def test_a_click_on_a_tab_selects_it() raises -> None:
    var tabs = _tabs()
    var app = App()
    _click(tabs, app, (100, 0))
    assert_equal(tabs.selected, 2)
    assert_true(tabs.just_changed())
    assert_equal(tabs.selected_text(), "Video")


def test_the_arrows_and_a_gamepad_move_the_selection() raises -> None:
    var ui = UI()
    var tabs = ui.add(_tabs())
    ui.focus(tabs)
    var app = App()
    point_at(app, (300, 300))
    connect_pad(app)
    var canvas = Canvas(400, 300)
    var keys = [Key.RIGHT, Key.RIGHT, Key.RIGHT, Key.LEFT]
    var expected = [1, 2, 2, 1]  # stopping at the last tab
    for i in range(len(keys)):
        next_frame(app)
        press_key(app, keys[i])
        ui.update(app, canvas)
        app.input._key_up(keys[i])
        assert_equal(ui[tabs].selected, expected[i])
        assert_true(ui.is_focused(tabs))
    next_frame(app)
    press_pad(app, Gamepad.DPAD_LEFT)
    ui.update(app, canvas)
    assert_equal(ui[tabs].selected, 0)
    assert_true(ui[tabs].just_changed())


def test_the_selected_tab_has_the_indicator() raises -> None:
    var colors = ColorScheme.light()
    var tabs = _tabs()
    var app = App()
    point_at(app, (300, 300))
    var canvas = Canvas(400, 300, antialiasing=Antialiasing.OFF)
    canvas.background(Color.WHITE)
    tabs.update(app, canvas)
    canvas.draw(tabs)
    assert_equal(canvas.color_at((-100, -19)), colors.primary)
    assert_equal(canvas.color_at((0, -18)), Color.WHITE)
    # the divider runs beneath every tab, under the indicator
    assert_equal(canvas.color_at((0, -19.5)), colors.outline_variant)
    assert_equal(canvas.color_at((-100, -19.5)), colors.primary)


def test_the_divider_takes_its_own_style() raises -> None:
    var tabs = Tabs(["A", "B", "C"], _RECT, divider=Style(stroke_enabled=False))
    var app = App()
    point_at(app, (300, 300))
    var canvas = Canvas(400, 300, antialiasing=Antialiasing.OFF)
    canvas.background(Color.WHITE)
    tabs.update(app, canvas)
    canvas.draw(tabs)
    assert_equal(canvas.color_at((0, -19.5)), Color.WHITE)


def _settings(
    mut ui: UI,
) -> Tuple[
    WidgetHandle[Tabs],
    WidgetHandle[Column],
    WidgetHandle[Button],
    WidgetHandle[Slider],
]:
    """Tabs at the top of a card, General and Audio, each with a page: the
    strip from 104 down to 64, and a page from 56 down."""
    var card = ui.add(Panel(Rectangle((0, 0), 320, 240)))
    var tabs = ui.add(Tabs(["General", "Audio"]), card)
    var general = ui.add(Column(), tabs, page=0)
    var name = ui.add(Button("Name"), general)
    var audio = ui.add(Column(), tabs, page=1)
    var volume = ui.add(Slider(0.5, 0, 1), audio)
    return (tabs, general, name, volume)


def test_the_selected_tabs_page_shows_a_gap_beneath_them() raises -> None:
    var ui = UI()
    var settings = _settings(ui)
    var app = App()
    point_at(app, (300, 300))
    var canvas = Canvas(400, 300)
    ui.update(app, canvas)
    assert_equal(ui[settings[0]].rect.top(), 104)
    assert_equal(ui[settings[0]].rect.bottom(), 64)
    assert_equal(ui[settings[2]].rect.top(), 56)
    assert_false(ui._hidden(settings[2]._index))
    assert_true(ui._hidden(settings[3]._index))


def test_a_click_on_a_tab_shows_its_page_in_the_same_frame() raises -> None:
    var ui = UI()
    var settings = _settings(ui)
    var app = App()
    var canvas = Canvas(400, 300)
    var audio = Point(72, 84)
    point_at(app, audio)
    press(app, audio)
    ui.update(app, canvas)
    next_frame(app)
    release(app, audio)
    ui.update(app, canvas)
    assert_true(ui[settings[0]].just_changed())
    assert_true(ui._hidden(settings[2]._index))
    assert_false(ui._hidden(settings[3]._index))
    assert_equal(ui[settings[3]].rect.top(), 56)  # in the page's place


def test_selecting_a_tab_in_code_shows_its_page() raises -> None:
    var ui = UI()
    var settings = _settings(ui)
    var app = App()
    point_at(app, (300, 300))
    var canvas = Canvas(400, 300)
    ui.update(app, canvas)
    ui[settings[0]].selected = 1
    next_frame(app)
    ui.update(app, canvas)
    assert_false(ui._hidden(settings[3]._index))


def test_a_page_belongs_to_its_tabs() raises -> None:
    var ui = UI()
    var settings = _settings(ui)
    var app = App()
    point_at(app, (300, 300))
    var canvas = Canvas(400, 300)
    ui.hide(settings[0])
    ui.update(app, canvas)
    assert_true(ui._hidden(settings[2]._index))
    ui.show(settings[0])
    ui.hide(settings[1])  # hidden by hand: stays so while selected
    next_frame(app)
    ui.update(app, canvas)
    assert_true(ui._hidden(settings[2]._index))
    ui.remove(settings[0])
    assert_true(ui._nodes[settings[2]._index].removed)


def test_a_page_without_a_tooltip_shows_what_the_tabs_are_in() raises -> None:
    var ui = UI()
    var card = ui.add(Panel(Rectangle((0, 0), 320, 240)))
    ui.set_tooltip(card, String("Settings"))
    var tabs = ui.add(Tabs(["General"]), card)
    ui.set_tooltip(tabs, String("Pick a page"))
    var page = ui.add(Column(), tabs, page=0)
    assert_equal(ui._tooltip_of(page._index).value(), card._index)


def test_top_level_tabs_with_pages_stay_where_they_are() raises -> None:
    var ui = UI()
    var tabs = ui.add(Tabs(["General", "Audio"]))
    var name = ui.add(Button("Name"), tabs, page=0)
    var tall = ui.add(Column(), tabs, page=1)
    for _ in range(3):
        _ = ui.add(Slider(0.5, 0, 1), tall)
    var app = App()
    point_at(app, (300, 300))
    var canvas = Canvas(400, 300)
    for _ in range(3):
        ui.update(app, canvas)
        next_frame(app)
        assert_equal(ui[tabs].rect.position, Point(0, 0))
        assert_equal(ui[tabs].rect.height, 40)
        assert_equal(ui[name].rect.top(), -28)  # a gap beneath the strip
    ui[tabs].selected = 1  # a taller page leaves the strip where it is
    ui.update(app, canvas)
    assert_equal(ui[tabs].rect.position, Point(0, 0))
    ui[tabs].rect.position = Point(20, 60)
    for _ in range(2):
        ui.update(app, canvas)
        next_frame(app)
        assert_equal(ui[tabs].rect.position, Point(20, 60))
        assert_equal(ui[tall].rect.top(), 32)


def test_a_click_on_the_far_edge_selects_the_last_tab() raises -> None:
    var tabs = Tabs(["A", "B", "C"], _RECT, tab=Style(corner_radius=0))
    var app = App()
    _click(tabs, app, (150, 0))
    assert_equal(tabs.selected, 2)


def test_focus_reaches_a_page_selected_in_the_same_frame() raises -> None:
    var ui = UI()
    var settings = _settings(ui)
    var app = App()
    point_at(app, (300, 300))
    var canvas = Canvas(400, 300)
    ui.update(app, canvas)
    ui[settings[0]].selected = 1
    ui.focus(settings[2])  # on the page being left
    assert_false(ui.is_focused(settings[2]))
    ui.focus(settings[3])
    assert_true(ui.is_focused(settings[3]))
    next_frame(app)
    ui.update(app, canvas)
    assert_true(ui.is_focused(settings[3]))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
