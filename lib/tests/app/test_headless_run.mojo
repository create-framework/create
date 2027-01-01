# `HeadlessRun` steps a program a frame at a time, and what it is given
# between two frames reaches the program in the next one, as in a window.

from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)

from create import *


struct Recorder(Program):
    """Keeps what it read in its last `update`, and paints its frame's number
    into the red channel."""

    var presses: Int
    var releases: Int
    var is_held: Bool
    var text: String
    var mouse: Point
    var movement: Vector
    var wheel: Vector
    var clicks: Int
    var jumps: Int
    var stick: Vector
    var was_closing: Bool

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        app.input.bind("jump", Key.UP)
        self.presses = 0
        self.releases = 0
        self.is_held = False
        self.text = ""
        self.mouse = Point(0, 0)
        self.movement = Vector.ZERO
        self.wheel = Vector.ZERO
        self.clicks = 0
        self.jumps = 0
        self.stick = Vector.ZERO
        self.was_closing = False

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.presses += Int(app.input.just_pressed(Key.SPACE))
        self.releases += Int(app.input.just_released(Key.SPACE))
        self.is_held = app.input.is_pressed(Key.SPACE)
        self.text = app.input.typed_text
        self.mouse = app.input.mouse_position
        self.movement = app.input.mouse_movement
        self.wheel = app.input.mouse_wheel
        self.clicks += Int(app.input.just_pressed(Mouse.LEFT))
        self.jumps += Int(app.input.just_pressed("jump"))
        self.stick = app.input.gamepad_left_stick(player=1)
        self.was_closing = app.window.is_closing()
        canvas.background(Color(UInt8(app.time.frame_count()), 0, 0))
        if app.time.frame_count() == 50:
            app.window.close()
        if app.input.just_pressed(Key.X):
            raise Error("the program failed")


def _recorder() raises -> HeadlessRun[Recorder]:
    return HeadlessRun[Recorder](width=16, height=8)


def test_it_starts_with_frame_1_and_steps_from_there() raises -> None:
    var run = _recorder()
    assert_equal(run.app().time.frame_count(), 1)
    assert_equal(run.image().width(), 16)
    assert_equal(run.image().height(), 8)
    assert_equal(run.image().pixel(4, 4), Color(1, 0, 0))
    run.step()
    assert_equal(run.image().pixel(4, 4), Color(2, 0, 0))
    run.step(10)
    assert_equal(run.app().time.frame_count(), 12)
    assert_equal(run.image().pixel(4, 4), Color(12, 0, 0))
    assert_almost_equal(run.app().time.elapsed, 11 * 0.016)


def test_a_key_is_held_until_released() raises -> None:
    var run = _recorder()
    run.press(Key.SPACE)
    run.step()
    assert_equal(run.program().presses, 1)
    assert_true(run.program().is_held)
    run.step(3)
    assert_equal(run.program().presses, 1)
    assert_true(run.program().is_held)
    run.release(Key.SPACE)
    run.step(2)
    assert_equal(run.program().releases, 1)
    assert_false(run.program().is_held)


def test_a_key_tapped_between_two_frames_is_seen() raises -> None:
    var run = _recorder()
    run.press(Key.SPACE)
    run.release(Key.SPACE)
    # The first frame of several has the input.
    run.step(4)
    assert_equal(run.program().presses, 1)
    assert_equal(run.program().releases, 1)


def test_an_action_is_pressed_by_its_key() raises -> None:
    var run = _recorder()
    run.press(Key.UP)
    run.step(2)
    assert_equal(run.program().jumps, 1)


def test_text_lasts_one_frame() raises -> None:
    var run = _recorder()
    run.type_text("hé")
    run.type_text("llo")
    run.step()
    assert_equal(run.program().text, "héllo")
    run.step()
    assert_equal(run.program().text, "")


def test_the_mouse_moves_clicks_and_scrolls() raises -> None:
    var run = _recorder()
    run.move_mouse((3, 2))
    run.move_mouse((5, -1))
    run.press(Mouse.LEFT)
    run.scroll_mouse(Vector(0, 2))
    run.step()
    assert_equal(run.program().mouse, Point(5, -1))
    assert_equal(run.program().movement, Vector(5, -1))
    assert_equal(run.program().wheel, Vector(0, 2))
    assert_equal(run.program().clicks, 1)
    assert_equal(run.app().input.mouse_press_position, Point(5, -1))
    run.release(Mouse.LEFT)
    run.step()
    assert_true(run.app().input.just_released(Mouse.LEFT))
    assert_equal(run.program().movement, Vector.ZERO)
    assert_equal(run.program().mouse, Point(5, -1))


def test_a_gamepad_is_connected_as_it_is_used() raises -> None:
    var run = _recorder()
    run.move_gamepad_axis(GamepadAxis.LEFT_Y, 1, player=1)
    run.press(Gamepad.SOUTH)
    run.step()
    # Up is positive.
    assert_equal(run.program().stick, Vector(0, 1))
    assert_true(run.app().input.just_pressed(Gamepad.SOUTH))
    assert_false(run.app().input.is_pressed(Gamepad.SOUTH, player=1))
    run.release(Gamepad.SOUTH)
    run.move_gamepad_axis(GamepadAxis.RIGHT_TRIGGER, 1)
    run.step()
    assert_true(run.app().input.just_released(Gamepad.SOUTH))
    assert_true(run.app().input.is_pressed(Gamepad.RIGHT_TRIGGER))


def test_the_program_can_be_changed_between_frames() raises -> None:
    var run = _recorder()
    run.program().presses = 7
    run.app().window.set_title("Level 2")
    run.press(Key.SPACE)
    run.step()
    assert_equal(run.program().presses, 8)
    assert_equal(run.app().window.title(), "Level 2")


def test_it_ends_when_the_program_closes() raises -> None:
    var run = _recorder()
    run.step(100)
    assert_equal(run.app().time.frame_count(), 50)
    assert_true(run.app().window.is_closing())
    run.step()
    assert_equal(run.app().time.frame_count(), 50)
    assert_equal(run.image().pixel(4, 4), Color(50, 0, 0))


def test_closing_it_runs_one_last_frame() raises -> None:
    var run = _recorder()
    run.app().window.close()
    run.step(3)
    assert_equal(run.app().time.frame_count(), 2)
    assert_true(run.program().was_closing)


def test_an_error_reaches_the_caller_and_ends_the_run() raises -> None:
    var run = _recorder()
    run.press(Key.X)
    with assert_raises(contains="the program failed"):
        run.step()
    with assert_raises(contains="raised an error in an earlier frame"):
        run.step()


struct Fails(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        raise Error("__init__ failed")


def test_an_error_in_init_reaches_the_caller() raises -> None:
    with assert_raises(contains="__init__ failed"):
        _ = HeadlessRun[Fails]()


def test_it_takes_settings_and_a_window_size() raises -> None:
    var run = HeadlessRun[Recorder](
        RunSettings(title="Tested", width=16, height=8, frames=1),
        window_size=(32, 32),
    )
    run.step(2)
    assert_equal(run.app().time.frame_count(), 3)
    assert_equal(run.app().window.title(), "Tested")
    assert_equal(run.app().window.design_size(), (16, 8))
    assert_equal(run.app().window.size(), (32, 32))
    assert_equal(run.image().width(), 32)
    assert_equal(run.image().pixel(16, 2), Color.BLACK)  # the letterbox
    assert_equal(HeadlessRun[Recorder]().app().window.title(), "Recorder")


def test_two_runs_are_apart() raises -> None:
    var first = _recorder()
    var second = _recorder()
    first.press(Key.SPACE)
    first.step(3)
    second.step()
    assert_equal(first.program().presses, 1)
    assert_equal(second.program().presses, 0)
    assert_equal(first.app().time.frame_count(), 4)
    assert_equal(second.app().time.frame_count(), 2)


def test_it_draws_on_the_gpu() raises -> None:
    var run: HeadlessRun[Recorder]
    try:
        run = HeadlessRun[Recorder](
            width=16, height=8, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP test_it_draws_on_the_gpu:", e)
        return
    run.step(4)
    assert_equal(run.app().window.backend(), RenderBackend.GPU)
    assert_equal(run.image().pixel(4, 4), Color(5, 0, 0))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
