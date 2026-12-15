from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.input.keyboard import Keyboard
from create.input.keyboard_event import KeyboardEvent
from create.input.keyboard_event_kind import KeyboardEventKind
from create.input.key import Key
from create.app.context import Context
from create.drawing._viewport import Viewport
from create.app._events import apply_events
from create.app._window.event import Event, FocusLost, KeyDown, KeyUp, TextInput


def test_key_prints_as_its_constant() raises -> None:
    assert_equal(String(Key.PAGE_UP), "Key.PAGE_UP")
    assert_equal(String(Key.ZERO), "Key.ZERO")
    assert_equal(String(Key.SHIFT), "Key.SHIFT")
    assert_equal(String(Key(56)), "Key.SLASH")
    assert_equal(String(Key(300)), "Key(300)")
    assert_equal(String(Key.NONE), "Key.NONE")


def test_key_from_name() raises -> None:
    assert_equal(Key.from_name("page_up").value(), Key.PAGE_UP)
    assert_equal(Key.from_name("Left_Ctrl").value(), Key.LEFT_CTRL)
    assert_equal(Key.from_name("a").value(), Key.A)
    assert_false(Key.from_name("nonexistent_key"))
    assert_equal(Key.from_name("slash").value(), Key.SLASH)
    assert_equal(Key.from_name("/").value(), Key.SLASH)
    assert_equal(Key.from_name("7").value(), Key.SEVEN)
    assert_equal(Key.from_name("seven").value(), Key.SEVEN)
    assert_equal(Key.from_name("1").value(), Key.ONE)
    assert_equal(Key.from_name("0").value(), Key.ZERO)
    assert_equal(Key.from_name("\\").value(), Key.BACKSLASH)
    assert_equal(Key.from_name("A").value(), Key.A)
    assert_false(Key.from_name(""))


def test_no_keys_held_initially() raises -> None:
    var keyboard = Keyboard()
    assert_equal(keyboard.is_pressed(Key(65)), False)
    assert_equal(keyboard.is_pressed(Key.A), False)


def test_key_held_by_scancode() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(65))
    assert_true(keyboard.is_pressed(Key(65)))
    assert_equal(keyboard.is_pressed(Key(66)), False)


def test_key_pressed_scancode() raises -> None:
    var keyboard = Keyboard()
    keyboard._just_pressed.set(Key(65))
    assert_true(keyboard.just_pressed(Key(65)))
    assert_equal(keyboard.just_pressed(Key(66)), False)


def test_key_released_scancode() raises -> None:
    var keyboard = Keyboard()
    keyboard._just_released.set(Key(65))
    assert_true(keyboard.just_released(Key(65)))
    assert_equal(keyboard.just_released(Key(66)), False)


def test_multiple_keys_held() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(4))  # a
    keyboard._held.set(Key(7))  # d
    assert_true(keyboard.is_pressed(Key.A))
    assert_true(keyboard.is_pressed(Key.D))
    assert_equal(keyboard.is_pressed(Key.W), False)


def test_named_key_escape() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key.ESCAPE)
    assert_true(keyboard.is_pressed(Key.ESCAPE))


def test_named_key_space() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key.SPACE)
    assert_true(keyboard.is_pressed(Key.SPACE))


def test_named_key_enter() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key.ENTER)
    assert_true(keyboard.is_pressed(Key.ENTER))


def test_named_key_arrow_up() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key.UP)
    assert_true(keyboard.is_pressed(Key.UP))


def test_named_key_ctrl_both_sides() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key.LEFT_CTRL)
    assert_true(keyboard.is_pressed(Key.CTRL))
    keyboard._held.clear_all()
    keyboard._held.set(Key.RIGHT_CTRL)
    assert_true(keyboard.is_pressed(Key.CTRL))


def test_key_initial() raises -> None:
    var keyboard = Keyboard()
    assert_equal(keyboard.key, Key.NONE)


def test_key_is_the_most_recent_press_and_outlives_release() raises -> None:
    var context = Context()
    var events = List[Event]()
    events.append(KeyDown(Key.A.value))
    events.append(KeyDown(Key.B.value))
    events.append(KeyUp(Key.B.value))
    _ = apply_events(events, Viewport(), context)
    assert_equal(context.input.keyboard.key, Key.B)


def test_key_ignores_auto_repeat_of_a_held_key() raises -> None:
    var context = Context()
    var events = List[Event]()
    events.append(KeyDown(Key.A.value))
    events.append(KeyDown(Key.B.value))
    events.append(KeyDown(Key.A.value))
    _ = apply_events(events, Viewport(), context)
    assert_equal(context.input.keyboard.key, Key.B)


def test_key_typed_counts_a_press_and_each_auto_repeat() raises -> None:
    var context = Context()
    var events = List[Event]()
    events.append(KeyDown(Key.BACKSPACE.value))
    _ = apply_events(events, Viewport(), context)
    assert_true(context.input.keyboard.just_typed(Key.BACKSPACE))
    assert_true(context.input.keyboard.just_pressed(Key.BACKSPACE))

    # Held, then auto-repeated: typed again, but not a new press.
    events.clear()
    _ = apply_events(events, Viewport(), context)
    assert_false(context.input.keyboard.just_typed(Key.BACKSPACE))
    events.append(KeyDown(Key.BACKSPACE.value))
    _ = apply_events(events, Viewport(), context)
    assert_true(context.input.keyboard.just_typed(Key.BACKSPACE))
    assert_false(context.input.keyboard.just_pressed(Key.BACKSPACE))


def test_text_joins_a_frames_input_and_clears_the_next() raises -> None:
    var context = Context()
    var events = List[Event]()
    events.append(TextInput("h"))
    events.append(TextInput("é"))
    _ = apply_events(events, Viewport(), context)
    assert_equal(context.input.keyboard.text, "hé")

    events.clear()
    _ = apply_events(events, Viewport(), context)
    assert_equal(context.input.keyboard.text, "")


def test_scancodes_past_the_named_keys() raises -> None:
    # AltGr's `MODE` (257) and the last scancode SDL has room for (511):
    # keys without a constant are still keys.
    var context = Context()
    var events = List[Event]()
    for scancode in [257, 511]:
        events.append(KeyDown(scancode))
    _ = apply_events(events, Viewport(), context)
    for scancode in [257, 511]:
        assert_true(context.input.keyboard.is_pressed(Key(scancode)))
        assert_true(context.input.keyboard.just_pressed(Key(scancode)))

    events.clear()
    events.append(KeyUp(257))
    _ = apply_events(events, Viewport(), context)
    assert_false(context.input.keyboard.is_pressed(Key(257)))
    assert_true(context.input.keyboard.just_released(Key(257)))
    assert_true(context.input.keyboard.is_pressed(Key(511)))


def test_keys_are_positions_on_a_us_layout() raises -> None:
    # SDL's scancodes, which name a key by where it sits whatever the layout
    # prints on it: W is the key AZERTY labels Z.
    assert_equal(Key.A.value, 4)
    assert_equal(Key.W.value, 26)
    assert_equal(Key.Z.value, 29)
    assert_equal(Key.ONE.value, 30)
    assert_equal(Key.ZERO.value, 39)
    assert_equal(Key.ESCAPE.value, 41)
    assert_equal(Key.SPACE.value, 44)
    assert_equal(Key.UP.value, 82)
    assert_equal(Key.LEFT_CTRL.value, 224)
    assert_equal(Key.RIGHT_SUPER.value, 231)


def test_named_key_shift_both_sides() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(225))  # left shift
    assert_true(keyboard.is_pressed(Key.SHIFT))
    keyboard._held.clear_all()
    keyboard._held.set(Key(229))  # right shift
    assert_true(keyboard.is_pressed(Key.SHIFT))


def test_named_key_left_shift_specific() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(225))
    assert_true(keyboard.is_pressed(Key.LEFT_SHIFT))
    assert_equal(keyboard.is_pressed(Key.RIGHT_SHIFT), False)


def test_named_key_alt_both_sides() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(226))  # left alt
    assert_true(keyboard.is_pressed(Key.ALT))
    keyboard._held.clear_all()
    keyboard._held.set(Key(230))  # right alt
    assert_true(keyboard.is_pressed(Key.ALT))


def test_named_key_super_both_sides() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(227))  # left super
    assert_true(keyboard.is_pressed(Key.SUPER))
    keyboard._held.clear_all()
    keyboard._held.set(Key(231))  # right super
    assert_true(keyboard.is_pressed(Key.SUPER))


def test_named_key_arrow_down() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(81))
    assert_true(keyboard.is_pressed(Key.DOWN))


def test_named_key_arrow_left() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(80))
    assert_true(keyboard.is_pressed(Key.LEFT))


def test_named_key_arrow_right() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(79))
    assert_true(keyboard.is_pressed(Key.RIGHT))


def test_named_key_home() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(74))
    assert_true(keyboard.is_pressed(Key.HOME))


def test_named_key_end() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(77))
    assert_true(keyboard.is_pressed(Key.END))


def test_named_key_page_up() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(75))
    assert_true(keyboard.is_pressed(Key.PAGE_UP))


def test_named_key_page_down() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(78))
    assert_true(keyboard.is_pressed(Key.PAGE_DOWN))


def test_named_key_insert() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(73))
    assert_true(keyboard.is_pressed(Key.INSERT))


def test_named_key_backspace() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(42))
    assert_true(keyboard.is_pressed(Key.BACKSPACE))


def test_named_key_tab() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(43))
    assert_true(keyboard.is_pressed(Key.TAB))


def test_named_key_delete() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(76))
    assert_true(keyboard.is_pressed(Key.DELETE))


def test_named_key_caps_lock() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key.CAPS_LOCK)
    assert_true(keyboard.is_pressed(Key.CAPS_LOCK))


def test_named_key_f1() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key.F1)
    assert_true(keyboard.is_pressed(Key.F1))


def test_named_key_f12() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key.F12)
    assert_true(keyboard.is_pressed(Key.F12))


def test_key_pressed_named_key() raises -> None:
    var keyboard = Keyboard()
    keyboard._just_pressed.set(Key.ESCAPE)
    assert_true(keyboard.just_pressed(Key.ESCAPE))
    assert_equal(keyboard.just_pressed(Key.SPACE), False)


def test_key_released_named_key() raises -> None:
    var keyboard = Keyboard()
    keyboard._just_released.set(Key.SPACE)
    assert_true(keyboard.just_released(Key.SPACE))
    assert_equal(keyboard.just_released(Key.ESCAPE), False)


def test_new_frame_clears_pressed_and_released() raises -> None:
    var keyboard = Keyboard()
    keyboard._just_pressed.set(Key(65))
    keyboard._just_released.set(Key(66))
    keyboard._new_frame()
    assert_equal(keyboard.just_pressed(Key(65)), False)
    assert_equal(keyboard.just_released(Key(66)), False)


def test_none_is_never_held() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key.A)
    assert_false(keyboard.is_pressed(Key.NONE))


def test_new_frame_leaves_held_keys_alone() raises -> None:
    var keyboard = Keyboard()
    keyboard._held.set(Key(65))
    keyboard._new_frame()
    assert_true(keyboard.is_pressed(Key(65)))


def test_focus_lost_releases_held_keys() raises -> None:
    # Alt-tabbing away while holding a key: its release goes to another
    # window, so without this it would stay down until pressed again.
    var context = Context()
    var events: List[Event] = [KeyDown(Key.D.value), KeyDown(Key.SHIFT.value)]
    _ = apply_events(events, Viewport(), context)
    assert_true(context.input.keyboard.is_pressed(Key.D))

    events = [FocusLost()]
    _ = apply_events(events, Viewport(), context)
    assert_false(context.input.keyboard.is_pressed(Key.D))
    assert_true(context.input.keyboard.just_released(Key.D))

    _ = apply_events([], Viewport(), context)
    assert_false(context.input.keyboard.just_released(Key.D))


def test_escape_is_an_ordinary_key() raises -> None:
    var context = Context()
    var events = List[Event]()
    events.append(KeyDown(Key.ESCAPE.value))
    var quit = apply_events(events, Viewport(), context)
    assert_false(quit)
    assert_true(context.input.keyboard.just_pressed(Key.ESCAPE))


def test_a_keyboard_prints_in_keyword_form() raises -> None:
    var keyboard = Keyboard()
    keyboard.key = Key.A
    keyboard.text = "a"
    assert_equal(String(keyboard), "Keyboard(key=Key.A, text='a')")


def test_two_taps_in_one_frame_are_two_presses() raises -> None:
    # The flags see one press; the events keep both.
    var context = Context()
    var events: List[Event] = [
        KeyDown(Key.SPACE.value),
        KeyUp(Key.SPACE.value),
        KeyDown(Key.SPACE.value),
    ]
    _ = apply_events(events, Viewport(), context)
    var presses = 0
    for event in context.input.keyboard.events():
        if event.is_press(Key.SPACE):
            presses += 1
    assert_equal(presses, 2)
    assert_true(context.input.keyboard.events()[1].is_release(Key.SPACE))
    assert_true(context.input.keyboard.just_pressed(Key.SPACE))


def test_events_keep_the_order_keys_went_down() raises -> None:
    var context = Context()
    var events: List[Event] = [KeyDown(Key.B.value), KeyDown(Key.A.value)]
    _ = apply_events(events, Viewport(), context)
    ref log = context.input.keyboard.events()
    assert_equal(len(log), 2)
    assert_equal(log[0].key, Key.B)
    assert_equal(log[1].key, Key.A)


def test_a_held_keys_key_down_is_a_repeat() raises -> None:
    var context = Context()
    var events: List[Event] = [KeyDown(Key.A.value), KeyDown(Key.A.value)]
    _ = apply_events(events, Viewport(), context)
    ref log = context.input.keyboard.events()
    assert_equal(log[0].kind, KeyboardEventKind.PRESS)
    assert_equal(log[1].kind, KeyboardEventKind.REPEAT)
    assert_false(log[1].is_press(Key.A))


def test_typed_text_comes_between_its_keys() raises -> None:
    var context = Context()
    var events: List[Event] = [
        KeyDown(Key.A.value),
        TextInput("a"),
        KeyUp(Key.A.value),
    ]
    _ = apply_events(events, Viewport(), context)
    ref log = context.input.keyboard.events()
    assert_equal(log[1].kind, KeyboardEventKind.TEXT)
    assert_equal(log[1].text, "a")
    assert_equal(log[1].key, Key.NONE)
    assert_equal(log[0].text, "")


def test_an_event_keeps_the_modifiers_held_at_the_time() raises -> None:
    var context = Context()
    var events: List[Event] = [
        KeyDown(Key.A.value),
        KeyDown(Key.LEFT_SHIFT.value),
        KeyDown(Key.B.value),
    ]
    _ = apply_events(events, Viewport(), context)
    ref log = context.input.keyboard.events()
    assert_false(log[0].shift)
    assert_true(log[2].shift)
    assert_false(log[2].ctrl)


def test_focus_lost_releases_each_held_key_as_an_event() raises -> None:
    # The log agrees with the flags, which release what was held.
    var context = Context()
    var events: List[Event] = [KeyDown(Key.D.value), KeyDown(Key.W.value)]
    _ = apply_events(events, Viewport(), context)
    events = [FocusLost()]
    _ = apply_events(events, Viewport(), context)
    ref log = context.input.keyboard.events()
    assert_equal(len(log), 2)
    assert_true(log[0].is_release(Key.D))
    assert_true(log[1].is_release(Key.W))


def test_a_key_let_go_after_focus_lost_is_released_once() raises -> None:
    # Focus loss already released W, so the KeyUp that follows the window's
    # return logs nothing more.
    var context = Context()
    var events: List[Event] = [KeyDown(Key.W.value)]
    _ = apply_events(events, Viewport(), context)
    events = [FocusLost()]
    _ = apply_events(events, Viewport(), context)
    events = [KeyUp(Key.W.value)]
    _ = apply_events(events, Viewport(), context)
    assert_equal(len(context.input.keyboard.events()), 0)
    assert_false(context.input.keyboard.just_released(Key.W))


def test_events_clear_each_frame() raises -> None:
    var context = Context()
    var events: List[Event] = [KeyDown(Key.A.value)]
    _ = apply_events(events, Viewport(), context)
    _ = apply_events([], Viewport(), context)
    assert_equal(len(context.input.keyboard.events()), 0)


def test_an_events_time_is_on_the_real_clock() raises -> None:
    var context = Context()
    context.time._start(2_000_000_000)
    var events: List[Event] = [
        KeyDown(Key.A.value, timestamp=2_250_000_000),
        TextInput("a", timestamp=2_250_000_001),
        KeyUp(Key.A.value, timestamp=2_500_000_000),
    ]
    _ = apply_events(events, Viewport(), context)
    ref log = context.input.keyboard.events()
    assert_almost_equal(log[0].time, 0.25)
    assert_almost_equal(log[2].time, 0.5)


def test_a_keyboard_event_prints_in_keyword_form() raises -> None:
    var event = KeyboardEvent(
        KeyboardEventKind.PRESS, Key.A, shift=True, time=0.5
    )
    assert_equal(
        String(event),
        (
            "KeyboardEvent(kind=KeyboardEventKind.PRESS, key=Key.A, text='',"
            " ctrl=False, shift=True, alt=False, super_key=False, time=0.5)"
        ),
    )
    assert_equal(String(KeyboardEventKind.TEXT), "KeyboardEventKind.TEXT")
    assert_equal(String(KeyboardEventKind(9)), "KeyboardEventKind(9)")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
