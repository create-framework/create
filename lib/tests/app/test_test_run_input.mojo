"""The input a test gives a `TestRun`, as the program, its actions, and its
widgets read it."""

from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)

from create import *


@fieldwise_init
struct Reading(Copyable, Movable):
    """What one frame read of a key or a button."""

    var pressed: Bool
    var just_pressed: Bool
    var just_released: Bool

    @staticmethod
    def idle() -> Reading:
        return Reading(False, False, False)


struct Reader(Program):
    """Reads what the frame's input is, and keeps it."""

    var space: Reading
    var click: Reading
    var south: Reading
    var trigger: Reading
    var jumps: Int
    var move: Vector
    var events: List[KeyboardEvent]
    var typed: String

    def __init__(out self, mut canvas: Canvas):
        self.space = Reading.idle()
        self.click = Reading.idle()
        self.south = Reading.idle()
        self.trigger = Reading.idle()
        self.jumps = 0
        self.move = Vector.ZERO
        self.events = []
        self.typed = ""
        Input.bind("jump", Key.SPACE, Gamepad.SOUTH)
        Input.bind_vector("move", left=Key.A, right=Key.D, stick=Stick.LEFT)
        Input.bind(Action.QUIT, Key.ESCAPE)

    def update(mut self, mut canvas: Canvas):
        self.space = Reading(
            Input.is_pressed(Key.SPACE),
            Input.just_pressed(Key.SPACE),
            Input.just_released(Key.SPACE),
        )
        self.click = Reading(
            Input.is_pressed(Mouse.LEFT),
            Input.just_pressed(Mouse.LEFT),
            Input.just_released(Mouse.LEFT),
        )
        self.south = Reading(
            Input.is_pressed(Gamepad.SOUTH),
            Input.just_pressed(Gamepad.SOUTH),
            Input.just_released(Gamepad.SOUTH),
        )
        self.trigger = Reading(
            Input.is_pressed(Gamepad.LEFT_TRIGGER),
            Input.just_pressed(Gamepad.LEFT_TRIGGER),
            Input.just_released(Gamepad.LEFT_TRIGGER),
        )
        self.jumps += 1 if Input.just_pressed("jump") else 0
        self.move = Input.vector("move")
        self.events = Input.keyboard_events().copy()
        self.typed += Input.typed_text()


def check(reading: Reading, pressed: Bool, down: Bool, up: Bool) raises:
    assert_equal(reading.pressed, pressed)
    assert_equal(reading.just_pressed, down)
    assert_equal(reading.just_released, up)


def test_a_key_is_just_pressed_for_one_frame() raises:
    var reader = TestRun[Reader](8, 8)
    reader.press(Key.SPACE)
    # Nothing happens before the step.
    check(reader.program().space, False, False, False)
    reader.step()
    check(reader.program().space, True, True, False)
    reader.step()
    check(reader.program().space, True, False, False)
    reader.release(Key.SPACE)
    reader.step()
    check(reader.program().space, False, False, True)
    reader.step()
    check(reader.program().space, False, False, False)


def test_a_press_is_one_frame_s_of_a_long_step() raises:
    var reader = TestRun[Reader](8, 8)
    reader.press(Key.SPACE)
    reader.step(frames=20)
    assert_equal(reader.program().jumps, 1)
    check(reader.program().space, True, False, False)


def test_a_tap_between_two_steps_has_both_edges() raises:
    var reader = TestRun[Reader](8, 8)
    reader.press(Key.SPACE)
    reader.release(Key.SPACE)
    reader.step()
    check(reader.program().space, False, True, True)
    assert_equal(reader.program().jumps, 1)


def test_events_carry_their_time_and_modifiers() raises:
    var reader = TestRun[Reader](8, 8)
    reader.step(frames=10)
    reader.press(Key.LEFT_CTRL)
    reader.press(Key.S)
    reader.press(Key.S)
    reader.step()
    ref events = reader.program().events
    assert_equal(len(events), 3)
    assert_true(events[1].is_press(Key.S))
    assert_true(events[1].ctrl)
    assert_equal(events[2].kind, KeyboardEventKind.REPEAT)
    assert_almost_equal(events[1].time, 0.16)


def test_a_bound_action_reads_the_input() raises:
    var reader = TestRun[Reader](8, 8)
    reader.press(Key.D)
    reader.step()
    assert_equal(reader.program().move, Vector(1, 0))
    reader.press(Key.ESCAPE)
    reader.step()
    assert_false(reader.is_running())


def test_a_mouse_button_is_pressed_where_the_pointer_is() raises:
    var clicker = TestRun[Pointing](200, 100)
    clicker.move_mouse((30, -20))
    clicker.press(Mouse.LEFT)
    clicker.move_mouse((40, -20))
    clicker.scroll(Vector(0, 2))
    clicker.step()
    assert_equal(clicker.program().pressed_at, Point(30, -20))
    assert_equal(clicker.program().position, Point(40, -20))
    assert_equal(clicker.program().movement, Vector(40, -20))
    assert_equal(clicker.program().wheel, Vector(0, 2))
    clicker.step()
    assert_equal(clicker.program().movement, Vector.ZERO)
    assert_equal(clicker.program().wheel, Vector.ZERO)


def test_a_locked_mouse_moves_without_its_pointer() raises:
    var clicker = TestRun[Pointing](200, 100)
    clicker.program().lock = True
    clicker.step()
    clicker.move_mouse_by(Vector(500, 0))
    clicker.step()
    assert_equal(clicker.program().position, Point(0, 0))
    assert_equal(clicker.program().movement, Vector(500, 0))


struct Pointing(Program):
    var lock: Bool
    var pressed_at: Point
    var position: Point
    var movement: Vector
    var wheel: Vector

    def __init__(out self, mut canvas: Canvas):
        self.lock = False
        self.pressed_at = Point(0, 0)
        self.position = Point(0, 0)
        self.movement = Vector.ZERO
        self.wheel = Vector.ZERO

    def update(mut self, mut canvas: Canvas):
        Input.set_mouse_locked(self.lock)
        self.pressed_at = Input.mouse_press_position()
        self.position = Input.mouse_position()
        self.movement = Input.mouse_movement()
        self.wheel = Input.mouse_wheel()


def test_a_gamepad_s_buttons_and_sticks() raises:
    var reader = TestRun[Reader](8, 8)
    assert_equal(reader.connect_gamepad(), 0)
    reader.press(Gamepad.SOUTH)
    reader.move_stick(Stick.LEFT, Vector(0, 1))
    reader.step()
    check(reader.program().south, True, True, False)
    assert_equal(reader.program().jumps, 1)
    assert_equal(reader.program().move, Vector(0, 1))
    reader.release(Gamepad.SOUTH)
    # Inside the dead zone.
    reader.move_stick(Stick.LEFT, Vector(0.1, 0))
    reader.step()
    check(reader.program().south, False, False, True)
    assert_equal(reader.program().move, Vector.ZERO)


def test_a_trigger_is_pulled_or_pressed() raises:
    var reader = TestRun[Reader](8, 8)
    _ = reader.connect_gamepad()
    reader.pull_trigger(Gamepad.LEFT_TRIGGER, 0.3)
    reader.step()
    check(reader.program().trigger, False, False, False)
    reader.pull_trigger(Gamepad.LEFT_TRIGGER, 0.8)
    reader.step()
    check(reader.program().trigger, True, True, False)
    reader.release(Gamepad.LEFT_TRIGGER)
    reader.step()
    check(reader.program().trigger, False, False, True)
    reader.press(Gamepad.LEFT_TRIGGER)
    reader.step()
    check(reader.program().trigger, True, True, False)


def test_a_gamepad_takes_the_first_free_player() raises:
    var reader = TestRun[Reader](8, 8)
    assert_equal(reader.connect_gamepad(), 0)
    assert_equal(reader.connect_gamepad("Second"), 1)
    reader.press(Gamepad.SOUTH)
    reader.step()
    reader.disconnect_gamepad()
    reader.step()
    # What it held came up with it.
    check(reader.program().south, False, False, True)
    # The second pad is still player 1's, and isn't player 0's to press.
    reader.press(Gamepad.SOUTH, player=1)
    reader.step()
    check(reader.program().south, False, False, False)
    assert_equal(reader.connect_gamepad(), 0)


def test_text_is_typed_where_the_program_takes_it() raises:
    var form = TestRun[Form](400, 300)
    form.type_text("lost")
    form.step()
    assert_equal(form.program().name.text(), "")
    form.move_mouse(form.program().name.rect.position)
    form.press(Mouse.LEFT)
    form.step()
    form.release(Mouse.LEFT)
    form.step()
    form.type_text("Ada")
    form.step()
    assert_equal(form.program().name.text(), "Ada")
    form.press(Key.BACKSPACE)
    form.step()
    assert_equal(form.program().name.text(), "Ad")


def test_a_button_is_clicked() raises:
    var form = TestRun[Form](400, 300)
    form.move_mouse(form.program().send.rect.position)
    form.press(Mouse.LEFT)
    form.step()
    assert_equal(form.program().sent, 0)
    form.release(Mouse.LEFT)
    form.step()
    assert_equal(form.program().sent, 1)


struct Form(Program):
    var name: TextField
    var send: Button
    var sent: Int

    def __init__(out self, mut canvas: Canvas):
        self.name = TextField(rect=Rectangle((0, 50), 200, 40))
        self.send = Button("Send", Rectangle((0, -50), 200, 40))
        self.sent = 0

    def update(mut self, mut canvas: Canvas) raises:
        self.name.update(canvas)
        self.send.update(canvas)
        canvas.draw(self.name)
        canvas.draw(self.send)
        if self.send.just_clicked():
            self.sent += 1


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
