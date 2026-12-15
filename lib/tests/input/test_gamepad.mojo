from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.app.context import Context
from create.input.gamepad import Gamepad
from create.input.gamepad_axis import GamepadAxis
from create.input.gamepad_event import GamepadEvent
from create.input.gamepad_event_kind import GamepadEventKind
from create.input.gamepad_button import GamepadButton
from create.app._events import apply_events
from create.drawing._viewport import Viewport
from create.app._window.event import (
    Event,
    GamepadAdded,
    GamepadAxisMoved,
    GamepadButtonDown,
    GamepadButtonUp,
    GamepadRemoved,
    FocusLost,
)
from create.math.vector import Vector


def _frame(mut context: Context, var events: List[Event]):
    _ = apply_events(events, Viewport(), context)


def test_no_gamepad_reads_disconnected_and_idle() raises -> None:
    var context = Context()
    var pad = context.input.gamepad()
    assert_false(pad.connected)
    assert_false(pad.is_pressed(GamepadButton.SOUTH))
    assert_equal(pad.left_stick, Vector.ZERO)
    assert_equal(pad.button, GamepadButton.NONE)
    assert_false(pad.is_pressed(GamepadButton.NONE))
    assert_false(context.input.gamepad(3).connected)


def test_added_gamepad_takes_slot_zero() raises -> None:
    var context = Context()
    _frame(context, [Event(GamepadAdded(42, "Pad 42"))])
    assert_true(context.input.gamepad().connected)
    assert_false(context.input.gamepad(1).connected)


def test_button_held_pressed_released_lifecycle() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, GamepadButton.START.value)),
        ],
    )
    var pad = context.input.gamepad()
    assert_true(pad.is_pressed(GamepadButton.START))
    assert_true(pad.just_pressed(GamepadButton.START))
    assert_equal(pad.button, GamepadButton.START)

    _frame(context, [])
    pad = context.input.gamepad()
    assert_true(pad.is_pressed(GamepadButton.START))
    assert_false(pad.just_pressed(GamepadButton.START))

    _frame(context, [Event(GamepadButtonUp(1, GamepadButton.START.value))])
    pad = context.input.gamepad()
    assert_false(pad.is_pressed(GamepadButton.START))
    assert_true(pad.just_released(GamepadButton.START))
    assert_equal(pad.button, GamepadButton.START)

    _frame(context, [])
    assert_false(context.input.gamepad().just_released(GamepadButton.START))


def test_events_reach_the_pad_they_name() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(10, "Pad 10")),
            Event(GamepadAdded(20, "Pad 20")),
            Event(GamepadButtonDown(20, GamepadButton.SOUTH.value)),
            Event(GamepadButtonDown(99, GamepadButton.EAST.value)),
        ],
    )
    assert_false(context.input.gamepad(0).is_pressed(GamepadButton.SOUTH))
    assert_true(context.input.gamepad(1).is_pressed(GamepadButton.SOUTH))
    assert_false(context.input.gamepad(0).is_pressed(GamepadButton.EAST))
    assert_false(context.input.gamepad(1).is_pressed(GamepadButton.EAST))


def test_stick_is_y_up() raises -> None:
    var context = Context()
    # SDL reports pushing up as negative y.
    _frame(
        context,
        [Event(GamepadAdded(1, "Pad 1")), Event(GamepadAxisMoved(1, 1, -1.0))],
    )
    var stick = context.input.gamepad().left_stick
    assert_almost_equal(stick.x, 0.0)
    assert_almost_equal(stick.y, 1.0)


def test_stick_inside_dead_zone_reads_zero() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAxisMoved(1, 2, 0.15)),
            Event(GamepadAxisMoved(1, 3, 0.1)),
        ],
    )
    assert_equal(context.input.gamepad().right_stick, Vector.ZERO)


def test_stick_rescales_past_dead_zone() raises -> None:
    var context = Context()
    var half = Gamepad.STICK_DEAD_ZONE + (1.0 - Gamepad.STICK_DEAD_ZONE) / 2
    _frame(
        context,
        [Event(GamepadAdded(1, "Pad 1")), Event(GamepadAxisMoved(1, 0, half))],
    )
    assert_almost_equal(context.input.gamepad().left_stick.x, 0.5)


def test_diagonal_stick_capped_at_unit_length() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAxisMoved(1, 0, 1.0)),
            Event(GamepadAxisMoved(1, 1, 1.0)),
        ],
    )
    var stick = context.input.gamepad().left_stick
    assert_almost_equal(stick.magnitude(), 1.0)
    assert_true(stick.x > 0 and stick.y < 0)


def test_triggers() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAxisMoved(1, 4, 0.25)),
            Event(GamepadAxisMoved(1, 5, 1.0)),
        ],
    )
    assert_equal(context.input.gamepad().left_trigger, 0.25)
    assert_equal(context.input.gamepad().right_trigger, 1.0)


def test_removed_pad_frees_its_slot_and_others_stay() raises -> None:
    var context = Context()
    _frame(
        context,
        [Event(GamepadAdded(1, "Pad 1")), Event(GamepadAdded(2, "Pad 2"))],
    )
    _frame(
        context,
        [
            Event(GamepadButtonDown(1, GamepadButton.SOUTH.value)),
            Event(GamepadRemoved(1)),
        ],
    )
    assert_false(context.input.gamepad(0).connected)
    assert_false(context.input.gamepad(0).is_pressed(GamepadButton.SOUTH))
    assert_true(context.input.gamepad(1).connected)

    _frame(
        context,
        [
            Event(GamepadAdded(3, "Pad 3")),
            Event(GamepadButtonDown(3, GamepadButton.EAST.value)),
        ],
    )
    assert_true(context.input.gamepad(0).connected)
    assert_true(context.input.gamepad(0).is_pressed(GamepadButton.EAST))
    assert_false(context.input.gamepad(2).connected)


def test_duplicate_add_keeps_one_slot() raises -> None:
    var context = Context()
    _frame(
        context,
        [Event(GamepadAdded(5, "Pad 5")), Event(GamepadAdded(5, "Pad 5"))],
    )
    assert_false(context.input.gamepad(1).connected)


def test_connect_edge_lasts_one_frame_and_carries_the_name() raises -> None:
    var context = Context()
    _frame(context, [Event(GamepadAdded(4, "Pad 4"))])
    var pad = context.input.gamepad()
    assert_true(pad.connected_this_frame)
    assert_false(pad.disconnected_this_frame)
    assert_equal(pad.name, "Pad 4")
    _frame(context, [])
    pad = context.input.gamepad()
    assert_false(pad.connected_this_frame)
    assert_equal(pad.name, "Pad 4")


def test_disconnect_edge_keeps_the_name_for_its_frame() raises -> None:
    var context = Context()
    _frame(context, [Event(GamepadAdded(4, "Pad 4"))])
    _frame(context, [Event(GamepadRemoved(4))])
    var pad = context.input.gamepad()
    assert_false(pad.connected)
    assert_true(pad.disconnected_this_frame)
    assert_equal(pad.name, "Pad 4")
    _frame(context, [])
    pad = context.input.gamepad()
    assert_false(pad.disconnected_this_frame)
    assert_equal(pad.name, "")


def test_pad_replacing_one_that_left_this_frame_keeps_both_edges() raises -> (
    None
):
    var context = Context()
    _frame(context, [Event(GamepadAdded(1, "Old"))])
    _frame(context, [Event(GamepadRemoved(1)), Event(GamepadAdded(2, "New"))])
    var pad = context.input.gamepad()
    assert_true(pad.connected)
    assert_true(pad.connected_this_frame)
    assert_true(pad.disconnected_this_frame)
    assert_equal(pad.name, "New")


def test_pad_replacing_one_that_left_this_frame_keeps_its_events_and_edges() raises -> (
    None
):
    # The slot's events and flags agree: the release the old pad's leaving
    # logged is also its `just_released`.
    var context = Context()
    _frame(context, [Event(GamepadAdded(1, "Old"))])
    _frame(
        context,
        [
            Event(GamepadButtonDown(1, GamepadButton.SOUTH.value)),
            Event(GamepadButtonDown(1, GamepadButton.EAST.value)),
            Event(GamepadButtonUp(1, GamepadButton.SOUTH.value)),
            Event(GamepadRemoved(1)),
            Event(GamepadAdded(2, "New")),
        ],
    )
    var pad = context.input.gamepad()
    ref log = pad.events()
    assert_equal(len(log), 4)
    assert_true(log[2].is_release(GamepadButton.SOUTH))
    assert_true(log[3].is_release(GamepadButton.EAST))
    assert_true(pad.just_pressed(GamepadButton.SOUTH))
    assert_true(pad.just_pressed(GamepadButton.EAST))
    assert_true(pad.just_released(GamepadButton.SOUTH))
    assert_true(pad.just_released(GamepadButton.EAST))
    assert_false(pad.is_pressed(GamepadButton.EAST))


def test_a_button_let_go_after_focus_lost_is_released_once() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, GamepadButton.SOUTH.value)),
        ],
    )
    _frame(context, [Event(FocusLost())])
    _frame(context, [Event(GamepadButtonUp(1, GamepadButton.SOUTH.value))])
    var pad = context.input.gamepad()
    assert_equal(len(pad.events()), 0)
    assert_false(pad.just_released(GamepadButton.SOUTH))


def test_rumble_queues_for_a_connected_pad_only() raises -> None:
    var context = Context()
    context.input.rumble(0.5)
    assert_equal(len(context.input._rumbles), 0)
    _frame(context, [Event(GamepadAdded(9, "Pad 9"))])
    context.input.rumble(0.25, low_frequency=0.5, high_frequency=0.0)
    context.input.rumble(1.0, player=1)
    assert_equal(len(context.input._rumbles), 1)
    var rumble = context.input._rumbles[0]
    assert_equal(rumble.id, 9)
    assert_equal(rumble.low_frequency, 0.5)
    assert_equal(rumble.high_frequency, 0.0)
    assert_equal(rumble.seconds, 0.25)


def test_rumbles_are_dropped_at_the_next_frame() raises -> None:
    var context = Context()
    _frame(context, [Event(GamepadAdded(9, "Pad 9"))])
    context.input.rumble(0.2)
    context._advance_frame(16_000_000)
    assert_equal(len(context.input._rumbles), 0)


def test_prints_keyword_form() raises -> None:
    assert_equal(
        String(Gamepad()),
        (
            "Gamepad(connected=False, connected_this_frame=False,"
            " disconnected_this_frame=False, name='',"
            " left_stick=Vector(0.0, 0.0), right_stick=Vector(0.0, 0.0),"
            " left_trigger=0.0, right_trigger=0.0, button=GamepadButton.NONE)"
        ),
    )


def test_gamepad_button_prints_as_source() raises -> None:
    assert_equal(String(GamepadButton.SOUTH), "GamepadButton.SOUTH")
    assert_equal(String(GamepadButton.NONE), "GamepadButton.NONE")
    assert_equal(String(GamepadButton(40)), "GamepadButton(40)")


def test_disconnecting_releases_what_the_pad_held() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, GamepadButton.SOUTH.value)),
        ],
    )
    _frame(context, [Event(GamepadRemoved(1))])
    var pad = context.input.gamepad()
    assert_false(pad.is_pressed(GamepadButton.SOUTH))
    assert_true(pad.just_released(GamepadButton.SOUTH))

    _frame(context, [])
    assert_false(context.input.gamepad().just_released(GamepadButton.SOUTH))


def test_focus_lost_releases_pad_buttons() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, GamepadButton.SOUTH.value)),
        ],
    )
    _frame(context, [Event(FocusLost())])
    assert_false(context.input.gamepad().is_pressed(GamepadButton.SOUTH))
    assert_true(context.input.gamepad().just_released(GamepadButton.SOUTH))


def _pull(mut context: Context, value: Float64):
    # SDL's right trigger axis is 5.
    _frame(context, [Event(GamepadAxisMoved(1, 5, value))])


def test_a_trigger_reads_as_a_button_with_edges() raises -> None:
    var context = Context()
    _frame(context, [Event(GamepadAdded(1, "Pad 1"))])
    _pull(context, 0.3)
    assert_false(context.input.gamepad().is_pressed(GamepadButton.RIGHT_TRIGGER))

    _pull(context, 0.6)
    var pad = context.input.gamepad()
    assert_true(pad.is_pressed(GamepadButton.RIGHT_TRIGGER))
    assert_true(pad.just_pressed(GamepadButton.RIGHT_TRIGGER))
    assert_equal(pad.button, GamepadButton.RIGHT_TRIGGER)
    assert_false(pad.is_pressed(GamepadButton.LEFT_TRIGGER))

    _pull(context, 1.0)
    assert_false(
        context.input.gamepad().just_pressed(GamepadButton.RIGHT_TRIGGER)
    )

    _pull(context, 0.0)
    pad = context.input.gamepad()
    assert_false(pad.is_pressed(GamepadButton.RIGHT_TRIGGER))
    assert_true(pad.just_released(GamepadButton.RIGHT_TRIGGER))


def test_a_trigger_near_halfway_does_not_flicker() raises -> None:
    # Pressed at 0.5, released only below 0.4: a pull wavering between the
    # two is one press, not one a frame.
    var context = Context()
    _frame(context, [Event(GamepadAdded(1, "Pad 1"))])
    _pull(context, 0.5)
    assert_true(
        context.input.gamepad().just_pressed(GamepadButton.RIGHT_TRIGGER)
    )
    for value in [0.45, 0.52, 0.41, 0.49]:
        _pull(context, value)
        var pad = context.input.gamepad()
        assert_true(pad.is_pressed(GamepadButton.RIGHT_TRIGGER))
        assert_false(pad.just_pressed(GamepadButton.RIGHT_TRIGGER))
        assert_false(pad.just_released(GamepadButton.RIGHT_TRIGGER))
    _pull(context, 0.39)
    assert_true(
        context.input.gamepad().just_released(GamepadButton.RIGHT_TRIGGER)
    )


def test_trigger_buttons_print_as_their_constants() raises -> None:
    assert_equal(
        String(GamepadButton.LEFT_TRIGGER), "GamepadButton.LEFT_TRIGGER"
    )


def test_gamepad_button_from_name() raises -> None:
    assert_equal(GamepadButton.from_name("south").value(), GamepadButton.SOUTH)
    assert_equal(
        GamepadButton.from_name("Right_Trigger").value(),
        GamepadButton.RIGHT_TRIGGER,
    )
    assert_false(GamepadButton.from_name("a"))


def test_two_taps_in_one_frame_are_two_presses() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, GamepadButton.SOUTH.value)),
            Event(GamepadButtonUp(1, GamepadButton.SOUTH.value)),
            Event(GamepadButtonDown(1, GamepadButton.SOUTH.value)),
        ],
    )
    var pad = context.input.gamepad()
    ref log = pad.events()
    assert_equal(len(log), 3)
    assert_true(log[0].is_press(GamepadButton.SOUTH))
    assert_true(log[1].is_release(GamepadButton.SOUTH))
    assert_true(log[2].is_press(GamepadButton.SOUTH))
    assert_true(pad.just_pressed(GamepadButton.SOUTH))


def test_axis_events_are_raw_and_y_up() raises -> None:
    # Before the dead zone, so a small move still shows; y flipped as the
    # sticks are.
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAxisMoved(1, 0, 0.1)),
            Event(GamepadAxisMoved(1, 1, -0.5)),
        ],
    )
    var pad = context.input.gamepad()
    ref log = pad.events()
    assert_equal(log[0].kind, GamepadEventKind.AXIS)
    assert_equal(log[0].axis, GamepadAxis.LEFT_X)
    assert_almost_equal(log[0].value, 0.1)
    assert_equal(log[1].axis, GamepadAxis.LEFT_Y)
    assert_almost_equal(log[1].value, 0.5)
    assert_equal(log[1].button, GamepadButton.NONE)


def test_a_trigger_pull_is_an_axis_then_a_press() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAxisMoved(1, 5, 0.3)),
            Event(GamepadAxisMoved(1, 5, 0.9)),
        ],
    )
    var pad = context.input.gamepad()
    ref log = pad.events()
    assert_equal(len(log), 3)
    assert_equal(log[1].axis, GamepadAxis.RIGHT_TRIGGER)
    assert_true(log[2].is_press(GamepadButton.RIGHT_TRIGGER))


def test_an_unplugged_pad_releases_what_it_held() raises -> None:
    var context = Context()
    _frame(context, [Event(GamepadAdded(1, "Pad 1"))])
    _frame(
        context,
        [
            Event(GamepadButtonDown(1, GamepadButton.EAST.value)),
            Event(GamepadRemoved(1)),
        ],
    )
    var pad = context.input.gamepad()
    ref log = pad.events()
    assert_equal(len(log), 2)
    assert_true(log[0].is_press(GamepadButton.EAST))
    assert_true(log[1].is_release(GamepadButton.EAST))


def test_focus_lost_releases_each_held_button_as_an_event() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, GamepadButton.NORTH.value)),
        ],
    )
    _frame(context, [Event(FocusLost())])
    var pad = context.input.gamepad()
    assert_equal(len(pad.events()), 1)
    assert_true(pad.events()[0].is_release(GamepadButton.NORTH))


def test_gamepad_events_clear_each_frame() raises -> None:
    var context = Context()
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, GamepadButton.NORTH.value)),
        ],
    )
    _frame(context, [])
    assert_equal(len(context.input.gamepad().events()), 0)


def test_a_gamepad_events_time_is_on_the_real_clock() raises -> None:
    var context = Context()
    context.time._start(3_000_000_000)
    _frame(
        context,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(
                GamepadButtonDown(
                    1, GamepadButton.SOUTH.value, timestamp=3_400_000_000
                )
            ),
            Event(GamepadAxisMoved(1, 0, 1.0, timestamp=3_500_000_000)),
        ],
    )
    var pad = context.input.gamepad()
    assert_almost_equal(pad.events()[0].time, 0.4)
    assert_almost_equal(pad.events()[1].time, 0.5)


def test_a_gamepad_event_prints_in_keyword_form() raises -> None:
    var event = GamepadEvent(
        GamepadEventKind.AXIS, axis=GamepadAxis.LEFT_Y, value=0.5, time=2
    )
    assert_equal(
        String(event),
        (
            "GamepadEvent(kind=GamepadEventKind.AXIS,"
            " button=GamepadButton.NONE, axis=GamepadAxis.LEFT_Y, value=0.5,"
            " time=2.0)"
        ),
    )
    assert_equal(String(GamepadEventKind.PRESS), "GamepadEventKind.PRESS")
    assert_equal(String(GamepadAxis.RIGHT_TRIGGER), "GamepadAxis.RIGHT_TRIGGER")
    assert_equal(String(GamepadAxis(9)), "GamepadAxis(9)")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
