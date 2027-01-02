"""Focus in the widget tree: a click, Tab, a gamepad, or code gives it, keys
and buttons act on the focused widget, typing reaches a focused field, and
a ring shows focus from anything but a click."""
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)

from create import *
from _input import (
    connect_pad,
    next_frame,
    point_at,
    press,
    press_key,
    press_pad,
    release,
    release_key,
)


struct _Panel:
    """Three buttons in a row, the second possibly disabled, a slider under
    them, and a text field under that."""

    var ui: UI
    var app: App
    var buttons: List[WidgetHandle[Button]]
    var slider: WidgetHandle[Slider]
    var field: WidgetHandle[TextField]

    def __init__(out self) raises:
        self.ui = UI()
        self.app = App()
        self.buttons = []
        for i in range(3):
            var x = -120 + 120 * Float64(i)
            self.buttons.append(
                self.ui.add(Button("OK", Rectangle(Point(x, 60), 100.0, 40.0)))
            )
        self.slider = self.ui.add(Slider(0.5, 0, 1, Rectangle((0, 0), 200, 32)))
        self.field = self.ui.add(TextField(rect=Rectangle((0, -60), 200, 40)))
        point_at(self.app, (0, 95))  # on nothing
        connect_pad(self.app)

    def frame(mut self) raises -> Canvas:
        var canvas = Canvas(400, 200, antialiasing=Antialiasing.OFF)
        canvas.background(Color.WHITE)
        self.ui.update(self.app, canvas)
        canvas.draw(self.ui)
        return canvas^

    def key(mut self, key: Key, shift: Bool = False) raises:
        next_frame(self.app)
        if shift:
            self.app.input._key_down(Key.LEFT_SHIFT)
        press_key(self.app, key)
        _ = self.frame()
        next_frame(self.app)
        if shift:
            self.app.input._key_up(Key.LEFT_SHIFT)
        self.app.input._key_up(key)

    def pad(mut self, button: Gamepad) raises:
        next_frame(self.app)
        press_pad(self.app, button)
        _ = self.frame()

    def click(mut self, at: Point) raises:
        next_frame(self.app)
        point_at(self.app, at)
        press(self.app, at)
        release(self.app, at)
        _ = self.frame()

    def focused(self) -> Int:
        """Which widget has focus: the buttons 0 to 2, the slider 3, the
        field 4; -1 for none."""
        for i in range(3):
            if self.ui.is_focused(self.buttons[i]):
                return i
        if self.ui.is_focused(self.slider):
            return 3
        if self.ui.is_focused(self.field):
            return 4
        return -1


def test_tab_goes_through_the_widgets_and_wraps_round() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    for expected in [0, 1, 2, 3, 4, 0]:
        panel.key(Key.TAB)
        assert_equal(panel.focused(), expected)
    panel.key(Key.TAB, shift=True)
    assert_equal(panel.focused(), 4)


def test_tab_skips_a_disabled_widget() raises -> None:
    var panel = _Panel()
    panel.ui[panel.buttons[1]].enabled = False
    _ = panel.frame()
    panel.key(Key.TAB)
    panel.key(Key.TAB)
    assert_equal(panel.focused(), 2)


def test_enter_and_space_press_the_focused_button() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    panel.key(Key.TAB)
    panel.key(Key.ENTER)
    assert_true(panel.ui[panel.buttons[0]].just_clicked())
    assert_false(panel.ui[panel.buttons[1]].just_clicked())
    panel.key(Key.SPACE)
    assert_true(panel.ui[panel.buttons[0]].just_clicked())


def test_the_keypads_enter_presses_the_focused_button() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    panel.key(Key.TAB)
    panel.key(Key.NUMPAD_ENTER)
    assert_true(panel.ui[panel.buttons[0]].just_clicked())
    assert_false(panel.ui[panel.buttons[1]].just_clicked())


def _enter(mut ui: UI, mut app: App) raises:
    """Press and let go of Enter, a frame of `ui` between."""
    var canvas = Canvas(400, 200)
    next_frame(app)
    press_key(app, Key.ENTER)
    ui.update(app, canvas)
    app.input._key_up(Key.ENTER)


def test_enter_reports_a_release_on_every_widget_it_presses() raises -> None:
    var ui = UI()
    var box = ui.add(Checkbox("Music", Rectangle((0, 60), 200, 40)))
    var toggle = ui.add(Switch("Sound", Rectangle((0, 0), 200, 40)))
    var size = ui.add(
        Dropdown(["Small", "Large"], Rectangle((0, -60), 200, 40))
    )
    var app = App()
    point_at(app, (180, 95))  # on nothing
    ui.focus(box)
    _enter(ui, app)
    assert_true(ui[box].just_clicked())
    assert_true(ui[box].checked)
    ui.focus(toggle)
    _enter(ui, app)
    assert_true(ui[toggle].just_clicked())
    assert_true(ui[toggle].on)
    ui.focus(size)
    _enter(ui, app)
    assert_true(ui[size].just_clicked())
    assert_true(ui[size].is_open())


def test_keys_do_nothing_after_a_click() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    var at = panel.ui[panel.buttons[0]].rect.position
    panel.click(at)
    assert_equal(panel.focused(), 0)  # focused, so Tab goes on from it
    panel.key(Key.ENTER)
    assert_false(panel.ui[panel.buttons[0]].just_clicked())  # the game's Enter


def test_the_arrows_and_home_and_end_move_a_focused_slider() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    for _ in range(4):
        panel.key(Key.TAB)
    assert_equal(panel.focused(), 3)
    panel.key(Key.RIGHT)
    assert_almost_equal(panel.ui[panel.slider].value, 0.55)
    assert_true(panel.ui[panel.slider].just_changed())
    panel.key(Key.HOME)
    assert_equal(panel.ui[panel.slider].value, 0.0)
    panel.key(Key.END)
    assert_equal(panel.ui[panel.slider].value, 1.0)


def test_escape_and_a_click_on_nothing_take_focus_away() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    panel.key(Key.TAB)
    panel.key(Key.ESCAPE)
    assert_equal(panel.focused(), -1)
    panel.key(Key.TAB)
    panel.click((0, 95))
    assert_equal(panel.focused(), -1)


def test_typing_reaches_a_field_tab_reached() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    assert_false(panel.app.input._takes_text_input())
    for _ in range(5):
        panel.key(Key.TAB)
    assert_equal(panel.focused(), 4)
    next_frame(panel.app)
    panel.app.input._type_text("hi")
    _ = panel.frame()
    assert_true(panel.app.input._takes_text_input())  # asked for by the field
    assert_equal(panel.ui[panel.field].text(), "hi")
    panel.key(Key.ESCAPE)
    _ = panel.frame()
    assert_false(panel.app.input._takes_text_input())


def test_a_tree_leaves_the_programs_text_input_on() raises -> None:
    var panel = _Panel()
    panel.app.input.enable_text_input()  # the program reads typed text
    _ = panel.frame()
    for _ in range(5):
        panel.key(Key.TAB)
    assert_equal(panel.focused(), 4)
    panel.key(Key.ESCAPE)
    assert_true(panel.app.input.is_text_input_enabled())
    assert_true(panel.app.input._takes_text_input())


def test_a_disabled_widget_loses_focus() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    panel.key(Key.TAB)
    panel.ui[panel.buttons[0]].enabled = False
    next_frame(panel.app)
    _ = panel.frame()
    assert_equal(panel.focused(), -1)


def test_code_gives_focus_with_its_ring() raises -> None:
    var panel = _Panel()
    panel.ui.focus(panel.buttons[2])
    var canvas = panel.frame()
    assert_equal(panel.focused(), 2)
    var ring = ColorScheme.light().primary
    var right = panel.ui[panel.buttons[2]].rect.right()
    assert_equal(canvas.color_at((right + 3.5, 60)), ring)


def test_code_takes_focus_away_with_its_ring() raises -> None:
    var panel = _Panel()
    panel.ui.focus(panel.buttons[2])
    _ = panel.frame()
    panel.key(Key.ENTER)
    assert_true(panel.ui[panel.buttons[2]].just_clicked())  # Enter reaches it
    panel.ui.clear_focus()
    next_frame(panel.app)
    var canvas = panel.frame()
    assert_false(panel.ui.is_focused(panel.buttons[2]))
    assert_equal(panel.focused(), -1)
    var right = panel.ui[panel.buttons[2]].rect.right()
    assert_equal(canvas.color_at((right + 3.5, 60)), Color.WHITE)
    panel.key(Key.ENTER)
    assert_false(panel.ui[panel.buttons[2]].just_clicked())  # the game's Enter


def test_a_field_asked_for_focus_itself_takes_the_trees() raises -> None:
    var panel = _Panel()
    panel.ui[panel.field].focus()
    _ = panel.frame()
    assert_equal(panel.focused(), 4)
    assert_true(panel.ui[panel.field].is_focused())
    assert_true(panel.app.input._takes_text_input())
    panel.ui[panel.field].clear_focus()
    _ = panel.frame()
    assert_equal(panel.focused(), -1)
    assert_false(panel.ui[panel.field].is_focused())


def test_a_click_shows_no_ring() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    var at = panel.ui[panel.buttons[2]].rect.position
    panel.click(at)
    next_frame(panel.app)
    point_at(panel.app, (0, 95))
    var canvas = panel.frame()
    var right = panel.ui[panel.buttons[2]].rect.right()
    assert_equal(canvas.color_at((right + 3.5, 60)), Color.WHITE)


def test_the_dpad_moves_focus_by_where_widgets_are() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    panel.pad(Gamepad.DPAD_DOWN)  # from nothing: the first
    assert_equal(panel.focused(), 0)
    panel.pad(Gamepad.DPAD_RIGHT)
    assert_equal(panel.focused(), 1)
    panel.pad(Gamepad.DPAD_DOWN)
    assert_equal(panel.focused(), 3)  # the slider, below
    panel.pad(Gamepad.DPAD_RIGHT)  # steps the slider, keeps focus
    assert_equal(panel.focused(), 3)
    assert_almost_equal(panel.ui[panel.slider].value, 0.55)
    panel.pad(Gamepad.DPAD_UP)
    panel.pad(Gamepad.SOUTH)
    assert_true(panel.ui[panel.buttons[1]].just_clicked())
    panel.pad(Gamepad.EAST)
    assert_equal(panel.focused(), -1)


def test_a_push_that_moves_focus_onto_a_slider_doesnt_step_it() raises -> None:
    var ui = UI()
    var ok = ui.add(Button("OK", Rectangle((-150, 0), 100, 40)))
    var volume = ui.add(Slider(0.5, 0, 1, Rectangle((50, 0), 200, 32)))
    var app = App()
    point_at(app, (0, 140))
    connect_pad(app)
    var canvas = Canvas(400, 200)
    for button in [Gamepad.DPAD_DOWN, Gamepad.DPAD_RIGHT]:
        next_frame(app)
        press_pad(app, button)
        ui.update(app, canvas)
    assert_true(ui.is_focused(volume))  # from the button on its left
    assert_almost_equal(ui[volume].value, 0.5)  # arrived, not stepped
    _ = ok


def test_the_arrows_move_focus_once_keys_act_on_it() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    panel.key(Key.TAB)
    assert_equal(panel.focused(), 0)
    panel.key(Key.RIGHT)
    assert_equal(panel.focused(), 1)
    panel.key(Key.DOWN)
    assert_equal(panel.focused(), 3)  # the slider, below
    panel.key(Key.RIGHT)  # steps the slider, keeps focus
    assert_equal(panel.focused(), 3)
    assert_almost_equal(panel.ui[panel.slider].value, 0.55)
    panel.key(Key.DOWN)  # Down leaves a slider
    assert_equal(panel.focused(), 4)
    assert_almost_equal(panel.ui[panel.slider].value, 0.55)
    panel.key(Key.UP)  # the field's caret takes it
    assert_equal(panel.focused(), 4)


def test_an_arrow_onto_a_field_doesnt_move_its_caret() raises -> None:
    var ui = UI()
    var ok = ui.add(Button("OK", Rectangle((150, 60), 80, 40)))
    var name = ui.add(TextField("Ada", Rectangle((0, 0), 160, 40)))
    var count = ui.add(NumberField(42, 0, 100, Rectangle((0, -60), 216, 40)))
    var other = ui.add(Button("Other", Rectangle((180, -60), 40, 40)))
    var app = App()
    point_at(app, (0, 95))
    var canvas = Canvas(400, 200)
    ui.focus(ok)
    for expected in ["Ada", "Ad"]:  # the first arrives, the second moves it
        next_frame(app)
        press_key(app, Key.LEFT)
        ui.update(app, canvas)
        app.input._key_up(Key.LEFT)
        assert_true(ui.is_focused(name))
        assert_equal(ui[name].before_caret(), expected)
    ui.focus(other)
    for expected in ["42", "4"]:
        next_frame(app)
        press_key(app, Key.LEFT)
        ui.update(app, canvas)
        app.input._key_up(Key.LEFT)
        assert_true(ui.is_focused(count))
        assert_equal(ui[count]._field.before_caret(), expected)


def test_a_letter_that_moves_focus_onto_a_field_isnt_typed() raises -> None:
    var ui = UI()
    var ok = ui.add(Button("OK", Rectangle((-150, 0), 80, 40)))
    var name = ui.add(TextField("", Rectangle((0, 0), 160, 40)))
    var app = App()
    point_at(app, (0, 95))
    app.input.bind(Action.UI_RIGHT, Key.D)
    var canvas = Canvas(400, 200)
    ui.focus(ok)
    next_frame(app)
    press_key(app, Key.D)
    app.input._type_text("d")
    ui.update(app, canvas)
    assert_true(ui.is_focused(name))
    assert_equal(ui[name].text(), "")


def test_the_arrows_are_the_games_after_a_click() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    panel.click((-120, 60))  # the first button
    panel.key(Key.RIGHT)
    assert_equal(panel.focused(), 0)
    assert_false(panel.ui.wants_keyboard(panel.app))


def test_an_arrow_onto_a_slider_doesnt_step_it() raises -> None:
    var ui = UI()
    var ok = ui.add(Button("OK", Rectangle((-150, 0), 100, 40)))
    var slider = ui.add(Slider(0.5, 0, 1, Rectangle((100, 0), 200, 32)))
    var app = App()
    point_at(app, (0, 95))
    for key in [Key.TAB, Key.RIGHT]:
        next_frame(app)
        press_key(app, key)
        var canvas = Canvas(400, 200)
        ui.update(app, canvas)
        next_frame(app)
        app.input._key_up(key)
    assert_true(ui.is_focused(slider))
    assert_false(ui.is_focused(ok))
    assert_equal(ui[slider].value, 0.5)


def test_a_held_dpad_moves_focus_again_after_a_while() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    next_frame(panel.app)
    panel.app.input._gamepads._button_down(1, Gamepad.DPAD_DOWN)
    _ = panel.frame()
    assert_equal(panel.focused(), 0)  # from nothing: the first
    for time in [0.2, 0.39]:
        next_frame(panel.app)
        panel.app.time.real_elapsed = time
        _ = panel.frame()
        assert_equal(panel.focused(), 0)  # held, not yet repeating
    next_frame(panel.app)
    panel.app.time.real_elapsed = 0.41
    _ = panel.frame()
    assert_equal(panel.focused(), 3)
    next_frame(panel.app)
    panel.app.time.real_elapsed = 0.45
    _ = panel.frame()
    assert_equal(panel.focused(), 3)
    next_frame(panel.app)
    panel.app.time.real_elapsed = 0.52
    _ = panel.frame()
    assert_equal(panel.focused(), 4)


def test_a_held_dpad_asks_for_a_frame_when_it_repeats() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    assert_false(Bool(panel.app.time._frame_wanted_at))  # nothing held
    next_frame(panel.app)
    panel.app.time.real_elapsed = 1.0
    panel.app.input._gamepads._button_down(1, Gamepad.DPAD_DOWN)
    _ = panel.frame()
    assert_almost_equal(panel.app.time._frame_wanted_at.value(), 1.4)
    next_frame(panel.app)
    panel.app.time.real_elapsed = 1.41
    _ = panel.frame()
    assert_almost_equal(panel.app.time._frame_wanted_at.value(), 1.51)
    next_frame(panel.app)
    panel.app.input._gamepads._button_up(1, Gamepad.DPAD_DOWN)
    _ = panel.frame()
    assert_false(Bool(panel.app.time._frame_wanted_at))  # let go


def test_rebinding_ui_next_moves_focus_on_its_new_key() raises -> None:
    var panel = _Panel()
    panel.app.input.unbind(Action.UI_NEXT)
    panel.app.input.bind(Action.UI_NEXT, Key.N)
    _ = panel.frame()
    panel.key(Key.TAB)
    assert_equal(panel.focused(), -1)
    panel.key(Key.N)
    assert_equal(panel.focused(), 0)
    panel.key(Key.TAB, shift=True)  # UI_PREVIOUS is still Shift+Tab
    assert_equal(panel.focused(), 4)


def test_unbinding_ui_back_leaves_escape_to_the_program() raises -> None:
    var panel = _Panel()
    panel.app.input.unbind(Action.UI_BACK)
    _ = panel.frame()
    panel.key(Key.TAB)
    panel.key(Key.ESCAPE)
    assert_equal(panel.focused(), 0)


def test_rebinding_a_direction_steps_a_slider_on_its_new_key() raises -> None:
    var panel = _Panel()
    panel.app.input.bind(Action.UI_RIGHT, Key.D)
    _ = panel.frame()
    for _ in range(4):
        panel.key(Key.TAB)
    assert_equal(panel.focused(), 3)
    var before = panel.ui[panel.slider].value
    panel.key(Key.D)
    assert_true(panel.ui[panel.slider].value > before)


def test_a_players_tree_follows_that_players_buttons() raises -> None:
    var ui = UI(player=1)
    var ok = ui.add(Button("OK", Rectangle((0, 0), 100, 40)))
    var app = App()
    connect_pad(app, 1)
    connect_pad(app, 2)
    app.input.unbind(Action.UI_ACCEPT, player=1)
    app.input.bind(Action.UI_ACCEPT, Gamepad.WEST, player=1)
    var canvas = Canvas(400, 200)
    ui.update(app, canvas)
    ui.focus(ok)
    next_frame(app)
    press_pad(app, Gamepad.SOUTH, 2)
    ui.update(app, canvas)
    assert_false(ui[ok].just_clicked())
    next_frame(app)
    press_pad(app, Gamepad.WEST, 1)  # player 0's pad
    ui.update(app, canvas)
    assert_false(ui[ok].just_clicked())
    next_frame(app)
    press_pad(app, Gamepad.WEST, 2)
    ui.update(app, canvas)
    assert_true(ui[ok].just_clicked())


def test_a_push_after_a_click_steps_a_slider_and_shows_its_ring() raises:
    var panel = _Panel()
    _ = panel.frame()
    panel.click((0, 0))  # the slider's middle
    assert_equal(panel.focused(), 3)
    assert_false(panel.ui._focus_visible)
    panel.pad(Gamepad.DPAD_RIGHT)
    assert_equal(panel.focused(), 3)
    assert_almost_equal(panel.ui[panel.slider].value, 0.55)
    assert_true(panel.ui._focus_visible)
    assert_false(panel.ui.wants_keyboard(panel.app))  # the keys stay the game's


def test_what_is_typed_after_the_arrow_onto_a_field_is_kept() raises -> None:
    # In one frame: a 1 before the arrow, and a 7 after it.
    var ui = UI()
    var ok = ui.add(Button("OK", Rectangle((0, 60), 80, 40)))
    var name = ui.add(TextField("", Rectangle((0, 0), 160, 40)))
    var count = ui.add(NumberField(5, 0, 100, Rectangle((0, -60), 216, 40)))
    var app = App()
    point_at(app, (190, 95))
    app.input.bind(Action.UI_DOWN, Key.S)
    var canvas = Canvas(400, 200)
    for key in [Key.DOWN, Key.S]:
        ui[name].set_text("")
        ui.focus(ok)
        next_frame(app)
        press_key(app, Key.ONE)
        app.input._type_text("1")
        press_key(app, key)
        if key == Key.S:
            app.input._type_text("s")
        press_key(app, Key.SEVEN)
        app.input._type_text("7")
        ui.update(app, canvas)
        assert_true(ui.is_focused(name))
        assert_equal(ui[name].text(), "7")
        for held in [Key.ONE, key, Key.SEVEN]:
            app.input._key_up(held)
    # onto a number field, which the arrow doesn't step either
    ui.hide(name)
    ui.focus(ok)
    next_frame(app)
    press_key(app, Key.DOWN)
    press_key(app, Key.SEVEN)
    app.input._type_text("7")
    ui.update(app, canvas)
    assert_true(ui.is_focused(count))
    assert_equal(ui[count]._field.text(), "57")
    assert_equal(ui[count].value, 5.0)


def test_a_key_or_gamepad_press_reads_as_a_press_and_a_click() raises -> None:
    var ui = UI()
    var play = ui.add(Button("Play", Rectangle((0, 0), 160, 40)))
    var app = App()
    var canvas = Canvas(400, 300)
    connect_pad(app)
    ui.focus(play)
    next_frame(app)
    press_key(app, Key.ENTER)
    ui.update(app, canvas)
    assert_true(ui[play].just_pressed())
    assert_true(ui[play].just_clicked())
    release_key(app, Key.ENTER)
    next_frame(app)
    ui.update(app, canvas)
    assert_false(ui[play].just_pressed())
    press_pad(app, Gamepad.SOUTH)
    ui.update(app, canvas)
    assert_true(ui[play].just_pressed())


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
