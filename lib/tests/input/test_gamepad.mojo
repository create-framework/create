from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.app.app import App
from create.input.input import Input
from create.input.gamepad_axis import GamepadAxis
from create.input.gamepad_event import GamepadEvent, _GamepadEventKind
from create.input.gamepad import Gamepad
from create.app._events import apply_events
from create.drawing._viewport import Viewport
from create.app._platform.event import (
    Event,
    GamepadAdded,
    GamepadAxisMoved,
    GamepadButtonDown,
    GamepadButtonUp,
    GamepadRemoved,
    FocusLost,
)
from create.input.stick import Stick
from create.math.vector import Vector


def _frame(mut app: App, var events: List[Event]):
    _ = apply_events(events, Viewport(), app)


def test_no_gamepad_reads_disconnected_and_idle() raises -> None:
    var app = App()
    assert_false(app.input.is_gamepad_connected())
    assert_false(app.input.is_pressed(Gamepad.SOUTH))
    assert_equal(app.input.gamepad_left_stick(), Vector.ZERO)
    assert_equal(app.input.gamepad_button(), Gamepad.NONE)
    assert_false(app.input.is_pressed(Gamepad.NONE))
    assert_false(app.input.is_gamepad_connected(player=3))


def test_added_gamepad_takes_slot_zero() raises -> None:
    var app = App()
    _frame(app, [Event(GamepadAdded(42, "Pad 42"))])
    assert_true(app.input.is_gamepad_connected())
    assert_false(app.input.is_gamepad_connected(player=1))


def test_button_held_pressed_released_lifecycle() raises -> None:
    var app = App()
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, Gamepad.START.value)),
        ],
    )
    assert_true(app.input.is_pressed(Gamepad.START))
    assert_true(app.input.just_pressed(Gamepad.START))
    assert_equal(app.input.gamepad_button(), Gamepad.START)

    _frame(app, [])
    assert_true(app.input.is_pressed(Gamepad.START))
    assert_false(app.input.just_pressed(Gamepad.START))

    _frame(app, [Event(GamepadButtonUp(1, Gamepad.START.value))])
    assert_false(app.input.is_pressed(Gamepad.START))
    assert_true(app.input.just_released(Gamepad.START))
    assert_equal(app.input.gamepad_button(), Gamepad.START)

    _frame(app, [])
    assert_false(app.input.just_released(Gamepad.START))


def test_events_reach_the_pad_they_name() raises -> None:
    var app = App()
    _frame(
        app,
        [
            Event(GamepadAdded(10, "Pad 10")),
            Event(GamepadAdded(20, "Pad 20")),
            Event(GamepadButtonDown(20, Gamepad.SOUTH.value)),
            Event(GamepadButtonDown(99, Gamepad.EAST.value)),
        ],
    )
    assert_false(app.input.is_pressed(Gamepad.SOUTH))
    assert_true(app.input.is_pressed(Gamepad.SOUTH, player=1))
    assert_false(app.input.is_pressed(Gamepad.EAST))
    assert_false(app.input.is_pressed(Gamepad.EAST, player=1))


def test_stick_is_y_up() raises -> None:
    var app = App()
    # SDL reports pushing up as negative y.
    _frame(
        app,
        [Event(GamepadAdded(1, "Pad 1")), Event(GamepadAxisMoved(1, 1, -1.0))],
    )
    var stick = app.input.gamepad_left_stick()
    assert_almost_equal(stick.x, 0.0)
    assert_almost_equal(stick.y, 1.0)


def test_stick_inside_dead_zone_reads_zero() raises -> None:
    var app = App()
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAxisMoved(1, 2, 0.15)),
            Event(GamepadAxisMoved(1, 3, 0.1)),
        ],
    )
    assert_equal(app.input.gamepad_right_stick(), Vector.ZERO)


def test_stick_rescales_past_dead_zone() raises -> None:
    var app = App()
    var half = (
        Input.GAMEPAD_STICK_DEAD_ZONE
        + (1.0 - Input.GAMEPAD_STICK_DEAD_ZONE) / 2
    )
    _frame(
        app,
        [Event(GamepadAdded(1, "Pad 1")), Event(GamepadAxisMoved(1, 0, half))],
    )
    assert_almost_equal(app.input.gamepad_left_stick().x, 0.5)


def test_diagonal_stick_capped_at_unit_length() raises -> None:
    var app = App()
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAxisMoved(1, 0, 1.0)),
            Event(GamepadAxisMoved(1, 1, 1.0)),
        ],
    )
    var stick = app.input.gamepad_left_stick()
    assert_almost_equal(stick.magnitude(), 1.0)
    assert_true(stick.x > 0 and stick.y < 0)


def test_triggers() raises -> None:
    var app = App()
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAxisMoved(1, 4, 0.25)),
            Event(GamepadAxisMoved(1, 5, 1.0)),
        ],
    )
    assert_equal(app.input.gamepad_left_trigger(), 0.25)
    assert_equal(app.input.gamepad_right_trigger(), 1.0)


def test_removed_pad_frees_its_slot_and_others_stay() raises -> None:
    var app = App()
    _frame(
        app,
        [Event(GamepadAdded(1, "Pad 1")), Event(GamepadAdded(2, "Pad 2"))],
    )
    _frame(
        app,
        [
            Event(GamepadButtonDown(1, Gamepad.SOUTH.value)),
            Event(GamepadRemoved(1)),
        ],
    )
    assert_false(app.input.is_gamepad_connected())
    assert_false(app.input.is_pressed(Gamepad.SOUTH))
    assert_true(app.input.is_gamepad_connected(player=1))

    _frame(
        app,
        [
            Event(GamepadAdded(3, "Pad 3")),
            Event(GamepadButtonDown(3, Gamepad.EAST.value)),
        ],
    )
    assert_true(app.input.is_gamepad_connected())
    assert_true(app.input.is_pressed(Gamepad.EAST))
    assert_false(app.input.is_gamepad_connected(player=2))


def test_duplicate_add_keeps_one_slot() raises -> None:
    var app = App()
    _frame(
        app,
        [Event(GamepadAdded(5, "Pad 5")), Event(GamepadAdded(5, "Pad 5"))],
    )
    assert_false(app.input.is_gamepad_connected(player=1))


def test_connect_edge_lasts_one_frame_and_carries_the_name() raises -> None:
    var app = App()
    _frame(app, [Event(GamepadAdded(4, "Pad 4"))])
    assert_true(app.input.gamepad_just_connected())
    assert_false(app.input.gamepad_just_disconnected())
    assert_equal(app.input.gamepad_name(), "Pad 4")
    _frame(app, [])
    assert_false(app.input.gamepad_just_connected())
    assert_equal(app.input.gamepad_name(), "Pad 4")


def test_disconnect_edge_keeps_the_name_for_its_frame() raises -> None:
    var app = App()
    _frame(app, [Event(GamepadAdded(4, "Pad 4"))])
    _frame(app, [Event(GamepadRemoved(4))])
    assert_false(app.input.is_gamepad_connected())
    assert_true(app.input.gamepad_just_disconnected())
    assert_equal(app.input.gamepad_name(), "Pad 4")
    _frame(app, [])
    assert_false(app.input.gamepad_just_disconnected())
    assert_equal(app.input.gamepad_name(), "")


def test_pad_replacing_one_that_left_this_frame_keeps_both_edges() raises -> (
    None
):
    var app = App()
    _frame(app, [Event(GamepadAdded(1, "Old"))])
    _frame(app, [Event(GamepadRemoved(1)), Event(GamepadAdded(2, "New"))])
    assert_true(app.input.is_gamepad_connected())
    assert_true(app.input.gamepad_just_connected())
    assert_true(app.input.gamepad_just_disconnected())
    assert_equal(app.input.gamepad_name(), "New")


def test_pad_replacing_one_that_left_this_frame_keeps_its_events_and_edges() raises -> (
    None
):
    # The slot's events and flags agree: the release the old pad's leaving
    # logged is also its `just_released`.
    var app = App()
    _frame(app, [Event(GamepadAdded(1, "Old"))])
    _frame(
        app,
        [
            Event(GamepadButtonDown(1, Gamepad.SOUTH.value)),
            Event(GamepadButtonDown(1, Gamepad.EAST.value)),
            Event(GamepadButtonUp(1, Gamepad.SOUTH.value)),
            Event(GamepadRemoved(1)),
            Event(GamepadAdded(2, "New")),
        ],
    )
    ref log = app.input.gamepad_events()
    assert_equal(len(log), 6)
    assert_true(log[2].is_release(Gamepad.SOUTH))
    assert_true(log[3].is_release(Gamepad.EAST))
    assert_true(log[4].is_disconnect())
    assert_true(log[5].is_connect())
    assert_true(app.input.just_pressed(Gamepad.SOUTH))
    assert_true(app.input.just_pressed(Gamepad.EAST))
    assert_true(app.input.just_released(Gamepad.SOUTH))
    assert_true(app.input.just_released(Gamepad.EAST))
    assert_false(app.input.is_pressed(Gamepad.EAST))


def test_a_button_let_go_after_focus_lost_is_released_once() raises -> None:
    var app = App()
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, Gamepad.SOUTH.value)),
        ],
    )
    _frame(app, [Event(FocusLost())])
    _frame(app, [Event(GamepadButtonUp(1, Gamepad.SOUTH.value))])
    assert_equal(len(app.input.gamepad_events()), 0)
    assert_false(app.input.just_released(Gamepad.SOUTH))


def test_gamepad_players_lists_the_connected_pads() raises -> None:
    var app = App()
    assert_equal(len(app.input.gamepad_players()), 0)
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAdded(2, "Pad 2")),
            Event(GamepadAdded(3, "Pad 3")),
        ],
    )
    _frame(app, [Event(GamepadRemoved(2))])
    var players: List[Int] = [0, 2]
    assert_equal(app.input.gamepad_players(), players)


def test_no_player_reads_every_pad_as_one() raises -> None:
    var app = App()
    assert_false(app.input.is_gamepad_connected(player=None))
    assert_equal(app.input.gamepad_left_stick(player=None), Vector.ZERO)
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAdded(2, "Pad 2")),
            Event(GamepadAxisMoved(1, 0, 0.5)),
            Event(GamepadAxisMoved(2, 0, -1.0)),
            Event(GamepadAxisMoved(2, 2, 1.0)),
            Event(GamepadAxisMoved(1, 4, 0.25)),
            Event(GamepadAxisMoved(2, 5, 0.75)),
            Event(GamepadButtonDown(2, Gamepad.START.value)),
        ],
    )
    assert_true(app.input.is_gamepad_connected(player=None))
    assert_true(app.input.gamepad_just_connected(player=None))
    assert_equal(app.input.gamepad_left_stick(player=None), Vector.LEFT)
    assert_equal(app.input.gamepad_right_stick(player=None), Vector.RIGHT)
    assert_equal(app.input.gamepad_left_trigger(player=None), 0.25)
    assert_equal(app.input.gamepad_right_trigger(player=None), 0.75)
    assert_false(app.input.is_pressed(Gamepad.START))
    assert_true(app.input.is_pressed(Gamepad.START, player=None))
    assert_true(app.input.just_pressed(Gamepad.START, player=None))

    _frame(app, [Event(GamepadRemoved(2))])
    assert_true(app.input.just_released(Gamepad.START, player=None))
    assert_true(app.input.gamepad_just_disconnected(player=None))
    assert_true(app.input.is_gamepad_connected(player=None))


def test_gamepad_stick_reads_the_stick_named() raises -> None:
    var app = App()
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAxisMoved(1, 0, 1.0)),
            Event(GamepadAxisMoved(1, 2, -1.0)),
        ],
    )
    assert_equal(app.input.gamepad_stick(Stick.LEFT), Vector.RIGHT)
    assert_equal(app.input.gamepad_stick(Stick.RIGHT), Vector.LEFT)
    assert_equal(app.input.gamepad_stick(Stick.LEFT, player=1), Vector.ZERO)
    assert_equal(app.input.gamepad_stick(Stick.RIGHT, player=None), Vector.LEFT)


def test_the_stick_dead_zone_can_be_set() raises -> None:
    var app = App()
    assert_equal(
        app.input.gamepad_stick_dead_zone(), Input.GAMEPAD_STICK_DEAD_ZONE
    )
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadAxisMoved(1, 0, 0.1)),
        ],
    )
    assert_equal(app.input.gamepad_left_stick(), Vector.ZERO)

    # A stick already pushed reads with it, and so does a pad that joins.
    app.input.set_gamepad_stick_dead_zone(0)
    assert_equal(app.input.gamepad_stick_dead_zone(), 0.0)
    assert_almost_equal(app.input.gamepad_left_stick().x, 0.1)
    app.input.set_gamepad_stick_dead_zone(0.5)
    _frame(
        app,
        [
            Event(GamepadAdded(2, "Pad 2")),
            Event(GamepadAxisMoved(2, 0, 0.75)),
        ],
    )
    assert_equal(app.input.gamepad_left_stick(), Vector.ZERO)
    assert_almost_equal(app.input.gamepad_left_stick(player=1).x, 0.5)


def test_rumble_queues_for_a_connected_pad_only() raises -> None:
    var app = App()
    app.input.rumble(0.5)
    assert_equal(len(app.input._rumbles), 0)
    _frame(app, [Event(GamepadAdded(9, "Pad 9"))])
    app.input.rumble(0.25, low_frequency=0.5, high_frequency=0.0)
    app.input.rumble(1.0, player=1)
    assert_equal(len(app.input._rumbles), 1)
    var rumble = app.input._rumbles[0]
    assert_equal(rumble.id, 9)
    assert_equal(rumble.low_frequency, 0.5)
    assert_equal(rumble.high_frequency, 0.0)
    assert_equal(rumble.seconds, 0.25)


def test_rumbles_are_dropped_at_the_next_frame() raises -> None:
    var app = App()
    _frame(app, [Event(GamepadAdded(9, "Pad 9"))])
    app.input.rumble(0.2)
    app._advance_frame(16_000_000)
    assert_equal(len(app.input._rumbles), 0)


def test_gamepad_button_prints_as_source() raises -> None:
    assert_equal(String(Gamepad.SOUTH), "Gamepad.SOUTH")
    assert_equal(String(Gamepad.NONE), "Gamepad.NONE")
    assert_equal(String(Gamepad(40)), "Gamepad(40)")


def test_disconnecting_releases_what_the_pad_held() raises -> None:
    var app = App()
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, Gamepad.SOUTH.value)),
        ],
    )
    _frame(app, [Event(GamepadRemoved(1))])
    assert_false(app.input.is_pressed(Gamepad.SOUTH))
    assert_true(app.input.just_released(Gamepad.SOUTH))

    _frame(app, [])
    assert_false(app.input.just_released(Gamepad.SOUTH))


def test_focus_lost_releases_pad_buttons() raises -> None:
    var app = App()
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, Gamepad.SOUTH.value)),
        ],
    )
    _frame(app, [Event(FocusLost())])
    assert_false(app.input.is_pressed(Gamepad.SOUTH))
    assert_true(app.input.just_released(Gamepad.SOUTH))


def _pull(mut app: App, value: Float64):
    # SDL's right trigger axis is 5.
    _frame(app, [Event(GamepadAxisMoved(1, 5, value))])


def test_a_trigger_reads_as_a_button_with_edges() raises -> None:
    var app = App()
    _frame(app, [Event(GamepadAdded(1, "Pad 1"))])
    _pull(app, 0.3)
    assert_false(app.input.is_pressed(Gamepad.RIGHT_TRIGGER))

    _pull(app, 0.6)
    assert_true(app.input.is_pressed(Gamepad.RIGHT_TRIGGER))
    assert_true(app.input.just_pressed(Gamepad.RIGHT_TRIGGER))
    assert_equal(app.input.gamepad_button(), Gamepad.RIGHT_TRIGGER)
    assert_false(app.input.is_pressed(Gamepad.LEFT_TRIGGER))

    _pull(app, 1.0)
    assert_false(app.input.just_pressed(Gamepad.RIGHT_TRIGGER))

    _pull(app, 0.0)
    assert_false(app.input.is_pressed(Gamepad.RIGHT_TRIGGER))
    assert_true(app.input.just_released(Gamepad.RIGHT_TRIGGER))


def test_a_trigger_near_halfway_does_not_flicker() raises -> None:
    # Pressed at 0.5, released only below 0.4: a pull wavering between the
    # two is one press, not one a frame.
    var app = App()
    _frame(app, [Event(GamepadAdded(1, "Pad 1"))])
    _pull(app, 0.5)
    assert_true(app.input.just_pressed(Gamepad.RIGHT_TRIGGER))
    for value in [0.45, 0.52, 0.41, 0.49]:
        _pull(app, value)
        assert_true(app.input.is_pressed(Gamepad.RIGHT_TRIGGER))
        assert_false(app.input.just_pressed(Gamepad.RIGHT_TRIGGER))
        assert_false(app.input.just_released(Gamepad.RIGHT_TRIGGER))
    _pull(app, 0.39)
    assert_true(app.input.just_released(Gamepad.RIGHT_TRIGGER))


def test_a_trigger_held_through_focus_loss_presses_once() raises -> None:
    # A pulled trigger keeps sending readings, so the first one after the
    # focus loss must not read as a second pull.
    var app = App()
    _frame(app, [Event(GamepadAdded(1, "Pad 1"))])
    _pull(app, 0.9)
    _frame(app, [Event(FocusLost())])
    assert_true(app.input.just_released(Gamepad.RIGHT_TRIGGER))
    for value in [0.91, 0.45, 0.8]:
        _pull(app, value)
        assert_false(app.input.is_pressed(Gamepad.RIGHT_TRIGGER))
        assert_false(app.input.just_pressed(Gamepad.RIGHT_TRIGGER))

    _pull(app, 0.1)
    assert_false(app.input.just_released(Gamepad.RIGHT_TRIGGER))
    _pull(app, 0.9)
    assert_true(app.input.just_pressed(Gamepad.RIGHT_TRIGGER))


def test_trigger_buttons_print_as_their_constants() raises -> None:
    assert_equal(String(Gamepad.LEFT_TRIGGER), "Gamepad.LEFT_TRIGGER")


def test_gamepad_button_from_name() raises -> None:
    assert_equal(Gamepad.from_name("south").value(), Gamepad.SOUTH)
    assert_equal(
        Gamepad.from_name("Right_Trigger").value(),
        Gamepad.RIGHT_TRIGGER,
    )
    assert_false(Gamepad.from_name("a"))


def test_two_taps_in_one_frame_are_two_presses() raises -> None:
    var app = App()
    _frame(app, [Event(GamepadAdded(1, "Pad 1"))])
    _frame(
        app,
        [
            Event(GamepadButtonDown(1, Gamepad.SOUTH.value)),
            Event(GamepadButtonUp(1, Gamepad.SOUTH.value)),
            Event(GamepadButtonDown(1, Gamepad.SOUTH.value)),
        ],
    )
    ref log = app.input.gamepad_events()
    assert_equal(len(log), 3)
    assert_true(log[0].is_press(Gamepad.SOUTH))
    assert_true(log[1].is_release(Gamepad.SOUTH))
    assert_true(log[2].is_press(Gamepad.SOUTH))
    assert_true(app.input.just_pressed(Gamepad.SOUTH))


def test_axis_events_are_raw_and_y_up() raises -> None:
    # Before the dead zone, so a small move still shows; y flipped as the
    # sticks are.
    var app = App()
    _frame(app, [Event(GamepadAdded(1, "Pad 1"))])
    _frame(
        app,
        [
            Event(GamepadAxisMoved(1, 0, 0.1)),
            Event(GamepadAxisMoved(1, 1, -0.5)),
        ],
    )
    ref log = app.input.gamepad_events()
    assert_true(log[0].is_axis())
    assert_equal(log[0].axis, GamepadAxis.LEFT_X)
    assert_almost_equal(log[0].value, 0.1)
    assert_equal(log[1].axis, GamepadAxis.LEFT_Y)
    assert_almost_equal(log[1].value, 0.5)
    assert_equal(log[1].button, Gamepad.NONE)


def test_a_trigger_pull_is_an_axis_then_a_press() raises -> None:
    var app = App()
    _frame(app, [Event(GamepadAdded(1, "Pad 1"))])
    _frame(
        app,
        [
            Event(GamepadAxisMoved(1, 5, 0.3)),
            Event(GamepadAxisMoved(1, 5, 0.9)),
        ],
    )
    ref log = app.input.gamepad_events()
    assert_equal(len(log), 3)
    assert_equal(log[1].axis, GamepadAxis.RIGHT_TRIGGER)
    assert_true(log[2].is_press(Gamepad.RIGHT_TRIGGER))


def test_an_unplugged_pad_releases_what_it_held() raises -> None:
    var app = App()
    _frame(app, [Event(GamepadAdded(1, "Pad 1"))])
    _frame(
        app,
        [
            Event(GamepadButtonDown(1, Gamepad.EAST.value)),
            Event(GamepadRemoved(1)),
        ],
    )
    ref log = app.input.gamepad_events()
    assert_equal(len(log), 3)
    assert_true(log[0].is_press(Gamepad.EAST))
    assert_true(log[1].is_release(Gamepad.EAST))
    assert_true(log[2].is_disconnect())


def test_focus_lost_releases_each_held_button_as_an_event() raises -> None:
    var app = App()
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, Gamepad.NORTH.value)),
        ],
    )
    _frame(app, [Event(FocusLost())])
    assert_equal(len(app.input.gamepad_events()), 1)
    assert_true(app.input.gamepad_events()[0].is_release(Gamepad.NORTH))


def test_gamepad_events_clear_each_frame() raises -> None:
    var app = App()
    _frame(
        app,
        [
            Event(GamepadAdded(1, "Pad 1")),
            Event(GamepadButtonDown(1, Gamepad.NORTH.value)),
        ],
    )
    _frame(app, [])
    assert_equal(len(app.input.gamepad_events()), 0)


def test_a_gamepad_events_time_is_on_the_real_clock() raises -> None:
    var app = App()
    app.time._start(3_000_000_000)
    _frame(app, [Event(GamepadAdded(1, "Pad 1"))])
    _frame(
        app,
        [
            Event(
                GamepadButtonDown(
                    1, Gamepad.SOUTH.value, timestamp=3_400_000_000
                )
            ),
            Event(GamepadAxisMoved(1, 0, 1.0, timestamp=3_500_000_000)),
        ],
    )
    assert_almost_equal(app.input.gamepad_events()[0].time, 0.4)
    assert_almost_equal(app.input.gamepad_events()[1].time, 0.5)


def _kinds(event: GamepadEvent) -> String:
    """The name of every `is_` method that is true of `event`."""
    var names = String()
    if event.is_press():
        names += "press "
    if event.is_release():
        names += "release "
    if event.is_axis():
        names += "axis "
    if event.is_connect():
        names += "connect "
    if event.is_disconnect():
        names += "disconnect "
    return names


def test_each_event_is_exactly_one_kind_whatever_the_button() raises -> None:
    var app = App()
    _frame(app, [Event(GamepadAdded(1, "Pad 1"))])
    _frame(
        app,
        [
            Event(GamepadButtonDown(1, Gamepad.EAST.value)),
            Event(GamepadAxisMoved(1, 0, 0.5)),
            Event(GamepadButtonUp(1, Gamepad.EAST.value)),
        ],
    )
    ref log = app.input.gamepad_events()
    assert_equal(_kinds(log[0]), "press ")
    assert_equal(_kinds(log[1]), "axis ")
    assert_equal(_kinds(log[2]), "release ")


def test_connecting_and_disconnecting_are_events() raises -> None:
    var app = App()
    app.time._start(1_000_000_000)
    _frame(app, [Event(GamepadAdded(1, "Pad 1", timestamp=1_500_000_000))])
    assert_equal(_kinds(app.input.gamepad_events()[0]), "connect ")
    assert_almost_equal(app.input.gamepad_events()[0].time, 0.5)
    _frame(app, [Event(GamepadRemoved(1, timestamp=2_000_000_000))])
    assert_equal(_kinds(app.input.gamepad_events()[0]), "disconnect ")
    assert_almost_equal(app.input.gamepad_events()[0].time, 1.0)
    assert_equal(
        String(app.input.gamepad_events()[0]),
        (
            "GamepadEvent(disconnect, button=Gamepad.NONE,"
            " axis=GamepadAxis.NONE, value=0.0, time=1.0)"
        ),
    )


def test_naming_a_button_asks_about_that_one() raises -> None:
    var app = App()
    _frame(app, [Event(GamepadAdded(1, "Pad 1"))])
    _frame(
        app,
        [
            Event(GamepadButtonDown(1, Gamepad.EAST.value)),
            Event(GamepadButtonUp(1, Gamepad.EAST.value)),
        ],
    )
    ref log = app.input.gamepad_events()
    assert_true(log[0].is_press(Gamepad.EAST))
    assert_false(log[0].is_press(Gamepad.SOUTH))
    assert_true(log[1].is_release(Gamepad.EAST))
    assert_false(log[1].is_release(Gamepad.SOUTH))


def test_a_gamepad_event_prints_what_happened() raises -> None:
    var event = GamepadEvent(
        _kind=_GamepadEventKind.AXIS,
        _axis=GamepadAxis.LEFT_Y,
        _value=0.5,
        _time=2,
    )
    assert_equal(
        String(event),
        (
            "GamepadEvent(axis,"
            " button=Gamepad.NONE, axis=GamepadAxis.LEFT_Y, value=0.5,"
            " time=2.0)"
        ),
    )
    assert_equal(String(GamepadAxis.RIGHT_TRIGGER), "GamepadAxis.RIGHT_TRIGGER")
    assert_equal(String(GamepadAxis(9)), "GamepadAxis(9)")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
