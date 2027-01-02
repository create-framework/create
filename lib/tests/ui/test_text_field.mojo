"""`TextField` as a value: a click gives it focus, typing reaches only the
field with focus, Enter submits, and it takes typed text while it has
focus, with no `UI`."""
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from _input import next_frame, point_at, press, press_key, release

comptime _FIRST = Rectangle((0, 40), 300, 40)
comptime _SECOND = Rectangle((0, -40), 300, 40)
comptime _TOP_EDGE = Point(0.0, 59.5)
"""On the first field's outline, along its top."""


struct _Form:
    """Two standalone text fields."""

    var app: App
    var fields: List[TextField]

    def __init__(out self):
        self.app = App()
        self.fields = [TextField(rect=_FIRST), TextField(rect=_SECOND)]

    def frame(mut self) raises:
        var canvas = Canvas(400, 200)
        for ref field in self.fields:
            field.update(self.app, canvas)
            canvas.draw(field)

    def click(mut self, at: Point) raises:
        next_frame(self.app)
        point_at(self.app, at)
        press(self.app, at)
        release(self.app, at)
        self.frame()

    def type(mut self, text: String) raises:
        next_frame(self.app)
        self.app.input._type_text(text)
        self.frame()

    def key(mut self, key: Key) raises:
        next_frame(self.app)
        press_key(self.app, key)
        self.frame()


def test_typing_reaches_only_the_focused_field() raises -> None:
    var form = _Form()
    form.frame()
    form.click(_FIRST.position)
    form.type("ab")
    assert_equal(form.fields[0].text(), "ab")
    assert_equal(form.fields[1].text(), "")
    assert_true(form.fields[0].just_changed())
    form.click(_SECOND.position)  # clicking one unfocuses the other
    assert_false(form.fields[0].is_focused())
    assert_true(form.fields[1].is_focused())
    form.type("c")
    assert_equal(form.fields[0].text(), "ab")
    assert_equal(form.fields[1].text(), "c")
    assert_false(form.fields[0].just_changed())


def test_enter_submits_the_focused_field() raises -> None:
    var form = _Form()
    form.click(_FIRST.position)
    form.type("ok")
    form.key(Key.ENTER)
    assert_true(form.fields[0].just_submitted())
    assert_false(form.fields[1].just_submitted())
    assert_equal(form.fields[0].text(), "ok")
    next_frame(form.app)
    form.frame()
    assert_false(form.fields[0].just_submitted())


def test_the_keypads_enter_submits_the_focused_field() raises -> None:
    var form = _Form()
    form.click(_FIRST.position)
    form.type("ok")
    form.key(Key.NUMPAD_ENTER)
    assert_true(form.fields[0].just_submitted())
    assert_false(form.fields[1].just_submitted())
    assert_equal(form.fields[0].text(), "ok")


def test_a_click_elsewhere_or_escape_takes_focus_away() raises -> None:
    var form = _Form()
    form.click(_FIRST.position)
    form.click((0, 95))  # nowhere
    assert_false(form.fields[0].is_focused())
    form.click(_FIRST.position)
    form.key(Key.ESCAPE)
    assert_false(form.fields[0].is_focused())


def test_a_click_places_the_caret() raises -> None:
    var form = _Form()
    form.fields[0].set_text("hello")
    form.frame()
    assert_false(form.fields[0].just_changed())  # the program set it
    # the field's left edge plus its padding: before the first character
    form.click((_FIRST.position.x - _FIRST.width / 2 + 12, 40))
    form.type("X")
    assert_equal(form.fields[0].text(), "Xhello")


def test_a_click_after_an_emoji_lands_past_its_variation_selector() raises:
    var form = _Form()
    form.fields[0].set_text("☀\uFE0F")
    form.frame()
    form.click((_FIRST.position.x + _FIRST.width / 2 - 12, 40))
    form.type("x")
    assert_equal(form.fields[0].text(), "☀\uFE0Fx")


def test_text_input_follows_focus() raises -> None:
    var form = _Form()
    form.frame()
    assert_false(form.app.input._takes_text_input())  # no field has focus
    form.click(_FIRST.position)
    assert_true(form.app.input._takes_text_input())
    form.click(_SECOND.position)  # focus moves from one field to the other
    next_frame(form.app)
    form.frame()
    assert_true(form.app.input._takes_text_input())
    form.click((0, 95))
    assert_false(form.app.input._takes_text_input())


def test_a_disabled_field_ignores_typing() raises -> None:
    var form = _Form()
    form.fields[0].enabled = False
    form.click(_FIRST.position)
    form.type("ab")
    assert_false(form.fields[0].is_focused())
    assert_equal(form.fields[0].text(), "")


def test_editing_methods_edit_it_and_count_as_a_change() raises -> None:
    var form = _Form()
    form.fields[0].set_text("hello")
    form.frame()
    form.fields[0].select_all()
    form.fields[0].delete_backward()
    form.fields[0].insert("bye")
    assert_equal(form.fields[0].text(), "bye")
    next_frame(form.app)
    form.frame()
    assert_true(form.fields[0].just_changed())


def test_max_length_caps_typing() raises -> None:
    var form = _Form()
    form.fields[0].set_max_length(3)
    form.click(_FIRST.position)
    form.type("abcdef")
    assert_equal(form.fields[0].text(), "abc")


def _field(
    focused: Bool,
    container: Style = Style(),
    focused_container: Style = Style(),
    caret: Style = Style(),
) raises -> Canvas:
    """One frame of an empty field, focused or not, unsmoothed."""
    var app = App()
    point_at(app, (0, -90))
    var canvas = Canvas(400, 200, antialiasing=Antialiasing.OFF)
    var field = TextField(
        rect=_FIRST,
        container=container,
        focused_container=focused_container,
        caret=caret,
    )
    field.set_focused(focused)
    field.update(app, canvas)
    canvas.draw(field)
    return canvas^


def test_the_caret_takes_its_own_style() raises -> None:
    # an empty field's caret sits at its left side, inside the padding
    var canvas = _field(True, caret=Style(stroke=Color.RED, stroke_thickness=4))
    assert_equal(canvas.color_at((-139.5, 40)), Color.RED)
    assert_equal(canvas.color_at((-136.5, 40)), Color.RED)


def test_focus_doubles_the_outline_in_primary() raises -> None:
    var colors = ColorScheme.light()
    var resting = _field(False)
    var focused = _field(True)
    assert_equal(resting.color_at(_TOP_EDGE), colors.outline)
    assert_equal(focused.color_at(_TOP_EDGE), colors.primary)
    assert_equal(focused.color_at((0, 58.5)), colors.primary)
    assert_true(resting.color_at((0, 58.5)) != colors.outline)


def test_it_is_an_outline_that_darkens_when_hovered() raises -> None:
    var colors = ColorScheme.light()
    var app = App()
    point_at(app, (100, 40))  # over it, clear of the text
    var canvas = Canvas(400, 200, antialiasing=Antialiasing.OFF)
    canvas.background(Color.RED)
    var field = TextField(rect=_FIRST)
    field.update(app, canvas)
    canvas.draw(field)
    assert_equal(canvas.color_at((100, 40)), Color.RED)  # unfilled
    assert_equal(canvas.color_at(_TOP_EDGE), colors.on_surface)


def test_the_focused_look_is_layered_over_the_container() raises -> None:
    var canvas = _field(
        True,
        container=Style(fill=Color.WHITE, stroke=Color.BLUE),
        focused_container=Style(stroke=Color.RED),
    )
    assert_equal(canvas.color_at(_TOP_EDGE), Color.RED)
    assert_equal(canvas.color_at((0, 50)), Color.WHITE)


def test_a_focused_field_takes_text_over_the_programs_setting() raises -> None:
    var field = TextField(rect=_FIRST)
    var app = App()
    var canvas = Canvas(400, 200)
    field.focus()
    field.update(app, canvas)
    assert_true(app.input._takes_text_input())
    app.input.disable_text_input()  # a game switches typing off
    next_frame(app)
    field.update(app, canvas)
    assert_true(app.input._takes_text_input())  # the focused field still types
    field.clear_focus()
    next_frame(app)
    field.update(app, canvas)
    assert_false(app.input._takes_text_input())


def test_set_focused_gives_and_takes_focus() raises -> None:
    var field = TextField(rect=_FIRST)
    field.set_focused(True)
    assert_true(field.is_focused())
    field.set_focused(False)
    assert_false(field.is_focused())
    field.enabled = False
    field.focus()
    assert_false(field.is_focused())  # a disabled field takes none


def test_a_field_leaves_the_programs_text_input_on() raises -> None:
    var form = _Form()
    form.app.input.enable_text_input()  # the program reads typed text
    form.frame()
    form.click(_FIRST.position)
    form.click((0, 95))  # focus goes nowhere
    assert_true(form.app.input.is_text_input_enabled())
    assert_true(form.app.input._takes_text_input())


def test_the_caret_blinks_while_the_game_is_paused() raises -> None:
    var field = TextField(rect=_FIRST)
    var app = App()
    var canvas = Canvas(400, 200)
    field.focus()
    var shown = List[Bool]()
    # The game's clock stands still; only the real one moves on.
    for time in [0.0, 0.6, 1.1, 1.6]:
        next_frame(app)
        app.time.real_elapsed = time
        field.update(app, canvas)
        shown.append(field._caret_shown)
    assert_true(shown[0])  # steady at first
    assert_true(shown[1])
    assert_false(shown[2])  # then blinking
    assert_true(shown[3])


def test_a_focused_field_asks_for_a_frame_when_the_caret_turns() raises -> None:
    var field = TextField(rect=_FIRST)
    var app = App()
    var canvas = Canvas(400, 200)
    field.focus()
    var wanted = List[Float64]()
    for time in [0.0, 0.6, 1.1, 1.6]:
        next_frame(app)
        app.time.real_elapsed = time
        field.update(app, canvas)
        wanted.append(app.time._frame_wanted_at.value())
    # steady for a second, then turning every half second
    assert_equal(wanted, [1.0, 1.0, 1.5, 2.0])


def test_a_field_without_focus_asks_for_no_frame() raises -> None:
    var field = TextField(rect=_FIRST)
    var app = App()
    var canvas = Canvas(400, 200)
    next_frame(app)
    field.update(app, canvas)
    assert_false(Bool(app.time._frame_wanted_at))


def test_set_text_keeps_a_caret_at_the_end_there() raises -> None:
    var form = _Form()
    form.click(_FIRST.position)
    form.fields[0].set_text("cave")  # an empty field: its start is its end
    form.type("s")
    assert_equal(form.fields[0].text(), "caves")
    form.fields[0].set_text("castle")
    form.type("s")
    assert_equal(form.fields[0].text(), "castles")


def test_set_text_keeps_a_caret_further_in_where_it_was() raises -> None:
    var form = _Form()
    form.click(_FIRST.position)
    form.type("hello")
    form.fields[0].move_to_start()
    form.fields[0].move_right()
    form.fields[0].set_text("HELLO")
    form.type("x")
    assert_equal(form.fields[0].text(), "HxELLO")


def test_copy_selection_leaves_copy_to_the_field_itself() raises -> None:
    var field = TextField("hello")
    var app = App()
    field.select_all()
    var twin = field.copy()
    twin.cut_selection(app)
    assert_equal(twin.text(), "")
    assert_equal(field.text(), "hello")
    field.copy_selection(app)
    field.move_to_end()
    field.paste(app)
    assert_equal(field.text(), "hellohello")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
