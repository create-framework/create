"""The font widgets draw their text in: the canvas's, the `UI`'s, or the one
their own style names."""
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *

comptime _WIDE = "MMMMMMMM"


def _other() raises -> Font:
    """A font that isn't the packaged one. Its letters needn't differ: each
    font loaded is a font of its own."""
    return Font.load("../../src/create/text/fonts/NotoSansSymbols.ttf")


def _same(a: Optional[Font], b: Font) -> Bool:
    return Bool(a) and a.value()._id == b._id


def test_a_widget_on_its_own_takes_the_canvas_font() raises -> None:
    var app = App()
    var canvas = Canvas(300, 200)
    var font = _other()
    var rect = Rectangle((0, 0), 200, 40)
    var button = Button(_WIDE, rect)
    button.update(app, canvas)
    assert_false(Bool(button._look[].text.font))  # the packaged font
    canvas.font(font)
    var label = Label(_WIDE, rect)
    var field = TextField(_WIDE, rect)
    button.update(app, canvas)
    label.update(app, canvas)
    field.update(app, canvas)
    assert_true(_same(button._look[].text.font, font))
    assert_true(_same(label._look[].font, font))
    assert_true(_same(field._look[].typed.font, font))


def test_a_ui_takes_the_canvas_font_or_its_own() raises -> None:
    var app = App()
    var canvas = Canvas(300, 200)
    var canvas_font = _other()
    var ui_font = _other()
    var ui = UI()
    var tick = ui.add(Checkbox("Sound"))
    canvas.font(canvas_font)
    ui.update(app, canvas)
    assert_true(_same(ui[tick]._look[].text.font, canvas_font))
    assert_true(_same(ui.font(), canvas_font))
    ui.set_font(ui_font)
    ui.update(app, canvas)
    assert_true(_same(ui[tick]._look[].text.font, ui_font))
    ui.set_font(None)
    ui.update(app, canvas)
    assert_true(_same(ui.font(), canvas_font))


def test_a_style_names_a_font_over_the_ui_font() raises -> None:
    var app = App()
    var canvas = Canvas(300, 200)
    var own = _other()
    var ui = UI()
    ui.set_font(_other())
    var play = ui.add(Button("Play", style=Style(font=own)))
    ui.update(app, canvas)
    assert_true(_same(ui[play]._look[].text.font, own))


def test_a_widget_is_sized_by_the_font_it_draws_in() raises -> None:
    var app = App()
    var canvas = Canvas(300, 200)
    var ui = UI()
    var label = ui.add(Label(_WIDE))
    ui.set_font(Font.load("../../src/create/text/fonts/NotoSansSymbols.ttf"))
    ui.update(app, canvas)
    with canvas.style(font=ui.font().value(), font_size=16):
        assert_equal(ui[label].rect.width, canvas.text_width(_WIDE))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
