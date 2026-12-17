"""The widget tree: handles reach its widgets, one `update` and one
`canvas.draw` run them all, only the topmost under the pointer reacts, and
the look is shared and passed down from a panel to what sits on it."""
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create.ui._theme import _Styles
from _input import next_frame, point_at, press, release


def _canvas() raises -> Canvas:
    return Canvas(300, 200, antialiasing=Antialiasing.OFF)


def test_a_handle_reaches_its_widget() raises -> None:
    var ui = UI()
    var play = ui.add(Button("Play", Rectangle((0, 0), 100, 40)))
    var volume = ui.add(Slider(0.5, 0, 1, Rectangle((0, -60), 200, 32)))
    assert_equal(ui[play].text, "Play")
    ui[play].text = "Go"
    ui[volume].value = 0.25
    assert_equal(ui[play].text, "Go")
    assert_equal(ui[volume].value, 0.25)


def test_a_handle_prints_where_its_widget_is() raises -> None:
    var ui = UI()
    var first = ui.add(Button("Play"))
    assert_equal(String(first), "WidgetHandle(index=0, generation=0)")
    # A widget added where a removed one was prints another generation.
    ui.remove(first)
    var second = ui.add(Button("Quit"))
    assert_equal(String(second), "WidgetHandle(index=0, generation=1)")


def test_a_click_reaches_a_button_in_the_tree() raises -> None:
    var ui = UI()
    var play = ui.add(Button("Play", Rectangle((0, 0), 100, 40)))
    var app = App()
    var canvas = _canvas()
    point_at(app, (0, 0))
    press(app, (0, 0))
    ui.update(app, canvas)
    next_frame(app)
    release(app, (0, 0))
    ui.update(app, canvas)
    assert_true(ui[play].just_released())


def test_only_the_topmost_of_two_overlapping_buttons_is_hovered() raises -> (
    None
):
    var ui = UI()
    var below = ui.add(Button("Below", Rectangle((0, 0), 100, 40)))
    var above = ui.add(Button("Above", Rectangle((30, 0), 100, 40)))
    var app = App()
    var canvas = _canvas()
    point_at(app, (10, 0))  # over both
    ui.update(app, canvas)
    assert_true(ui[above].is_hovered())
    assert_false(ui[below].is_hovered())
    point_at(app, (-40, 0))  # over the one below alone
    ui.update(app, canvas)
    assert_true(ui[below].is_hovered())


def test_a_panel_covers_what_is_beneath_it_and_text_does_not() raises -> None:
    var ui = UI()
    var under = ui.add(Button("Under", Rectangle((0, 0), 100, 40)))
    _ = ui.add(Label("Text", Rectangle((0, 0), 100, 40)))
    var app = App()
    var canvas = _canvas()
    point_at(app, (0, 0))
    ui.update(app, canvas)
    assert_true(ui[under].is_hovered())  # through the label
    _ = ui.add(Panel(Rectangle((0, 0), 200, 100)))
    ui.update(app, canvas)
    assert_false(ui[under].is_hovered())  # under the panel


def test_a_widget_in_a_panel_is_drawn_on_it_and_hovered() raises -> None:
    var ui = UI()
    var card = ui.add(Panel(Rectangle((0, 0), 200, 100)))
    var ok = ui.add(Button("OK", Rectangle((0, 0), 80, 40)), card)
    var app = App()
    var canvas = _canvas()
    point_at(app, (0, 0))
    ui.update(app, canvas)
    assert_true(ui[ok].is_hovered())
    canvas.draw(ui)
    assert_true(
        canvas.color_at((-35, 0)) != ColorScheme.light().surface_container
    )


def test_text_on_a_dark_panel_takes_its_content_color() raises -> None:
    var ui = UI()
    var card = ui.add(
        Panel(Rectangle((0, 0), 200, 100), style=Style(fill=Color.BLACK))
    )
    _ = ui.add(Label("Hi", Rectangle((0, 0), 100, 40), Align.CENTER), card)
    var app = App()
    point_at(app, (140, 90))
    var canvas = _canvas()
    ui.update(app, canvas)
    canvas.draw(ui)
    var lightest = 0
    for x in range(-15, 15):
        lightest = max(lightest, Int(canvas.color_at((Float64(x), 0.0)).red))
    assert_true(lightest > 200)


def test_the_shared_style_and_colors_reach_every_widget() raises -> None:
    var ui = UI()
    ui.set_style(button=Style(fill=Color.RED))
    _ = ui.add(Button("A", Rectangle((-60, 0), 80, 40)))
    _ = ui.add(
        Button("B", Rectangle((60, 0), 80, 40), style=Style(fill=Color.BLUE))
    )
    var app = App()
    point_at(app, (140, 90))
    var canvas = _canvas()
    ui.update(app, canvas)
    canvas.draw(ui)
    assert_equal(canvas.color_at((-95, 0)), Color.RED)
    assert_equal(canvas.color_at((25, 0)), Color.BLUE)  # its own style wins
    ui.set_color_scheme(ColorScheme.dark())
    ui.set_style(button=Style())  # cleared
    var dark = _canvas()
    ui.update(app, dark)
    dark.draw(ui)
    assert_equal(dark.color_at((-95, 0)), ColorScheme.dark().primary)


def test_it_follows_the_canvas_colours_unless_given_its_own() raises -> None:
    var ui = UI()
    _ = ui.add(Button("A", Rectangle((0, 0), 80, 40)))
    var app = App()
    point_at(app, (140, 90))
    var canvas = _canvas()
    canvas.set_color_scheme(ColorScheme.dark())
    ui.update(app, canvas)
    canvas.draw(ui)
    assert_equal(canvas.color_at((-35, 0)), ColorScheme.dark().primary)
    assert_equal(ui.color_scheme().primary, ColorScheme.dark().primary)
    ui.set_color_scheme(ColorScheme.light())  # its own, whatever the canvas's
    var light = _canvas()
    light.set_color_scheme(ColorScheme.dark())
    ui.update(app, light)
    light.draw(ui)
    assert_equal(light.color_at((-35, 0)), ColorScheme.light().primary)
    ui.set_color_scheme(None)  # the canvas's again
    assert_equal(ui.color_scheme().primary, ColorScheme.dark().primary)


def test_under_a_camera_the_tree_is_hit_where_it_is_drawn() raises -> None:
    var ui = UI()
    var play = ui.add(Button("Play", Rectangle((300, 0), 100, 40)))
    var app = App()
    var canvas = _canvas()
    canvas.set_camera(Camera(Point(300, 0)))
    point_at(app, (0, 0))
    ui.update(app, canvas)
    assert_true(ui[play].is_hovered())


def test_one_update_and_draw_run_every_kind_of_widget() raises -> None:
    var ui = UI()
    var card = ui.add(Panel(Rectangle((0, 0), 280, 190)))
    _ = ui.add(Label("Settings", Rectangle((0, 80), 260, 24)), card)
    var name = ui.add(TextField(rect=Rectangle((0, 45), 260, 32)), card)
    _ = ui.add(Slider(0.5, 0, 1, Rectangle((0, 10), 260, 32)), card)
    var music = ui.add(Checkbox("Music", Rectangle((0, -25), 260, 32)), card)
    _ = ui.add(Button("OK", Rectangle((0, -60), 100, 32)), card)
    _ = ui.add(Picture(Image.solid(4, 4, Color.RED), (120, -80)), card)
    var app = App()
    var canvas = _canvas()
    point_at(app, (-100, -25))
    press(app, (-100, -25))
    release(app, (-100, -25))
    ui.update(app, canvas)
    canvas.draw(ui)
    assert_true(ui[music].checked)
    assert_false(ui[name].is_focused())
    assert_equal(canvas.color_at((120, -80)), Color.RED)


def test_get_reads_several_widgets_in_one_expression() raises -> None:
    var ui = UI()
    var x = ui.add(Slider(3, 0, 10, Rectangle((0, 0), 200, 32)))
    var y = ui.add(Slider(4, 0, 10, Rectangle((0, -40), 200, 32)))
    assert_equal(Vector(ui.get(x).value, ui.get(y).value), Vector(3, 4))
    var copy = ui.get(x)
    copy.value = 9
    assert_equal(ui[x].value, 3.0)  # a copy: the UI's widget is unchanged


def test_each_style_call_keeps_the_kinds_it_leaves_out() raises -> None:
    var ui = UI()
    ui.set_style(button=Style(fill=Color.RED))
    ui.set_style(label=Style(font_size=30))
    assert_equal(ui._styles[][_Styles.BUTTON].fill(), Color.RED)
    assert_equal(ui._styles[][_Styles.LABEL].font_size().value(), 30.0)
    ui.set_style(button=Style())
    assert_false(Bool(ui._styles[][_Styles.BUTTON].fill()))
    assert_equal(ui._styles[][_Styles.LABEL].font_size().value(), 30.0)


def test_a_handle_belongs_to_the_ui_that_made_it() raises -> None:
    var first = UI()
    var second = UI()
    var a = first.add(Button("A", Rectangle((0, 0), 100, 40)))
    var b = second.add(Button("B", Rectangle((0, 0), 100, 40)))
    assert_equal(a._index, b._index)  # the same place in each
    assert_true(a != b)  # but each its own tree's
    var moved = first^  # a moved UI keeps its handles
    assert_equal(moved[a].text, "A")


def test_the_verbs_switch_what_is_visible_and_enabled_read_back() raises -> (
    None
):
    var ui = UI()
    var play = ui.add(Button("Play", Rectangle((0, 0), 100, 40)))
    ui.hide(play)
    assert_false(ui.is_visible(play))
    ui.show(play)
    assert_true(ui.is_visible(play))
    ui.disable(play)
    assert_false(ui.is_enabled(play))
    ui.enable(play)
    assert_true(ui.is_enabled(play))


def test_a_hidden_widget_shown_again_reacts_again() raises -> None:
    var ui = UI()
    var play = ui.add(Button("Play", Rectangle((0, 0), 100, 40)))
    var app = App()
    var canvas = _canvas()
    point_at(app, (0, 0))
    ui.hide(play)
    ui.update(app, canvas)
    assert_false(ui[play].is_hovered())
    ui.show(play)
    next_frame(app)
    ui.update(app, canvas)
    assert_true(ui[play].is_hovered())


def test_a_picture_in_a_disabled_part_of_the_tree_is_faded() raises -> None:
    # The picture is in a row in a disabled column: the fade reaches it
    # through both.
    var ui = UI()
    var column = ui.add(Column(Rectangle((-60, 0), 100, 100)))
    var row = ui.add(Row(Rectangle((0, 0), 100, 100)), column)
    _ = ui.add(Picture(Image.solid(4, 4, Color.RED), (0, 0), 40, 40), row)
    _ = ui.add(Picture(Image.solid(4, 4, Color.RED), (60, 0), 40, 40))
    ui.disable(column)
    var app = App()
    var canvas = _canvas()
    ui.update(app, canvas)
    canvas.draw(ui)
    var faded = canvas.color_at((-60, 0))
    assert_true(faded.alpha > 0 and faded.alpha < 255)  # drawn, but see-through
    assert_equal(canvas.color_at((60, 0)), Color.RED)


def test_a_picture_in_a_ui_ignores_the_canvas_style() raises -> None:
    var ui = UI()
    _ = ui.add(Picture(Image.solid(4, 4, Color.RED), (0, 0), 40, 40))
    var app = App()
    var canvas = _canvas()
    canvas.tint(Color.BLUE)
    canvas.opacity(0.5)
    ui.update(app, canvas)
    canvas.draw(ui)
    assert_equal(canvas.color_at((0, 0)), Color.RED)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
