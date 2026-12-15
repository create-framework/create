"""Focus in the widget tree: a click, Tab, a gamepad or code gives it, keys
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
)


struct _Panel:
    """Three buttons in a row, the second possibly disabled, a slider under
    them, and a text field under that."""

    var ui: UI
    var context: Context
    var buttons: List[WidgetHandle[Button]]
    var slider: WidgetHandle[Slider]
    var field: WidgetHandle[TextField]

    def __init__(out self) raises:
        self.ui = UI()
        self.context = Context()
        self.buttons = []
        for i in range(3):
            var x = -120 + 120 * Float64(i)
            self.buttons.append(
                self.ui.add(Button("OK", Rectangle(Point(x, 60), 100.0, 40.0)))
            )
        self.slider = self.ui.add(Slider(0.5, 0, 1, Rectangle((0, 0), 200, 32)))
        self.field = self.ui.add(TextField(rect=Rectangle((0, -60), 200, 40)))
        point_at(self.context, (0, 95))  # on nothing
        connect_pad(self.context)

    def frame(mut self) raises -> Canvas:
        var canvas = Canvas(400, 200, antialiasing=Antialiasing.OFF)
        canvas.background(Color.WHITE)
        self.ui.update(self.context, canvas)
        canvas.draw(self.ui)
        return canvas^

    def key(mut self, key: Key, shift: Bool = False) raises:
        next_frame(self.context)
        if shift:
            self.context.input.keyboard._key_down(Key.LEFT_SHIFT)
        press_key(self.context, key)
        _ = self.frame()
        next_frame(self.context)
        if shift:
            self.context.input.keyboard._key_up(Key.LEFT_SHIFT)
        self.context.input.keyboard._key_up(key)

    def pad(mut self, button: GamepadButton) raises:
        next_frame(self.context)
        press_pad(self.context, button)
        _ = self.frame()

    def click(mut self, at: Point) raises:
        next_frame(self.context)
        point_at(self.context, at)
        press(self.context, at)
        release(self.context, at)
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
    assert_true(panel.ui[panel.buttons[0]].just_released())
    assert_false(panel.ui[panel.buttons[1]].just_released())
    panel.key(Key.SPACE)
    assert_true(panel.ui[panel.buttons[0]].just_released())


def _enter(mut ui: UI, mut context: Context) raises:
    """Press and let go of Enter, a frame of `ui` between."""
    var canvas = Canvas(400, 200)
    next_frame(context)
    press_key(context, Key.ENTER)
    ui.update(context, canvas)
    context.input.keyboard._key_up(Key.ENTER)


def test_enter_reports_a_release_on_every_widget_it_presses() raises -> None:
    var ui = UI()
    var box = ui.add(Checkbox("Music", Rectangle((0, 60), 200, 40)))
    var toggle = ui.add(Switch("Sound", Rectangle((0, 0), 200, 40)))
    var size = ui.add(
        Dropdown(["Small", "Large"], Rectangle((0, -60), 200, 40))
    )
    var context = Context()
    point_at(context, (180, 95))  # on nothing
    ui.focus(box)
    _enter(ui, context)
    assert_true(ui[box].just_released())
    assert_true(ui[box].checked)
    ui.focus(toggle)
    _enter(ui, context)
    assert_true(ui[toggle].just_released())
    assert_true(ui[toggle].on)
    ui.focus(size)
    _enter(ui, context)
    assert_true(ui[size].just_released())
    assert_true(ui[size].is_open())


def test_keys_do_nothing_after_a_click() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    var at = panel.ui[panel.buttons[0]].rect.position
    panel.click(at)
    assert_equal(panel.focused(), 0)  # focused, so Tab goes on from it
    panel.key(Key.ENTER)
    assert_false(panel.ui[panel.buttons[0]].just_released())  # the game's Enter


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
    assert_false(panel.context.input._takes_text_input())
    for _ in range(5):
        panel.key(Key.TAB)
    assert_equal(panel.focused(), 4)
    next_frame(panel.context)
    panel.context.input.keyboard._type_text("hi")
    _ = panel.frame()
    assert_true(
        panel.context.input._takes_text_input()
    )  # asked for by the field
    assert_equal(panel.ui[panel.field].text(), "hi")
    panel.key(Key.ESCAPE)
    _ = panel.frame()
    assert_false(panel.context.input._takes_text_input())


def test_a_tree_leaves_the_programs_text_input_on() raises -> None:
    var panel = _Panel()
    panel.context.input.enable_text_input()  # the program reads typed text
    _ = panel.frame()
    for _ in range(5):
        panel.key(Key.TAB)
    assert_equal(panel.focused(), 4)
    panel.key(Key.ESCAPE)
    assert_true(panel.context.input.is_text_input_enabled())
    assert_true(panel.context.input._takes_text_input())


def test_a_disabled_widget_loses_focus() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    panel.key(Key.TAB)
    panel.ui[panel.buttons[0]].enabled = False
    next_frame(panel.context)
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
    assert_true(panel.ui[panel.buttons[2]].just_released())  # Enter reaches it
    panel.ui.clear_focus()
    next_frame(panel.context)
    var canvas = panel.frame()
    assert_false(panel.ui.is_focused(panel.buttons[2]))
    assert_equal(panel.focused(), -1)
    var right = panel.ui[panel.buttons[2]].rect.right()
    assert_equal(canvas.color_at((right + 3.5, 60)), Color.WHITE)
    panel.key(Key.ENTER)
    assert_false(panel.ui[panel.buttons[2]].just_released())  # the game's Enter


def test_a_field_asked_for_focus_itself_takes_the_trees() raises -> None:
    var panel = _Panel()
    panel.ui[panel.field].focus()
    _ = panel.frame()
    assert_equal(panel.focused(), 4)
    assert_true(panel.ui[panel.field].is_focused())
    assert_true(panel.context.input._takes_text_input())
    panel.ui[panel.field].clear_focus()
    _ = panel.frame()
    assert_equal(panel.focused(), -1)
    assert_false(panel.ui[panel.field].is_focused())


def test_a_click_shows_no_ring() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    var at = panel.ui[panel.buttons[2]].rect.position
    panel.click(at)
    next_frame(panel.context)
    point_at(panel.context, (0, 95))
    var canvas = panel.frame()
    var right = panel.ui[panel.buttons[2]].rect.right()
    assert_equal(canvas.color_at((right + 3.5, 60)), Color.WHITE)


def test_the_dpad_moves_focus_by_where_widgets_are() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    panel.pad(GamepadButton.DPAD_DOWN)  # from nothing: the first
    assert_equal(panel.focused(), 0)
    panel.pad(GamepadButton.DPAD_RIGHT)
    assert_equal(panel.focused(), 1)
    panel.pad(GamepadButton.DPAD_DOWN)
    assert_equal(panel.focused(), 3)  # the slider, below
    panel.pad(GamepadButton.DPAD_RIGHT)  # steps the slider, keeps focus
    assert_equal(panel.focused(), 3)
    assert_almost_equal(panel.ui[panel.slider].value, 0.55)
    panel.pad(GamepadButton.DPAD_UP)
    panel.pad(GamepadButton.SOUTH)
    assert_true(panel.ui[panel.buttons[1]].just_released())
    panel.pad(GamepadButton.EAST)
    assert_equal(panel.focused(), -1)


def test_a_push_that_moves_focus_onto_a_slider_doesnt_step_it() raises -> None:
    var ui = UI()
    var ok = ui.add(Button("OK", Rectangle((-150, 0), 100, 40)))
    var volume = ui.add(Slider(0.5, 0, 1, Rectangle((50, 0), 200, 32)))
    var context = Context()
    point_at(context, (0, 140))
    connect_pad(context)
    var canvas = Canvas(400, 200)
    for button in [GamepadButton.DPAD_DOWN, GamepadButton.DPAD_RIGHT]:
        next_frame(context)
        press_pad(context, button)
        ui.update(context, canvas)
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


def test_the_arrows_are_the_games_after_a_click() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    panel.click((-120, 60))  # the first button
    panel.key(Key.RIGHT)
    assert_equal(panel.focused(), 0)
    assert_false(panel.ui.wants_keyboard(panel.context))


def test_an_arrow_onto_a_slider_doesnt_step_it() raises -> None:
    var ui = UI()
    var ok = ui.add(Button("OK", Rectangle((-150, 0), 100, 40)))
    var slider = ui.add(Slider(0.5, 0, 1, Rectangle((100, 0), 200, 32)))
    var context = Context()
    point_at(context, (0, 95))
    for key in [Key.TAB, Key.RIGHT]:
        next_frame(context)
        press_key(context, key)
        var canvas = Canvas(400, 200)
        ui.update(context, canvas)
        next_frame(context)
        context.input.keyboard._key_up(key)
    assert_true(ui.is_focused(slider))
    assert_false(ui.is_focused(ok))
    assert_equal(ui[slider].value, 0.5)


def test_a_held_dpad_moves_focus_again_after_a_while() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    next_frame(panel.context)
    panel.context.input._gamepads._button_down(1, GamepadButton.DPAD_DOWN)
    _ = panel.frame()
    assert_equal(panel.focused(), 0)  # from nothing: the first
    for time in [0.2, 0.39]:
        next_frame(panel.context)
        panel.context.time.real_elapsed = time
        _ = panel.frame()
        assert_equal(panel.focused(), 0)  # held, not yet repeating
    next_frame(panel.context)
    panel.context.time.real_elapsed = 0.41
    _ = panel.frame()
    assert_equal(panel.focused(), 3)
    next_frame(panel.context)
    panel.context.time.real_elapsed = 0.45
    _ = panel.frame()
    assert_equal(panel.focused(), 3)
    next_frame(panel.context)
    panel.context.time.real_elapsed = 0.52
    _ = panel.frame()
    assert_equal(panel.focused(), 4)


def test_a_held_dpad_asks_for_a_frame_when_it_repeats() raises -> None:
    var panel = _Panel()
    _ = panel.frame()
    assert_false(Bool(panel.context.time._frame_wanted_at))  # nothing held
    next_frame(panel.context)
    panel.context.time.real_elapsed = 1.0
    panel.context.input._gamepads._button_down(1, GamepadButton.DPAD_DOWN)
    _ = panel.frame()
    assert_almost_equal(panel.context.time._frame_wanted_at.value(), 1.4)
    next_frame(panel.context)
    panel.context.time.real_elapsed = 1.41
    _ = panel.frame()
    assert_almost_equal(panel.context.time._frame_wanted_at.value(), 1.51)
    next_frame(panel.context)
    panel.context.input._gamepads._button_up(1, GamepadButton.DPAD_DOWN)
    _ = panel.frame()
    assert_false(Bool(panel.context.time._frame_wanted_at))  # let go


def test_rebinding_ui_next_moves_focus_on_its_new_key() raises -> None:
    var panel = _Panel()
    panel.context.input.actions().unbind(Action.UI_NEXT)
    panel.context.input.actions().bind(Action.UI_NEXT, Key.N)
    _ = panel.frame()
    panel.key(Key.TAB)
    assert_equal(panel.focused(), -1)
    panel.key(Key.N)
    assert_equal(panel.focused(), 0)
    panel.key(Key.TAB, shift=True)  # UI_PREVIOUS is still Shift+Tab
    assert_equal(panel.focused(), 4)


def test_unbinding_ui_back_leaves_escape_to_the_program() raises -> None:
    var panel = _Panel()
    panel.context.input.actions().unbind(Action.UI_BACK)
    _ = panel.frame()
    panel.key(Key.TAB)
    panel.key(Key.ESCAPE)
    assert_equal(panel.focused(), 0)


def test_rebinding_a_direction_steps_a_slider_on_its_new_key() raises -> None:
    var panel = _Panel()
    panel.context.input.actions().bind(Action.UI_RIGHT, Key.D)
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
    var context = Context()
    connect_pad(context, 1)
    connect_pad(context, 2)
    context.input.actions(1).unbind(Action.UI_ACCEPT)
    context.input.actions(1).bind(Action.UI_ACCEPT, GamepadButton.WEST)
    var canvas = Canvas(400, 200)
    ui.update(context, canvas)
    ui.focus(ok)
    next_frame(context)
    press_pad(context, GamepadButton.SOUTH, 2)
    ui.update(context, canvas)
    assert_false(ui[ok].just_released())
    next_frame(context)
    press_pad(context, GamepadButton.WEST, 1)  # player 0's pad
    ui.update(context, canvas)
    assert_false(ui[ok].just_released())
    next_frame(context)
    press_pad(context, GamepadButton.WEST, 2)
    ui.update(context, canvas)
    assert_true(ui[ok].just_released())


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
