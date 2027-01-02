from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.input.input import Input
from create.input.keyboard_event import KeyboardEvent, _KeyboardEventKind
from create.input.key import Key
from create.app.app import App
from create.drawing._viewport import Viewport
from create.app._events import apply_events
from create.app._platform.event import (
    Event,
    FocusLost,
    KeyDown,
    KeyUp,
    TextInput,
)


def test_key_prints_as_its_constant() raises -> None:
    assert_equal(String(Key.PAGE_UP), "Key.PAGE_UP")
    assert_equal(String(Key.ZERO), "Key.ZERO")
    assert_equal(String(Key.SHIFT), "Key.SHIFT")
    assert_equal(String(Key(56)), "Key.SLASH")
    assert_equal(String(Key(300)), "Key(300)")
    for i in range(-4, 512):
        assert_equal(Key(i).value(), i)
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


def test_less_common_keys_have_names() raises -> None:
    # Each name with SDL's scancode for it.
    var keys: List[Tuple[String, Int]] = [
        ("PRINT_SCREEN", 70),
        ("SCROLL_LOCK", 71),
        ("PAUSE", 72),
        ("NUM_LOCK", 83),
        ("NUMPAD_DIVIDE", 84),
        ("NUMPAD_MULTIPLY", 85),
        ("NUMPAD_MINUS", 86),
        ("NUMPAD_PLUS", 87),
        ("NUMPAD_ENTER", 88),
        ("NUMPAD_ONE", 89),
        ("NUMPAD_TWO", 90),
        ("NUMPAD_THREE", 91),
        ("NUMPAD_FOUR", 92),
        ("NUMPAD_FIVE", 93),
        ("NUMPAD_SIX", 94),
        ("NUMPAD_SEVEN", 95),
        ("NUMPAD_EIGHT", 96),
        ("NUMPAD_NINE", 97),
        ("NUMPAD_ZERO", 98),
        ("NUMPAD_PERIOD", 99),
        ("NON_US_BACKSLASH", 100),
        ("MENU", 101),
        ("NUMPAD_EQUALS", 103),
        ("F13", 104),
        ("F14", 105),
        ("F15", 106),
        ("F16", 107),
        ("F17", 108),
        ("F18", 109),
        ("F19", 110),
        ("F20", 111),
        ("F21", 112),
        ("F22", 113),
        ("F23", 114),
        ("F24", 115),
    ]
    for entry in keys:
        assert_equal(Key.from_name(entry[0]).value(), Key(entry[1]))
        assert_equal(String(Key(entry[1])), "Key." + entry[0])


def test_numpad_keys_are_apart_from_the_main_keyboard() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key.NUMPAD_ENTER)
    assert_true(input.is_pressed(Key.NUMPAD_ENTER))
    assert_false(input.is_pressed(Key.ENTER))
    assert_equal(Key.from_name("8").value(), Key.EIGHT)
    assert_equal(Key.from_name("numpad_eight").value(), Key.NUMPAD_EIGHT)


def test_no_keys_down_initially() raises -> None:
    var input = Input()
    assert_equal(input.is_pressed(Key(65)), False)
    assert_equal(input.is_pressed(Key.A), False)


def test_key_down_by_scancode() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(65))
    assert_true(input.is_pressed(Key(65)))
    assert_equal(input.is_pressed(Key(66)), False)


def test_key_pressed_scancode() raises -> None:
    var input = Input()
    input._keyboard._just_pressed.set(Key(65))
    assert_true(input.just_pressed(Key(65)))
    assert_equal(input.just_pressed(Key(66)), False)


def test_key_released_scancode() raises -> None:
    var input = Input()
    input._keyboard._just_released.set(Key(65))
    assert_true(input.just_released(Key(65)))
    assert_equal(input.just_released(Key(66)), False)


def test_multiple_keys_held() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(4))  # a
    input._keyboard._held.set(Key(7))  # d
    assert_true(input.is_pressed(Key.A))
    assert_true(input.is_pressed(Key.D))
    assert_equal(input.is_pressed(Key.W), False)


def test_named_key_escape() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key.ESCAPE)
    assert_true(input.is_pressed(Key.ESCAPE))


def test_named_key_space() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key.SPACE)
    assert_true(input.is_pressed(Key.SPACE))


def test_named_key_enter() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key.ENTER)
    assert_true(input.is_pressed(Key.ENTER))


def test_named_key_arrow_up() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key.UP)
    assert_true(input.is_pressed(Key.UP))


def test_named_key_ctrl_both_sides() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key.LEFT_CTRL)
    assert_true(input.is_pressed(Key.CTRL))
    input._keyboard._held.clear_all()
    input._keyboard._held.set(Key.RIGHT_CTRL)
    assert_true(input.is_pressed(Key.CTRL))


def test_key_initial() raises -> None:
    var input = Input()
    assert_equal(input.keyboard_key, Key.NONE)


def test_key_is_the_most_recent_press_and_outlives_release() raises -> None:
    var app = App()
    var events = List[Event]()
    events.append(KeyDown(Key.A.value()))
    events.append(KeyDown(Key.B.value()))
    events.append(KeyUp(Key.B.value()))
    _ = apply_events(events, Viewport(), app)
    assert_equal(app.input.keyboard_key, Key.B)


def test_key_ignores_auto_repeat_of_a_held_key() raises -> None:
    var app = App()
    var events = List[Event]()
    events.append(KeyDown(Key.A.value()))
    events.append(KeyDown(Key.B.value()))
    events.append(KeyDown(Key.A.value()))
    _ = apply_events(events, Viewport(), app)
    assert_equal(app.input.keyboard_key, Key.B)


def test_key_typed_counts_a_press_and_each_auto_repeat() raises -> None:
    var app = App()
    var events = List[Event]()
    events.append(KeyDown(Key.BACKSPACE.value()))
    _ = apply_events(events, Viewport(), app)
    assert_true(app.input.just_typed(Key.BACKSPACE))
    assert_true(app.input.just_pressed(Key.BACKSPACE))

    # Held, then auto-repeated: typed again, but not a new press.
    events.clear()
    _ = apply_events(events, Viewport(), app)
    assert_false(app.input.just_typed(Key.BACKSPACE))
    events.append(KeyDown(Key.BACKSPACE.value()))
    _ = apply_events(events, Viewport(), app)
    assert_true(app.input.just_typed(Key.BACKSPACE))
    assert_false(app.input.just_pressed(Key.BACKSPACE))


def test_text_joins_a_frames_input_and_clears_the_next() raises -> None:
    var app = App()
    var events = List[Event]()
    events.append(TextInput("h"))
    events.append(TextInput("é"))
    _ = apply_events(events, Viewport(), app)
    assert_equal(app.input.typed_text, "hé")

    events.clear()
    _ = apply_events(events, Viewport(), app)
    assert_equal(app.input.typed_text, "")


def test_scancodes_past_the_named_keys() raises -> None:
    # AltGr's `MODE` (257) and the last scancode SDL has room for (511):
    # keys without a constant are still keys.
    var app = App()
    var events = List[Event]()
    for scancode in [257, 511]:
        events.append(KeyDown(scancode))
    _ = apply_events(events, Viewport(), app)
    for scancode in [257, 511]:
        assert_true(app.input.is_pressed(Key(scancode)))
        assert_true(app.input.just_pressed(Key(scancode)))

    events.clear()
    events.append(KeyUp(257))
    _ = apply_events(events, Viewport(), app)
    assert_false(app.input.is_pressed(Key(257)))
    assert_true(app.input.just_released(Key(257)))
    assert_true(app.input.is_pressed(Key(511)))


def test_keys_are_positions_on_a_us_layout() raises -> None:
    # SDL's scancodes, which name a key by where it sits whatever the layout
    # prints on it: W is the key AZERTY labels Z.
    assert_equal(Key.A.value(), 4)
    assert_equal(Key.W.value(), 26)
    assert_equal(Key.Z.value(), 29)
    assert_equal(Key.ONE.value(), 30)
    assert_equal(Key.ZERO.value(), 39)
    assert_equal(Key.ESCAPE.value(), 41)
    assert_equal(Key.SPACE.value(), 44)
    assert_equal(Key.UP.value(), 82)
    assert_equal(Key.LEFT_CTRL.value(), 224)
    assert_equal(Key.RIGHT_SUPER.value(), 231)


def test_named_key_shift_both_sides() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(225))  # left shift
    assert_true(input.is_pressed(Key.SHIFT))
    input._keyboard._held.clear_all()
    input._keyboard._held.set(Key(229))  # right shift
    assert_true(input.is_pressed(Key.SHIFT))


def test_the_second_side_of_a_modifier_is_no_new_press() raises -> None:
    var app = App()
    _ = apply_events([KeyDown(Key.LEFT_SHIFT.value())], Viewport(), app)
    assert_true(app.input.just_pressed(Key.SHIFT))
    assert_true(app.input.just_typed(Key.SHIFT))

    _ = apply_events([KeyDown(Key.RIGHT_SHIFT.value())], Viewport(), app)
    assert_true(app.input.just_pressed(Key.RIGHT_SHIFT))
    assert_false(app.input.just_pressed(Key.SHIFT))
    assert_false(app.input.just_typed(Key.SHIFT))

    _ = apply_events([KeyUp(Key.LEFT_SHIFT.value())], Viewport(), app)
    assert_true(app.input.just_released(Key.LEFT_SHIFT))
    assert_false(app.input.just_released(Key.SHIFT))
    assert_true(app.input.is_pressed(Key.SHIFT))

    _ = apply_events([KeyUp(Key.RIGHT_SHIFT.value())], Viewport(), app)
    assert_true(app.input.just_released(Key.SHIFT))
    assert_false(app.input.is_pressed(Key.SHIFT))


def test_focus_lost_releases_an_either_side_modifier() raises -> None:
    var app = App()
    _ = apply_events([KeyDown(Key.RIGHT_ALT.value())], Viewport(), app)
    _ = apply_events([FocusLost()], Viewport(), app)
    assert_true(app.input.just_released(Key.ALT))


def test_named_key_left_shift_specific() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(225))
    assert_true(input.is_pressed(Key.LEFT_SHIFT))
    assert_equal(input.is_pressed(Key.RIGHT_SHIFT), False)


def test_named_key_alt_both_sides() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(226))  # left alt
    assert_true(input.is_pressed(Key.ALT))
    input._keyboard._held.clear_all()
    input._keyboard._held.set(Key(230))  # right alt
    assert_true(input.is_pressed(Key.ALT))


def test_named_key_super_both_sides() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(227))  # left super
    assert_true(input.is_pressed(Key.SUPER))
    input._keyboard._held.clear_all()
    input._keyboard._held.set(Key(231))  # right super
    assert_true(input.is_pressed(Key.SUPER))


def test_named_key_arrow_down() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(81))
    assert_true(input.is_pressed(Key.DOWN))


def test_named_key_arrow_left() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(80))
    assert_true(input.is_pressed(Key.LEFT))


def test_named_key_arrow_right() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(79))
    assert_true(input.is_pressed(Key.RIGHT))


def test_named_key_home() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(74))
    assert_true(input.is_pressed(Key.HOME))


def test_named_key_end() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(77))
    assert_true(input.is_pressed(Key.END))


def test_named_key_page_up() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(75))
    assert_true(input.is_pressed(Key.PAGE_UP))


def test_named_key_page_down() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(78))
    assert_true(input.is_pressed(Key.PAGE_DOWN))


def test_named_key_insert() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(73))
    assert_true(input.is_pressed(Key.INSERT))


def test_named_key_backspace() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(42))
    assert_true(input.is_pressed(Key.BACKSPACE))


def test_named_key_tab() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(43))
    assert_true(input.is_pressed(Key.TAB))


def test_named_key_delete() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(76))
    assert_true(input.is_pressed(Key.DELETE))


def test_named_key_caps_lock() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key.CAPS_LOCK)
    assert_true(input.is_pressed(Key.CAPS_LOCK))


def test_named_key_f1() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key.F1)
    assert_true(input.is_pressed(Key.F1))


def test_named_key_f12() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key.F12)
    assert_true(input.is_pressed(Key.F12))


def test_key_pressed_named_key() raises -> None:
    var input = Input()
    input._keyboard._just_pressed.set(Key.ESCAPE)
    assert_true(input.just_pressed(Key.ESCAPE))
    assert_equal(input.just_pressed(Key.SPACE), False)


def test_key_released_named_key() raises -> None:
    var input = Input()
    input._keyboard._just_released.set(Key.SPACE)
    assert_true(input.just_released(Key.SPACE))
    assert_equal(input.just_released(Key.ESCAPE), False)


def test_new_frame_clears_pressed_and_released() raises -> None:
    var input = Input()
    input._keyboard._just_pressed.set(Key(65))
    input._keyboard._just_released.set(Key(66))
    input._new_frame()
    assert_equal(input.just_pressed(Key(65)), False)
    assert_equal(input.just_released(Key(66)), False)


def test_a_scancode_past_sdls_last_is_no_key() raises -> None:
    var app = App()
    var events: List[Event] = [KeyDown(512), KeyUp(512)]
    _ = apply_events(events, Viewport(), app)
    assert_equal(app.input.keyboard_events()[0].key, Key.NONE)
    assert_false(app.input.is_pressed(Key.NONE))


def test_none_is_never_down() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key.A)
    assert_false(input.is_pressed(Key.NONE))


def test_a_key_without_a_scancode_never_reads_as_none() raises -> None:
    # SDL sends scancode 0 for a key it can't place. Its events are kept, for
    # a shortcut read by the key's label, but `Key.NONE` stays up.
    var app = App()
    var events: List[Event] = [KeyDown(Key.A.value()), KeyDown(0), KeyDown(0)]
    _ = apply_events(events, Viewport(), app)
    assert_false(app.input.is_pressed(Key.NONE))
    assert_false(app.input.just_pressed(Key.NONE))
    assert_false(app.input.just_typed(Key.NONE))
    assert_equal(app.input.keyboard_key, Key.A)
    assert_true(app.input.keyboard_events()[1].is_press())
    assert_true(app.input.keyboard_events()[2].is_repeat())

    events = [KeyUp(0)]
    _ = apply_events(events, Viewport(), app)
    assert_false(app.input.just_released(Key.NONE))
    assert_true(app.input.keyboard_events()[0].is_release())


def test_new_frame_leaves_held_keys_alone() raises -> None:
    var input = Input()
    input._keyboard._held.set(Key(65))
    input._new_frame()
    assert_true(input.is_pressed(Key(65)))


def test_focus_lost_releases_held_keys() raises -> None:
    # Alt-tabbing away while holding a key: its release goes to another
    # window, so without this it would stay down until pressed again.
    var app = App()
    var events: List[Event] = [
        KeyDown(Key.D.value()),
        KeyDown(Key.SHIFT.value()),
    ]
    _ = apply_events(events, Viewport(), app)
    assert_true(app.input.is_pressed(Key.D))

    events = [FocusLost()]
    _ = apply_events(events, Viewport(), app)
    assert_false(app.input.is_pressed(Key.D))
    assert_true(app.input.just_released(Key.D))

    _ = apply_events([], Viewport(), app)
    assert_false(app.input.just_released(Key.D))


def test_escape_is_an_ordinary_key() raises -> None:
    var app = App()
    var events = List[Event]()
    events.append(KeyDown(Key.ESCAPE.value()))
    var quit = apply_events(events, Viewport(), app)
    assert_false(quit)
    assert_true(app.input.just_pressed(Key.ESCAPE))


def test_two_taps_in_one_frame_are_two_presses() raises -> None:
    # The flags see one press; the events keep both.
    var app = App()
    var events: List[Event] = [
        KeyDown(Key.SPACE.value()),
        KeyUp(Key.SPACE.value()),
        KeyDown(Key.SPACE.value()),
    ]
    _ = apply_events(events, Viewport(), app)
    var presses = 0
    for event in app.input.keyboard_events():
        if event.is_press(Key.SPACE):
            presses += 1
    assert_equal(presses, 2)
    assert_true(app.input.keyboard_events()[1].is_release(Key.SPACE))
    assert_true(app.input.just_pressed(Key.SPACE))


def test_an_event_matches_either_side_of_a_modifier() raises -> None:
    var sides: List[Tuple[Key, Key, Key]] = [
        (Key.CTRL, Key.LEFT_CTRL, Key.RIGHT_CTRL),
        (Key.SHIFT, Key.LEFT_SHIFT, Key.RIGHT_SHIFT),
        (Key.ALT, Key.LEFT_ALT, Key.RIGHT_ALT),
        (Key.SUPER, Key.LEFT_SUPER, Key.RIGHT_SUPER),
    ]
    for entry in sides:
        var either = entry[0]
        for side in [entry[1], entry[2]]:
            var app = App()
            var events: List[Event] = [
                KeyDown(side.value()),
                KeyDown(side.value()),
                KeyUp(side.value()),
            ]
            _ = apply_events(events, Viewport(), app)
            ref log = app.input.keyboard_events()
            assert_true(log[0].is_press(either))
            assert_true(log[0].is_press(side))
            assert_false(log[0].is_press(Key.A))
            assert_true(log[1].is_repeat(either))
            assert_true(log[2].is_release(either))
            assert_equal(log[0].key, side)


def test_events_keep_the_order_keys_went_down() raises -> None:
    var app = App()
    var events: List[Event] = [KeyDown(Key.B.value()), KeyDown(Key.A.value())]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.keyboard_events()
    assert_equal(len(log), 2)
    assert_equal(log[0].key, Key.B)
    assert_equal(log[1].key, Key.A)


def test_a_held_keys_key_down_is_a_repeat() raises -> None:
    var app = App()
    var events: List[Event] = [KeyDown(Key.A.value()), KeyDown(Key.A.value())]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.keyboard_events()
    assert_true(log[0].is_press())
    assert_true(log[1].is_repeat())
    assert_false(log[1].is_press(Key.A))


def test_typed_text_comes_between_its_keys() raises -> None:
    var app = App()
    var events: List[Event] = [
        KeyDown(Key.A.value()),
        TextInput("a"),
        KeyUp(Key.A.value()),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.keyboard_events()
    assert_true(log[1].is_text())
    assert_equal(log[1].text, "a")
    assert_equal(log[1].key, Key.NONE)
    assert_equal(log[0].text, "")


def test_an_event_keeps_the_modifiers_held_at_the_time() raises -> None:
    var app = App()
    var events: List[Event] = [
        KeyDown(Key.A.value()),
        KeyDown(Key.LEFT_SHIFT.value()),
        KeyDown(Key.B.value()),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.keyboard_events()
    assert_false(log[0].shift)
    assert_true(log[2].shift)
    assert_false(log[2].ctrl)


def test_focus_lost_releases_each_held_key_as_an_event() raises -> None:
    # The log agrees with the flags, which release what was held.
    var app = App()
    var events: List[Event] = [KeyDown(Key.D.value()), KeyDown(Key.W.value())]
    _ = apply_events(events, Viewport(), app)
    events = [FocusLost()]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.keyboard_events()
    assert_equal(len(log), 2)
    assert_true(log[0].is_release(Key.D))
    assert_true(log[1].is_release(Key.W))


def test_a_key_let_go_after_focus_lost_is_released_once() raises -> None:
    # Focus loss already released W, so the KeyUp that follows the window's
    # return logs nothing more.
    var app = App()
    var events: List[Event] = [KeyDown(Key.W.value())]
    _ = apply_events(events, Viewport(), app)
    events = [FocusLost()]
    _ = apply_events(events, Viewport(), app)
    events = [KeyUp(Key.W.value())]
    _ = apply_events(events, Viewport(), app)
    assert_equal(len(app.input.keyboard_events()), 0)
    assert_false(app.input.just_released(Key.W))


def test_events_clear_each_frame() raises -> None:
    var app = App()
    var events: List[Event] = [KeyDown(Key.A.value())]
    _ = apply_events(events, Viewport(), app)
    _ = apply_events([], Viewport(), app)
    assert_equal(len(app.input.keyboard_events()), 0)


def test_an_events_time_is_on_the_real_clock() raises -> None:
    var app = App()
    app.time._start(2_000_000_000)
    var events: List[Event] = [
        KeyDown(Key.A.value(), timestamp=2_250_000_000),
        TextInput("a", timestamp=2_250_000_001),
        KeyUp(Key.A.value(), timestamp=2_500_000_000),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.keyboard_events()
    assert_almost_equal(log[0].time, 0.25)
    assert_almost_equal(log[2].time, 0.5)


def _kinds(event: KeyboardEvent) -> String:
    """The name of every `is_` method that is true of `event`."""
    var names = String()
    if event.is_press():
        names += "press "
    if event.is_repeat():
        names += "repeat "
    if event.is_release():
        names += "release "
    if event.is_text():
        names += "text "
    return names


def test_each_event_is_exactly_one_kind_whatever_the_key() raises -> None:
    var app = App()
    var events: List[Event] = [
        KeyDown(Key.A.value()),
        KeyDown(Key.A.value()),
        TextInput("a"),
        KeyUp(Key.A.value()),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.keyboard_events()
    assert_equal(_kinds(log[0]), "press ")
    assert_equal(_kinds(log[1]), "repeat ")
    assert_equal(_kinds(log[2]), "text ")
    assert_equal(_kinds(log[3]), "release ")


def test_naming_a_key_asks_about_that_one() raises -> None:
    var app = App()
    var events: List[Event] = [
        KeyDown(Key.A.value()),
        KeyDown(Key.A.value()),
        KeyUp(Key.A.value()),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.keyboard_events()
    assert_true(log[0].is_press(Key.A))
    assert_false(log[0].is_press(Key.B))
    assert_true(log[1].is_repeat(Key.A))
    assert_false(log[1].is_repeat(Key.B))
    assert_true(log[2].is_release(Key.A))
    assert_false(log[2].is_release(Key.B))


def test_a_keyboard_event_prints_what_happened() raises -> None:
    var event = KeyboardEvent(
        _kind=_KeyboardEventKind.PRESS, _key=Key.A, _shift=True, _time=0.5
    )
    assert_equal(
        String(event),
        (
            "KeyboardEvent(press, key=Key.A, text='',"
            " ctrl=False, shift=True, alt=False, super_key=False, time=0.5)"
        ),
    )


# AZERTY's keys here: `Key.W` is labelled Z, `Key.A` Q, and `Key.SEMICOLON` M.


def test_a_key_is_found_by_its_label() raises -> None:
    var app = App()
    _ = apply_events(
        [KeyDown(Key.W.value(), keycode=ord("z"))], Viewport(), app
    )
    assert_true(app.input.is_pressed(Key.Z, by_label=True))
    assert_true(app.input.just_pressed(Key.Z, by_label=True))
    assert_true(app.input.just_typed(Key.Z, by_label=True))
    assert_false(app.input.is_pressed(Key.W, by_label=True))
    assert_true(app.input.is_pressed(Key.W))
    assert_false(app.input.is_pressed(Key.Z))

    _ = apply_events(
        [KeyDown(Key.W.value(), keycode=ord("z"))], Viewport(), app
    )
    assert_false(app.input.just_pressed(Key.Z, by_label=True))
    assert_true(app.input.just_typed(Key.Z, by_label=True))

    _ = apply_events([KeyUp(Key.W.value())], Viewport(), app)
    assert_false(app.input.is_pressed(Key.Z, by_label=True))
    assert_true(app.input.just_released(Key.Z, by_label=True))
    assert_false(app.input.just_typed(Key.Z, by_label=True))


def test_an_event_is_found_by_its_label() raises -> None:
    var app = App()
    var events: List[Event] = [
        KeyDown(Key.W.value(), keycode=ord("z")),
        KeyDown(Key.W.value(), keycode=ord("z")),
        KeyUp(Key.W.value()),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.keyboard_events()
    assert_true(log[0].is_press(Key.Z, by_label=True))
    assert_false(log[0].is_press(Key.W, by_label=True))
    assert_true(log[0].is_press(Key.W))
    assert_true(log[1].is_repeat(Key.Z, by_label=True))
    assert_true(log[2].is_release(Key.Z, by_label=True))


def test_the_key_a_label_names() raises -> None:
    assert_equal(Key.SEMICOLON._labelled(ord("m")), Key.M)
    assert_equal(Key.ONE._labelled(ord("1")), Key.ONE)
    assert_equal(Key.M._labelled(ord(",")), Key.COMMA)
    # No label from SDL: the key's place on a US keyboard.
    assert_equal(Key.Q._labelled(0), Key.Q)
    # A character no US key is labelled with, `ö`, is no key.
    assert_equal(Key.SEMICOLON._labelled(0xF6), Key.NONE)
    # Delete's keycode is a control character, and F1's is above every one.
    assert_equal(Key.DELETE._labelled(127), Key.DELETE)
    assert_equal(Key.F1._labelled(0x4000003A), Key.F1)
    # R remapped to Escape, F13, or Space is not labelled R.
    assert_equal(Key.R._labelled(27), Key.NONE)
    assert_equal(Key.R._labelled(0x40000068), Key.NONE)
    assert_equal(Key.R._labelled(ord(" ")), Key.NONE)


def test_a_key_without_a_character_is_the_same_by_its_label() raises -> None:
    var app = App()
    for key in [Key.UP, Key.F1, Key.SPACE, Key.NUMPAD_ONE, Key.LEFT_SHIFT]:
        app._new_input_frame()
        app.input._key_down(key)
        assert_true(app.input.just_pressed(key, by_label=True))
        assert_true(app.input.keyboard_events()[0].is_press(key, by_label=True))
    assert_true(app.input.is_pressed(Key.SHIFT, by_label=True))
    assert_false(app.input.is_pressed(Key.NONE, by_label=True))


def test_a_held_key_keeps_its_label() raises -> None:
    # The layout changes from AZERTY to QWERTY while the key is held.
    var app = App()
    app.input._key_down(Key.W, ord("z"))
    app._new_input_frame()
    app.input._key_down(Key.W, ord("w"))
    assert_true(app.input.is_pressed(Key.Z, by_label=True))
    assert_false(app.input.is_pressed(Key.W, by_label=True))
    assert_true(app.input.just_typed(Key.Z, by_label=True))
    app._new_input_frame()
    app.input._key_up(Key.W)
    assert_true(app.input.just_released(Key.Z, by_label=True))


def test_two_keys_with_one_label_read_as_one() raises -> None:
    var app = App()
    app.input._key_down(Key.BACKSLASH, ord("\\"))
    app._new_input_frame()
    app.input._key_down(Key.NON_US_BACKSLASH, ord("\\"))
    assert_false(app.input.just_pressed(Key.BACKSLASH, by_label=True))
    app._new_input_frame()
    app.input._key_up(Key.BACKSLASH)
    assert_true(app.input.is_pressed(Key.BACKSLASH, by_label=True))
    assert_false(app.input.just_released(Key.BACKSLASH, by_label=True))
    app._new_input_frame()
    app.input._key_up(Key.NON_US_BACKSLASH)
    assert_true(app.input.just_released(Key.BACKSLASH, by_label=True))


def test_focus_lost_releases_a_key_by_its_label() raises -> None:
    var app = App()
    app.input._key_down(Key.W, ord("z"))
    _ = apply_events([FocusLost()], Viewport(), app)
    assert_false(app.input.is_pressed(Key.Z, by_label=True))
    assert_true(app.input.just_released(Key.Z, by_label=True))
    ref log = app.input.keyboard_events()
    assert_true(log[0].is_release(Key.Z, by_label=True))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
