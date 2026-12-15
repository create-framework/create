from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.input.mouse import Mouse
from create.input.mouse_event import MouseEvent
from create.input.mouse_event_kind import MouseEventKind
from create.input.mouse_button import MouseButton
from create.math.point import Point
from create.math.vector import Vector
from create.app.context import Context
from create.app._events import apply_events
from create.drawing._viewport import Viewport
from create.app._window.event import (
    Event,
    FocusLost,
    MouseButtonDown,
    MouseButtonUp,
    MouseMoved,
    MouseWheel,
)


def test_initial_mouse_position() raises -> None:
    var mouse = Mouse()
    assert_equal(mouse.position.x, 0.0)
    assert_equal(mouse.position.y, 0.0)


def test_initial_mouse_not_pressed() raises -> None:
    var mouse = Mouse()
    assert_equal(mouse.is_pressed(), False)


def test_mouse_button_initial() raises -> None:
    var mouse = Mouse()
    assert_equal(mouse.button, MouseButton.NONE)


def test_initial_wheel_and_press_pos_zero() raises -> None:
    var mouse = Mouse()
    assert_equal(mouse.wheel.x, 0.0)
    assert_equal(mouse.wheel.y, 0.0)
    assert_equal(mouse.press_position.x, 0.0)
    assert_equal(mouse.press_position.y, 0.0)


def test_none_is_never_held() raises -> None:
    var mouse = Mouse()
    mouse._held = -1
    mouse._just_pressed = -1
    assert_false(mouse.is_pressed(MouseButton.NONE))
    assert_false(mouse.just_pressed(MouseButton.NONE))


def test_mouse_button_prints_as_source() raises -> None:
    assert_equal(String(MouseButton.RIGHT), "MouseButton.RIGHT")
    assert_equal(String(MouseButton.NONE), "MouseButton.NONE")
    assert_equal(String(MouseButton(8)), "MouseButton(8)")


def test_no_mouse_buttons_held_initially() raises -> None:
    var mouse = Mouse()
    assert_equal(mouse.is_pressed(), False)
    assert_equal(mouse.is_pressed(MouseButton.MIDDLE), False)
    assert_equal(mouse.just_pressed(), False)
    assert_equal(mouse.just_released(), False)


def test_mouse_held_default_button() raises -> None:
    var mouse = Mouse()
    mouse._held |= 1 << 1
    assert_true(mouse.is_pressed())
    assert_equal(mouse.is_pressed(MouseButton.MIDDLE), False)


def test_mouse_held_specific_button() raises -> None:
    var mouse = Mouse()
    mouse._held |= 1 << 3
    assert_true(mouse.is_pressed(MouseButton.RIGHT))
    assert_equal(mouse.is_pressed(MouseButton.LEFT), False)


def test_multiple_mouse_buttons_held_independently() raises -> None:
    var mouse = Mouse()
    mouse._held |= 1 << 1
    mouse._held |= 1 << 2
    assert_true(mouse.is_pressed(MouseButton.LEFT))
    assert_true(mouse.is_pressed(MouseButton.MIDDLE))
    assert_equal(mouse.is_pressed(MouseButton.RIGHT), False)


def test_mouse_pressed_button() raises -> None:
    var mouse = Mouse()
    mouse._just_pressed |= 1 << 2
    assert_true(mouse.just_pressed(MouseButton.MIDDLE))
    assert_equal(mouse.just_pressed(MouseButton.LEFT), False)


def test_mouse_released_button() raises -> None:
    var mouse = Mouse()
    mouse._just_released |= 1 << 1
    assert_true(mouse.just_released())
    assert_equal(mouse.just_released(MouseButton.MIDDLE), False)


def test_new_frame_clears_wheel_and_edge_buttons() raises -> None:
    var mouse = Mouse()
    mouse.wheel = Vector(3.0, -2.0)
    mouse._just_pressed |= 1 << 1
    mouse._just_released |= 1 << 2
    mouse._new_frame()
    assert_equal(mouse.wheel.x, 0.0)
    assert_equal(mouse.wheel.y, 0.0)
    assert_equal(mouse.just_pressed(MouseButton.LEFT), False)
    assert_equal(mouse.just_released(MouseButton.MIDDLE), False)


def test_new_frame_leaves_held_state_alone() raises -> None:
    # A button held across the frame boundary is not an edge — only the
    # pressed/released bits and the per-frame wheel delta reset.
    var mouse = Mouse()
    mouse._held |= 1 << 1
    mouse._new_frame()
    assert_true(mouse.is_pressed(MouseButton.LEFT))


def test_set_mouse_records_the_position() raises -> None:
    var mouse = Mouse()
    mouse._move(Point(12.5, -30.25))
    assert_equal(mouse.position.x, 12.5)
    assert_equal(mouse.position.y, -30.25)


def test_mouse_is_a_position_and_the_wheel_a_displacement() raises -> None:
    # The split this type distinction exists for: a drag is the difference
    # between two locations, which is a Vector, while the wheel already is
    # one.
    var mouse = Mouse()
    mouse.press_position = Point(10.0, 20.0)
    mouse._move(Point(13.0, 24.0))
    var drag: Vector = mouse.position - mouse.press_position
    assert_equal(drag, Vector(3.0, 4.0))
    assert_equal(mouse.press_position + drag, mouse.position)
    mouse.wheel = Vector(0.0, -1.0)
    assert_equal(mouse.wheel.magnitude(), 1.0)


def test_wheel_adds_up_a_frames_scrolls() raises -> None:
    var context = Context()
    var events: List[Event] = [
        MouseWheel(0.0, 0.25),
        MouseWheel(0.0, 0.5),
        MouseWheel(1.0, 0.0),
    ]
    _ = apply_events(events, Viewport(), context)
    assert_equal(context.input.mouse.wheel, Vector(1.0, 0.75))

    _ = apply_events([], Viewport(), context)
    assert_equal(context.input.mouse.wheel, Vector(0.0, 0.0))


def test_position_keeps_its_fraction() raises -> None:
    var context = Context()
    var events: List[Event] = [MouseMoved(10.5, 20.25)]
    _ = apply_events(events, Viewport(), context)
    assert_equal(context.input.mouse.position, Point(10.5, -20.25))


def test_focus_lost_releases_held_buttons() raises -> None:
    var context = Context()
    var events: List[Event] = [MouseButtonDown(MouseButton.LEFT.value, 0, 0)]
    _ = apply_events(events, Viewport(), context)
    assert_true(context.input.mouse.is_pressed())

    events = [FocusLost()]
    _ = apply_events(events, Viewport(), context)
    assert_false(context.input.mouse.is_pressed())
    assert_true(context.input.mouse.just_released())


def test_movement_adds_up_a_frames_motion_y_up() raises -> None:
    var context = Context()
    var events: List[Event] = [
        MouseMoved(13.0, 16.0, 3.0, -4.0),
        MouseMoved(14.0, 16.0, 1.0, 0.0),
    ]
    _ = apply_events(events, Viewport(), context)
    assert_equal(context.input.mouse.movement, Vector(4.0, 4.0))

    _ = apply_events([], Viewport(), context)
    assert_equal(context.input.mouse.movement, Vector(0.0, 0.0))


def test_movement_counts_where_the_position_stops() raises -> None:
    # Locked, or pinned at the window's edge: SDL holds the position but
    # still reports the motion, which is what a mouse-look camera turns by.
    var context = Context()
    var events: List[Event] = [MouseMoved(0.0, 0.0, 5.0, 0.0)]
    _ = apply_events(events, Viewport(), context)
    assert_equal(context.input.mouse.position, Point(0.0, 0.0))
    assert_equal(context.input.mouse.movement, Vector(5.0, 0.0))


def test_mouse_button_from_name() raises -> None:
    assert_equal(MouseButton.from_name("left").value(), MouseButton.LEFT)
    assert_equal(MouseButton.from_name("Forward").value(), MouseButton.FORWARD)
    assert_false(MouseButton.from_name("x1"))


def test_a_mouse_prints_in_keyword_form() raises -> None:
    var mouse = Mouse()
    mouse.position = Point(1, 2)
    assert_equal(
        String(mouse),
        (
            "Mouse(position=Point(1.0, 2.0), button=MouseButton.NONE,"
            " movement=Vector(0.0, 0.0), wheel=Vector(0.0, 0.0),"
            " press_position=Point(0.0, 0.0))"
        ),
    )


def test_every_move_in_a_frame_is_an_event() raises -> None:
    # `position` keeps only the last; the events keep the whole path,
    # each mapped into screen space as `position` is.
    var context = Context()
    var events: List[Event] = [
        MouseMoved(1.0, 2.0, 1.0, 2.0),
        MouseMoved(3.0, 5.0, 2.0, 3.0),
        MouseMoved(6.0, 5.0, 3.0, 0.0),
    ]
    _ = apply_events(events, Viewport(), context)
    ref log = context.input.mouse.events()
    assert_equal(len(log), 3)
    assert_equal(log[0].kind, MouseEventKind.MOVE)
    assert_equal(log[0].position, Point(1.0, -2.0))
    assert_equal(log[1].position, Point(3.0, -5.0))
    assert_equal(log[1].movement, Vector(2.0, -3.0))
    assert_equal(log[2].position, context.input.mouse.position)


def test_two_clicks_in_one_frame_keep_where_each_happened() raises -> None:
    var context = Context()
    var events: List[Event] = [
        MouseButtonDown(MouseButton.LEFT.value, 10.0, 10.0),
        MouseButtonUp(MouseButton.LEFT.value, 12.0, 10.0),
        MouseButtonDown(MouseButton.LEFT.value, 40.0, 30.0),
    ]
    _ = apply_events(events, Viewport(), context)
    ref log = context.input.mouse.events()
    assert_true(log[0].is_press())
    assert_equal(log[0].position, Point(10.0, -10.0))
    assert_true(log[1].is_release())
    assert_equal(log[1].position, Point(12.0, -10.0))
    assert_true(log[2].is_press())
    assert_equal(log[2].position, Point(40.0, -30.0))
    assert_false(log[0].is_press(MouseButton.RIGHT))


def test_a_scroll_is_a_wheel_event_where_the_pointer_is() raises -> None:
    var context = Context()
    var events: List[Event] = [
        MouseMoved(5.0, 5.0),
        MouseWheel(0.0, 0.5),
    ]
    _ = apply_events(events, Viewport(), context)
    ref log = context.input.mouse.events()
    assert_equal(log[1].kind, MouseEventKind.WHEEL)
    assert_equal(log[1].wheel, Vector(0.0, 0.5))
    assert_equal(log[1].position, Point(5.0, -5.0))
    assert_equal(log[1].button, MouseButton.NONE)


def test_focus_lost_releases_each_held_button_as_an_event() raises -> None:
    var context = Context()
    var events: List[Event] = [
        MouseButtonDown(MouseButton.LEFT.value, 0, 0),
        MouseButtonDown(MouseButton.RIGHT.value, 0, 0),
    ]
    _ = apply_events(events, Viewport(), context)
    events = [FocusLost()]
    _ = apply_events(events, Viewport(), context)
    ref log = context.input.mouse.events()
    assert_equal(len(log), 2)
    assert_true(log[0].is_release(MouseButton.LEFT))
    assert_true(log[1].is_release(MouseButton.RIGHT))


def test_a_button_let_go_after_focus_lost_is_released_once() raises -> None:
    var context = Context()
    var events: List[Event] = [MouseButtonDown(MouseButton.LEFT.value, 0, 0)]
    _ = apply_events(events, Viewport(), context)
    events = [FocusLost()]
    _ = apply_events(events, Viewport(), context)
    events = [MouseButtonUp(MouseButton.LEFT.value, 0, 0)]
    _ = apply_events(events, Viewport(), context)
    assert_equal(len(context.input.mouse.events()), 0)
    assert_false(context.input.mouse.just_released(MouseButton.LEFT))


def test_mouse_events_clear_each_frame() raises -> None:
    var context = Context()
    var events: List[Event] = [MouseMoved(1.0, 1.0)]
    _ = apply_events(events, Viewport(), context)
    _ = apply_events([], Viewport(), context)
    assert_equal(len(context.input.mouse.events()), 0)


def test_a_mouse_events_time_is_on_the_real_clock() raises -> None:
    var context = Context()
    context.time._start(1_000_000_000)
    var events: List[Event] = [
        MouseMoved(1.0, 1.0, timestamp=1_100_000_000),
        MouseButtonDown(
            MouseButton.LEFT.value, 1.0, 1.0, timestamp=1_200_000_000
        ),
        MouseWheel(0.0, 1.0, timestamp=1_300_000_000),
    ]
    _ = apply_events(events, Viewport(), context)
    ref log = context.input.mouse.events()
    assert_almost_equal(log[0].time, 0.1)
    assert_almost_equal(log[1].time, 0.2)
    assert_almost_equal(log[2].time, 0.3)


def test_a_mouse_event_prints_in_keyword_form() raises -> None:
    var event = MouseEvent(
        MouseEventKind.PRESS, (1, 2), button=MouseButton.LEFT, time=0.5
    )
    assert_equal(
        String(event),
        (
            "MouseEvent(kind=MouseEventKind.PRESS, position=Point(1.0, 2.0),"
            " button=MouseButton.LEFT, movement=Vector(0.0, 0.0),"
            " wheel=Vector(0.0, 0.0), time=0.5)"
        ),
    )
    assert_equal(String(MouseEventKind.WHEEL), "MouseEventKind.WHEEL")
    assert_equal(String(MouseEventKind(9)), "MouseEventKind(9)")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
