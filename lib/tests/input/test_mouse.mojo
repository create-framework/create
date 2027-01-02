from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.input.input import Input
from create.input._modifiers import _Modifiers
from create.input.key import Key
from create.input.mouse_event import MouseEvent, _MouseEventKind
from create.input.mouse import Mouse
from create.math.point import Point
from create.math.vector import Vector
from create.app.app import App
from create.app._events import apply_events
from create.drawing._viewport import Viewport
from create.app._platform.event import (
    Event,
    FocusLost,
    KeyDown,
    KeyUp,
    MouseButtonDown,
    MouseButtonUp,
    MouseMoved,
    MouseWheel,
)


def test_initial_mouse_position() raises -> None:
    var input = Input()
    assert_equal(input.mouse_position.x, 0.0)
    assert_equal(input.mouse_position.y, 0.0)


def test_initial_mouse_not_pressed() raises -> None:
    var input = Input()
    assert_equal(input.is_pressed(Mouse.LEFT), False)


def test_mouse_button_initial() raises -> None:
    var input = Input()
    assert_equal(input.mouse_button(), Mouse.NONE)


def test_initial_wheel_and_press_pos_zero() raises -> None:
    var input = Input()
    assert_equal(input.mouse_wheel.x, 0.0)
    assert_equal(input.mouse_wheel.y, 0.0)
    assert_equal(input.mouse_press_position().x, 0.0)
    assert_equal(input.mouse_press_position().y, 0.0)


def test_none_is_never_down() raises -> None:
    var input = Input()
    input._mouse._held = -1
    input._mouse._just_pressed = -1
    assert_false(input.is_pressed(Mouse.NONE))
    assert_false(input.just_pressed(Mouse.NONE))


def test_mouse_button_prints_as_source() raises -> None:
    assert_equal(String(Mouse.RIGHT), "Mouse.RIGHT")
    assert_equal(String(Mouse.NONE), "Mouse.NONE")
    assert_equal(String(Mouse(8)), "Mouse(8)")


def test_no_mouse_buttons_down_initially() raises -> None:
    var input = Input()
    assert_equal(input.is_pressed(Mouse.LEFT), False)
    assert_equal(input.is_pressed(Mouse.MIDDLE), False)
    assert_equal(input.just_pressed(Mouse.LEFT), False)
    assert_equal(input.just_released(Mouse.LEFT), False)


def test_mouse_down_default_button() raises -> None:
    var input = Input()
    input._mouse._held |= 1 << 1
    assert_true(input.is_pressed(Mouse.LEFT))
    assert_equal(input.is_pressed(Mouse.MIDDLE), False)


def test_mouse_down_specific_button() raises -> None:
    var input = Input()
    input._mouse._held |= 1 << 3
    assert_true(input.is_pressed(Mouse.RIGHT))
    assert_equal(input.is_pressed(Mouse.LEFT), False)


def test_multiple_mouse_buttons_held_independently() raises -> None:
    var input = Input()
    input._mouse._held |= 1 << 1
    input._mouse._held |= 1 << 2
    assert_true(input.is_pressed(Mouse.LEFT))
    assert_true(input.is_pressed(Mouse.MIDDLE))
    assert_equal(input.is_pressed(Mouse.RIGHT), False)


def test_mouse_pressed_button() raises -> None:
    var input = Input()
    input._mouse._just_pressed |= 1 << 2
    assert_true(input.just_pressed(Mouse.MIDDLE))
    assert_equal(input.just_pressed(Mouse.LEFT), False)


def test_mouse_released_button() raises -> None:
    var input = Input()
    input._mouse._just_released |= 1 << 1
    assert_true(input.just_released(Mouse.LEFT))
    assert_equal(input.just_released(Mouse.MIDDLE), False)


def test_new_frame_clears_wheel_and_edge_buttons() raises -> None:
    var input = Input()
    input.mouse_wheel = Vector(3.0, -2.0)
    input._mouse._just_pressed |= 1 << 1
    input._mouse._just_released |= 1 << 2
    input._new_frame()
    assert_equal(input.mouse_wheel.x, 0.0)
    assert_equal(input.mouse_wheel.y, 0.0)
    assert_equal(input.just_pressed(Mouse.LEFT), False)
    assert_equal(input.just_released(Mouse.MIDDLE), False)


def test_new_frame_leaves_held_state_alone() raises -> None:
    # A button held across the frame boundary is not an edge — only the
    # pressed/released bits and the per-frame wheel delta reset.
    var input = Input()
    input._mouse._held |= 1 << 1
    input._new_frame()
    assert_true(input.is_pressed(Mouse.LEFT))


def test_set_mouse_records_the_position() raises -> None:
    var input = Input()
    input._mouse_move(Point(12.5, -30.25))
    assert_equal(input.mouse_position.x, 12.5)
    assert_equal(input.mouse_position.y, -30.25)


def test_mouse_is_a_position_and_the_wheel_a_displacement() raises -> None:
    # The split this type distinction exists for: a drag is the difference
    # between two locations, which is a Vector, while the wheel already is
    # one.
    var input = Input()
    input._mouse_button_down(Mouse.LEFT, Point(10.0, 20.0))
    input._mouse_move(Point(13.0, 24.0))
    var drag: Vector = input.mouse_position - input.mouse_press_position()
    assert_equal(drag, Vector(3.0, 4.0))
    assert_equal(input.mouse_press_position() + drag, input.mouse_position)
    input.mouse_wheel = Vector(0.0, -1.0)
    assert_equal(input.mouse_wheel.magnitude(), 1.0)


def test_another_button_leaves_a_drags_start_alone() raises -> None:
    var input = Input()
    input._mouse_button_down(Mouse.LEFT, Point(10, 20))
    input._mouse_button_down(Mouse.RIGHT, Point(30, 40))
    assert_equal(input.mouse_press_position(), Point(10, 20))
    assert_equal(input.mouse_press_position(Mouse.LEFT), Point(10, 20))
    assert_equal(input.mouse_press_position(Mouse.RIGHT), Point(30, 40))
    assert_equal(input.mouse_press_position(Mouse.FORWARD), Point(0, 0))
    assert_equal(input.mouse_press_position(Mouse.NONE), Point(0, 0))
    assert_equal(input.mouse_button(), Mouse.RIGHT)

    input._mouse_button_up(Mouse.LEFT, Point(50, 60))
    input._mouse_button_down(Mouse.LEFT, Point(70, 80))
    assert_equal(input.mouse_press_position(), Point(70, 80))


def test_wheel_adds_up_a_frames_scrolls() raises -> None:
    var app = App()
    var events: List[Event] = [
        MouseWheel(0.0, 0.25),
        MouseWheel(0.0, 0.5),
        MouseWheel(1.0, 0.0),
    ]
    _ = apply_events(events, Viewport(), app)
    assert_equal(app.input.mouse_wheel, Vector(1.0, 0.75))

    _ = apply_events([], Viewport(), app)
    assert_equal(app.input.mouse_wheel, Vector(0.0, 0.0))


def _scroll(mut app: App, x: Float64, y: Float64):
    var events: List[Event] = [MouseWheel(x, y)]
    _ = apply_events(events, Viewport(), app)


def test_a_notch_of_the_wheel_is_a_press_of_its_button() raises -> None:
    var app = App()
    _scroll(app, 0, 1)
    assert_true(app.input.just_pressed(Mouse.WHEEL_UP))
    assert_true(app.input.just_released(Mouse.WHEEL_UP))
    assert_false(app.input.is_pressed(Mouse.WHEEL_UP))
    assert_false(app.input.just_pressed(Mouse.WHEEL_DOWN))
    # The turn is the event, and no button was pressed.
    assert_equal(len(app.input.mouse_events()), 1)
    assert_equal(app.input.mouse_button(), Mouse.NONE)

    _scroll(app, 0, -2)
    assert_true(app.input.just_pressed(Mouse.WHEEL_DOWN))
    _scroll(app, 1, 0)
    assert_true(app.input.just_pressed(Mouse.WHEEL_RIGHT))
    _scroll(app, -1, 0)
    assert_true(app.input.just_pressed(Mouse.WHEEL_LEFT))
    _ = apply_events([], Viewport(), app)
    assert_false(app.input.just_pressed(Mouse.WHEEL_LEFT))


def test_a_trackpads_small_scrolls_add_up_to_a_notch() raises -> None:
    var app = App()
    for _ in range(3):
        _scroll(app, 0, 0.25)
        assert_false(app.input.just_pressed(Mouse.WHEEL_UP))
    _scroll(app, 0, 0.25)
    assert_true(app.input.just_pressed(Mouse.WHEEL_UP))

    # Turning back starts afresh.
    _scroll(app, 0, 0.75)
    _scroll(app, 0, -0.5)
    _scroll(app, 0, 0.5)
    assert_false(app.input.just_pressed(Mouse.WHEEL_UP))
    assert_false(app.input.just_pressed(Mouse.WHEEL_DOWN))


def test_position_keeps_its_fraction() raises -> None:
    var app = App()
    var events: List[Event] = [MouseMoved(10.5, 20.25)]
    _ = apply_events(events, Viewport(), app)
    assert_equal(app.input.mouse_position, Point(10.5, -20.25))


def test_position_is_in_logical_pixels_where_sdl_counts_pixels() raises -> None:
    # X11 at 150%: SDL's coordinates and the frame are both 900 x 600 pixels,
    # so a position isn't scaled into the frame, and the window is 600 x 400
    # logical pixels.
    var app = App()
    var view = Viewport()
    view.set_size(900, 600, logical=(600.0, 400.0))
    var events: List[Event] = [MouseMoved(900.0, 0.0)]
    _ = apply_events(events, view, app, pointer_scale=1.0)
    assert_equal(app.input.mouse_position, Point(300.0, 200.0))


def test_focus_lost_releases_held_buttons() raises -> None:
    var app = App()
    var events: List[Event] = [MouseButtonDown(Mouse.LEFT.value, 0, 0)]
    _ = apply_events(events, Viewport(), app)
    assert_true(app.input.is_pressed(Mouse.LEFT))

    events = [FocusLost()]
    _ = apply_events(events, Viewport(), app)
    assert_false(app.input.is_pressed(Mouse.LEFT))
    assert_true(app.input.just_released(Mouse.LEFT))


def test_movement_adds_up_a_frames_motion_y_up() raises -> None:
    var app = App()
    var events: List[Event] = [
        MouseMoved(13.0, 16.0, 3.0, -4.0),
        MouseMoved(14.0, 16.0, 1.0, 0.0),
    ]
    _ = apply_events(events, Viewport(), app)
    assert_equal(app.input.mouse_movement, Vector(4.0, 4.0))

    _ = apply_events([], Viewport(), app)
    assert_equal(app.input.mouse_movement, Vector(0.0, 0.0))


def test_movement_counts_where_the_position_stops() raises -> None:
    # Locked, or pinned at the window's edge: SDL holds the position but
    # still reports the motion, which is what a mouse-look camera turns by.
    var app = App()
    var events: List[Event] = [MouseMoved(0.0, 0.0, 5.0, 0.0)]
    _ = apply_events(events, Viewport(), app)
    assert_equal(app.input.mouse_position, Point(0.0, 0.0))
    assert_equal(app.input.mouse_movement, Vector(5.0, 0.0))


def test_mouse_button_from_name() raises -> None:
    assert_equal(Mouse.from_name("left").value(), Mouse.LEFT)
    assert_equal(Mouse.from_name("Forward").value(), Mouse.FORWARD)
    assert_false(Mouse.from_name("x1"))


def test_every_move_in_a_frame_is_an_event() raises -> None:
    # `position` keeps only the last; the events keep the whole path,
    # each mapped into screen space as `position` is.
    var app = App()
    var events: List[Event] = [
        MouseMoved(1.0, 2.0, 1.0, 2.0),
        MouseMoved(3.0, 5.0, 2.0, 3.0),
        MouseMoved(6.0, 5.0, 3.0, 0.0),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.mouse_events()
    assert_equal(len(log), 3)
    assert_true(log[0].is_move())
    assert_equal(log[0].position, Point(1.0, -2.0))
    assert_equal(log[1].position, Point(3.0, -5.0))
    assert_equal(log[1].movement, Vector(2.0, -3.0))
    assert_equal(log[2].position, app.input.mouse_position)


def test_two_clicks_in_one_frame_keep_where_each_happened() raises -> None:
    var app = App()
    var events: List[Event] = [
        MouseButtonDown(Mouse.LEFT.value, 10.0, 10.0),
        MouseButtonUp(Mouse.LEFT.value, 12.0, 10.0),
        MouseButtonDown(Mouse.LEFT.value, 40.0, 30.0),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.mouse_events()
    assert_true(log[0].is_press(Mouse.LEFT))
    assert_equal(log[0].position, Point(10.0, -10.0))
    assert_true(log[1].is_release(Mouse.LEFT))
    assert_equal(log[1].position, Point(12.0, -10.0))
    assert_true(log[2].is_press(Mouse.LEFT))
    assert_equal(log[2].position, Point(40.0, -30.0))
    assert_false(log[0].is_press(Mouse.RIGHT))


def test_a_scroll_is_a_wheel_event_where_the_pointer_is() raises -> None:
    var app = App()
    var events: List[Event] = [
        MouseMoved(5.0, 5.0),
        MouseWheel(0.0, 0.5),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.mouse_events()
    assert_true(log[1].is_wheel())
    assert_equal(log[1].wheel, Vector(0.0, 0.5))
    assert_equal(log[1].position, Point(5.0, -5.0))
    assert_equal(log[1].button, Mouse.NONE)


def test_focus_lost_releases_each_held_button_as_an_event() raises -> None:
    var app = App()
    var events: List[Event] = [
        MouseButtonDown(Mouse.LEFT.value, 0, 0),
        MouseButtonDown(Mouse.RIGHT.value, 0, 0),
    ]
    _ = apply_events(events, Viewport(), app)
    events = [FocusLost()]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.mouse_events()
    assert_equal(len(log), 2)
    assert_true(log[0].is_release(Mouse.LEFT))
    assert_true(log[1].is_release(Mouse.RIGHT))


def test_a_button_let_go_after_focus_lost_is_released_once() raises -> None:
    var app = App()
    var events: List[Event] = [MouseButtonDown(Mouse.LEFT.value, 0, 0)]
    _ = apply_events(events, Viewport(), app)
    events = [FocusLost()]
    _ = apply_events(events, Viewport(), app)
    events = [MouseButtonUp(Mouse.LEFT.value, 0, 0)]
    _ = apply_events(events, Viewport(), app)
    assert_equal(len(app.input.mouse_events()), 0)
    assert_false(app.input.just_released(Mouse.LEFT))


def test_mouse_events_clear_each_frame() raises -> None:
    var app = App()
    var events: List[Event] = [MouseMoved(1.0, 1.0)]
    _ = apply_events(events, Viewport(), app)
    _ = apply_events([], Viewport(), app)
    assert_equal(len(app.input.mouse_events()), 0)


def test_a_mouse_events_time_is_on_the_real_clock() raises -> None:
    var app = App()
    app.time._start(1_000_000_000)
    var events: List[Event] = [
        MouseMoved(1.0, 1.0, timestamp=1_100_000_000),
        MouseButtonDown(Mouse.LEFT.value, 1.0, 1.0, timestamp=1_200_000_000),
        MouseWheel(0.0, 1.0, timestamp=1_300_000_000),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.mouse_events()
    assert_almost_equal(log[0].time, 0.1)
    assert_almost_equal(log[1].time, 0.2)
    assert_almost_equal(log[2].time, 0.3)


def test_a_mouse_event_keeps_the_modifiers_held_then() raises -> None:
    var app = App()
    var events: List[Event] = [
        KeyDown(Key.LEFT_CTRL.value),
        MouseButtonDown(Mouse.LEFT.value, 0, 0),
        KeyUp(Key.LEFT_CTRL.value),
        KeyDown(Key.RIGHT_SHIFT.value),
        MouseMoved(1, 1),
        MouseWheel(0, 1),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.mouse_events()
    assert_true(log[0].ctrl)
    assert_false(log[0].shift)
    assert_false(log[1].ctrl)
    assert_true(log[1].shift)
    assert_true(log[2].shift)
    assert_false(log[2].alt or log[2].super_key)


def test_a_double_click_counts_its_clicks() raises -> None:
    var app = App()
    var events: List[Event] = [
        MouseButtonDown(Mouse.LEFT.value, 0, 0),
        MouseButtonUp(Mouse.LEFT.value, 0, 0),
        MouseButtonDown(Mouse.LEFT.value, 0, 0, clicks=2),
        MouseMoved(1, 1),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.mouse_events()
    assert_equal(log[0].clicks, 1)
    assert_equal(log[2].clicks, 2)
    assert_equal(log[3].clicks, 0)


def _kinds(event: MouseEvent) -> String:
    """The name of every `is_` method that is true of `event`."""
    var names = String()
    if event.is_press():
        names += "press "
    if event.is_release():
        names += "release "
    if event.is_move():
        names += "move "
    if event.is_wheel():
        names += "wheel "
    return names


def test_each_event_is_exactly_one_kind_whatever_the_button() raises -> None:
    var app = App()
    var events: List[Event] = [
        MouseMoved(5.0, 5.0),
        MouseButtonDown(Mouse.RIGHT.value, 5.0, 5.0),
        MouseWheel(0.0, 0.5),
        MouseButtonUp(Mouse.RIGHT.value, 5.0, 5.0),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.mouse_events()
    assert_equal(_kinds(log[0]), "move ")
    assert_equal(_kinds(log[1]), "press ")
    assert_equal(_kinds(log[2]), "wheel ")
    assert_equal(_kinds(log[3]), "release ")


def test_naming_a_button_asks_about_that_one() raises -> None:
    var app = App()
    var events: List[Event] = [
        MouseButtonDown(Mouse.RIGHT.value, 5.0, 5.0),
        MouseButtonUp(Mouse.RIGHT.value, 5.0, 5.0),
    ]
    _ = apply_events(events, Viewport(), app)
    ref log = app.input.mouse_events()
    assert_true(log[0].is_press(Mouse.RIGHT))
    assert_false(log[0].is_press(Mouse.LEFT))
    assert_true(log[1].is_release(Mouse.RIGHT))
    assert_false(log[1].is_release(Mouse.LEFT))


def test_a_mouse_event_prints_what_happened() raises -> None:
    var event = MouseEvent(
        _kind=_MouseEventKind.PRESS,
        _position=(1, 2),
        _button=Mouse.LEFT,
        _clicks=2,
        _modifiers=_Modifiers(ctrl=True),
        _time=0.5,
    )
    assert_equal(
        String(event),
        (
            "MouseEvent(press, position=Point(1.0, 2.0),"
            " button=Mouse.LEFT, clicks=2, movement=Vector(0.0, 0.0),"
            " wheel=Vector(0.0, 0.0), ctrl=True, shift=False, alt=False,"
            " super_key=False, time=0.5)"
        ),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
