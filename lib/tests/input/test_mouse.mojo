from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.input.input import Input
from create.input.mouse_event import MouseEvent
from create.input.mouse_event_kind import MouseEventKind
from create.input.mouse import Mouse
from create.math.point import Point
from create.math.vector import Vector
from create.app._events import apply_events
from create.drawing._viewport import Viewport
from create.app._platform.event import (
    Event,
    FocusLost,
    MouseButtonDown,
    MouseButtonUp,
    MouseMoved,
    MouseWheel,
)
from create.time._time_state import _time
from create.input._input_state import _input
from create.app._run_state import _reset_run


def test_initial_mouse_position() raises -> None:
    _reset_run()
    assert_equal(Input.mouse_position().x, 0.0)
    assert_equal(Input.mouse_position().y, 0.0)


def test_initial_mouse_not_pressed() raises -> None:
    _reset_run()
    assert_equal(Input.is_pressed(Mouse.LEFT), False)


def test_mouse_button_initial() raises -> None:
    _reset_run()
    assert_equal(Input.mouse_button(), Mouse.NONE)


def test_initial_wheel_and_press_pos_zero() raises -> None:
    _reset_run()
    assert_equal(Input.mouse_wheel().x, 0.0)
    assert_equal(Input.mouse_wheel().y, 0.0)
    assert_equal(Input.mouse_press_position().x, 0.0)
    assert_equal(Input.mouse_press_position().y, 0.0)


def test_none_is_never_down() raises -> None:
    _reset_run()
    _input()[]._mouse._held = -1
    _input()[]._mouse._just_pressed = -1
    assert_false(Input.is_pressed(Mouse.NONE))
    assert_false(Input.just_pressed(Mouse.NONE))


def test_mouse_button_prints_as_source() raises -> None:
    assert_equal(String(Mouse.RIGHT), "Mouse.RIGHT")
    assert_equal(String(Mouse.NONE), "Mouse.NONE")
    assert_equal(String(Mouse(8)), "Mouse(8)")


def test_no_mouse_buttons_down_initially() raises -> None:
    _reset_run()
    assert_equal(Input.is_pressed(Mouse.LEFT), False)
    assert_equal(Input.is_pressed(Mouse.MIDDLE), False)
    assert_equal(Input.just_pressed(Mouse.LEFT), False)
    assert_equal(Input.just_released(Mouse.LEFT), False)


def test_mouse_down_default_button() raises -> None:
    _reset_run()
    _input()[]._mouse._held |= 1 << 1
    assert_true(Input.is_pressed(Mouse.LEFT))
    assert_equal(Input.is_pressed(Mouse.MIDDLE), False)


def test_mouse_down_specific_button() raises -> None:
    _reset_run()
    _input()[]._mouse._held |= 1 << 3
    assert_true(Input.is_pressed(Mouse.RIGHT))
    assert_equal(Input.is_pressed(Mouse.LEFT), False)


def test_multiple_mouse_buttons_held_independently() raises -> None:
    _reset_run()
    _input()[]._mouse._held |= 1 << 1
    _input()[]._mouse._held |= 1 << 2
    assert_true(Input.is_pressed(Mouse.LEFT))
    assert_true(Input.is_pressed(Mouse.MIDDLE))
    assert_equal(Input.is_pressed(Mouse.RIGHT), False)


def test_mouse_pressed_button() raises -> None:
    _reset_run()
    _input()[]._mouse._just_pressed |= 1 << 2
    assert_true(Input.just_pressed(Mouse.MIDDLE))
    assert_equal(Input.just_pressed(Mouse.LEFT), False)


def test_mouse_released_button() raises -> None:
    _reset_run()
    _input()[]._mouse._just_released |= 1 << 1
    assert_true(Input.just_released(Mouse.LEFT))
    assert_equal(Input.just_released(Mouse.MIDDLE), False)


def test_new_frame_clears_wheel_and_edge_buttons() raises -> None:
    _reset_run()
    _input()[].mouse_wheel = Vector(3.0, -2.0)
    _input()[]._mouse._just_pressed |= 1 << 1
    _input()[]._mouse._just_released |= 1 << 2
    _input()[]._new_frame()
    assert_equal(Input.mouse_wheel().x, 0.0)
    assert_equal(Input.mouse_wheel().y, 0.0)
    assert_equal(Input.just_pressed(Mouse.LEFT), False)
    assert_equal(Input.just_released(Mouse.MIDDLE), False)


def test_new_frame_leaves_held_state_alone() raises -> None:
    # A button held across the frame boundary is not an edge — only the
    # pressed/released bits and the per-frame wheel delta reset.
    _reset_run()
    _input()[]._mouse._held |= 1 << 1
    _input()[]._new_frame()
    assert_true(Input.is_pressed(Mouse.LEFT))


def test_set_mouse_records_the_position() raises -> None:
    _reset_run()
    _input()[]._mouse_move(Point(12.5, -30.25))
    assert_equal(Input.mouse_position().x, 12.5)
    assert_equal(Input.mouse_position().y, -30.25)


def test_mouse_is_a_position_and_the_wheel_a_displacement() raises -> None:
    # The split this type distinction exists for: a drag is the difference
    # between two locations, which is a Vector, while the wheel already is
    # one.
    _reset_run()
    _input()[].mouse_press_position = Point(10.0, 20.0)
    _input()[]._mouse_move(Point(13.0, 24.0))
    var drag: Vector = Input.mouse_position() - Input.mouse_press_position()
    assert_equal(drag, Vector(3.0, 4.0))
    assert_equal(Input.mouse_press_position() + drag, Input.mouse_position())
    _input()[].mouse_wheel = Vector(0.0, -1.0)
    assert_equal(Input.mouse_wheel().magnitude(), 1.0)


def test_wheel_adds_up_a_frames_scrolls() raises -> None:
    _reset_run()
    var events: List[Event] = [
        MouseWheel(0.0, 0.25),
        MouseWheel(0.0, 0.5),
        MouseWheel(1.0, 0.0),
    ]
    _ = apply_events(events, Viewport())
    assert_equal(Input.mouse_wheel(), Vector(1.0, 0.75))

    _ = apply_events([], Viewport())
    assert_equal(Input.mouse_wheel(), Vector(0.0, 0.0))


def test_position_keeps_its_fraction() raises -> None:
    _reset_run()
    var events: List[Event] = [MouseMoved(10.5, 20.25)]
    _ = apply_events(events, Viewport())
    assert_equal(Input.mouse_position(), Point(10.5, -20.25))


def test_position_is_in_logical_pixels_where_sdl_counts_pixels() raises -> None:
    # X11 at 150%: SDL's coordinates and the frame are both 900 x 600 pixels,
    # so a position isn't scaled into the frame, and the window is 600 x 400
    # logical pixels.
    _reset_run()
    var view = Viewport()
    view.set_size(900, 600, logical=(600.0, 400.0))
    var events: List[Event] = [MouseMoved(900.0, 0.0)]
    _ = apply_events(events, view, pointer_scale=1.0)
    assert_equal(Input.mouse_position(), Point(300.0, 200.0))


def test_focus_lost_releases_held_buttons() raises -> None:
    _reset_run()
    var events: List[Event] = [MouseButtonDown(Mouse.LEFT.value, 0, 0)]
    _ = apply_events(events, Viewport())
    assert_true(Input.is_pressed(Mouse.LEFT))

    events = [FocusLost()]
    _ = apply_events(events, Viewport())
    assert_false(Input.is_pressed(Mouse.LEFT))
    assert_true(Input.just_released(Mouse.LEFT))


def test_movement_adds_up_a_frames_motion_y_up() raises -> None:
    _reset_run()
    var events: List[Event] = [
        MouseMoved(13.0, 16.0, 3.0, -4.0),
        MouseMoved(14.0, 16.0, 1.0, 0.0),
    ]
    _ = apply_events(events, Viewport())
    assert_equal(Input.mouse_movement(), Vector(4.0, 4.0))

    _ = apply_events([], Viewport())
    assert_equal(Input.mouse_movement(), Vector(0.0, 0.0))


def test_movement_counts_where_the_position_stops() raises -> None:
    # Locked, or pinned at the window's edge: SDL holds the position but
    # still reports the motion, which is what a mouse-look camera turns by.
    _reset_run()
    var events: List[Event] = [MouseMoved(0.0, 0.0, 5.0, 0.0)]
    _ = apply_events(events, Viewport())
    assert_equal(Input.mouse_position(), Point(0.0, 0.0))
    assert_equal(Input.mouse_movement(), Vector(5.0, 0.0))


def test_mouse_button_from_name() raises -> None:
    assert_equal(Mouse.from_name("left").value(), Mouse.LEFT)
    assert_equal(Mouse.from_name("Forward").value(), Mouse.FORWARD)
    assert_false(Mouse.from_name("x1"))


def test_every_move_in_a_frame_is_an_event() raises -> None:
    # `position` keeps only the last; the events keep the whole path,
    # each mapped into screen space as `position` is.
    _reset_run()
    var events: List[Event] = [
        MouseMoved(1.0, 2.0, 1.0, 2.0),
        MouseMoved(3.0, 5.0, 2.0, 3.0),
        MouseMoved(6.0, 5.0, 3.0, 0.0),
    ]
    _ = apply_events(events, Viewport())
    ref log = Input.mouse_events()
    assert_equal(len(log), 3)
    assert_equal(log[0].kind, MouseEventKind.MOVE)
    assert_equal(log[0].position, Point(1.0, -2.0))
    assert_equal(log[1].position, Point(3.0, -5.0))
    assert_equal(log[1].movement, Vector(2.0, -3.0))
    assert_equal(log[2].position, Input.mouse_position())


def test_two_clicks_in_one_frame_keep_where_each_happened() raises -> None:
    _reset_run()
    var events: List[Event] = [
        MouseButtonDown(Mouse.LEFT.value, 10.0, 10.0),
        MouseButtonUp(Mouse.LEFT.value, 12.0, 10.0),
        MouseButtonDown(Mouse.LEFT.value, 40.0, 30.0),
    ]
    _ = apply_events(events, Viewport())
    ref log = Input.mouse_events()
    assert_true(log[0].is_press())
    assert_equal(log[0].position, Point(10.0, -10.0))
    assert_true(log[1].is_release())
    assert_equal(log[1].position, Point(12.0, -10.0))
    assert_true(log[2].is_press())
    assert_equal(log[2].position, Point(40.0, -30.0))
    assert_false(log[0].is_press(Mouse.RIGHT))


def test_a_scroll_is_a_wheel_event_where_the_pointer_is() raises -> None:
    _reset_run()
    var events: List[Event] = [
        MouseMoved(5.0, 5.0),
        MouseWheel(0.0, 0.5),
    ]
    _ = apply_events(events, Viewport())
    ref log = Input.mouse_events()
    assert_equal(log[1].kind, MouseEventKind.WHEEL)
    assert_equal(log[1].wheel, Vector(0.0, 0.5))
    assert_equal(log[1].position, Point(5.0, -5.0))
    assert_equal(log[1].button, Mouse.NONE)


def test_focus_lost_releases_each_held_button_as_an_event() raises -> None:
    _reset_run()
    var events: List[Event] = [
        MouseButtonDown(Mouse.LEFT.value, 0, 0),
        MouseButtonDown(Mouse.RIGHT.value, 0, 0),
    ]
    _ = apply_events(events, Viewport())
    events = [FocusLost()]
    _ = apply_events(events, Viewport())
    ref log = Input.mouse_events()
    assert_equal(len(log), 2)
    assert_true(log[0].is_release(Mouse.LEFT))
    assert_true(log[1].is_release(Mouse.RIGHT))


def test_a_button_let_go_after_focus_lost_is_released_once() raises -> None:
    _reset_run()
    var events: List[Event] = [MouseButtonDown(Mouse.LEFT.value, 0, 0)]
    _ = apply_events(events, Viewport())
    events = [FocusLost()]
    _ = apply_events(events, Viewport())
    events = [MouseButtonUp(Mouse.LEFT.value, 0, 0)]
    _ = apply_events(events, Viewport())
    assert_equal(len(Input.mouse_events()), 0)
    assert_false(Input.just_released(Mouse.LEFT))


def test_mouse_events_clear_each_frame() raises -> None:
    _reset_run()
    var events: List[Event] = [MouseMoved(1.0, 1.0)]
    _ = apply_events(events, Viewport())
    _ = apply_events([], Viewport())
    assert_equal(len(Input.mouse_events()), 0)


def test_a_mouse_events_time_is_on_the_real_clock() raises -> None:
    _reset_run()
    _time()[]._start(1_000_000_000)
    var events: List[Event] = [
        MouseMoved(1.0, 1.0, timestamp=1_100_000_000),
        MouseButtonDown(Mouse.LEFT.value, 1.0, 1.0, timestamp=1_200_000_000),
        MouseWheel(0.0, 1.0, timestamp=1_300_000_000),
    ]
    _ = apply_events(events, Viewport())
    ref log = Input.mouse_events()
    assert_almost_equal(log[0].time, 0.1)
    assert_almost_equal(log[1].time, 0.2)
    assert_almost_equal(log[2].time, 0.3)


def test_a_mouse_event_prints_in_keyword_form() raises -> None:
    var event = MouseEvent(
        MouseEventKind.PRESS, (1, 2), button=Mouse.LEFT, time=0.5
    )
    assert_equal(
        String(event),
        (
            "MouseEvent(kind=MouseEventKind.PRESS, position=Point(1.0, 2.0),"
            " button=Mouse.LEFT, movement=Vector(0.0, 0.0),"
            " wheel=Vector(0.0, 0.0), time=0.5)"
        ),
    )
    assert_equal(String(MouseEventKind.WHEEL), "MouseEventKind.WHEEL")
    assert_equal(String(MouseEventKind(9)), "MouseEventKind(9)")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
