"""Compile benchmark: the `input` package, used as programs use it.

A `Program` run headless for a few frames, which reads every device's
presses, readings, and events through `Input`, and each player's actions.
See lib/scripts/benchmark_compile.py.
"""

from create import *


struct Controls(Program):
    var position: Point

    def __init__(out self, mut canvas: Canvas) raises:
        Input.bind("jump", Key.SPACE, Key.W, Gamepad.SOUTH)
        Input.bind("fire", Mouse.LEFT)
        Input.bind("save", Binding(Key.S, ctrl=True))
        Input.bind("redo", Binding(Key.Z, ctrl=True, shift=True))
        Input.bind_axis(
            "turn",
            negative=Key.Q,
            positive=Key.E,
            gamepad_axis=GamepadAxis.RIGHT_X,
        )
        Input.bind_vector(
            "move",
            left=Key.A,
            right=Key.D,
            down=Key.S,
            up=Key.W,
            stick=Stick.LEFT,
        )
        Input.bind(Action.QUIT, Key.ESCAPE)
        Input.unbind(Action.FULLSCREEN)
        Input.bind("jump", Gamepad.SOUTH, player=1)
        Input.unbind("jump", player=1)
        self.position = (0, 0)

    def update(mut self, mut canvas: Canvas) raises:
        if Input.just_pressed("jump") or Input.is_pressed("fire"):
            self.position = self.position + Vector.UP
        if Input.just_released("save"):
            print(Input.axis("turn"))
        self.position = self.position + Input.vector("move") * Time.delta()

        if Input.is_pressed(Key.LEFT) or Input.just_pressed(Key.SPACE):
            print(
                Input.just_released(Key.CTRL),
                Input.typed_text(),
                Input.just_typed(Key.A),
            )
        for event in Input.keyboard_events():
            if (
                event.is_press(Key.SPACE)
                or event.kind == KeyboardEventKind.RELEASE
            ):
                print(event.time, event.key)

        if Input.is_pressed(Mouse.RIGHT) or Input.just_pressed(Mouse.LEFT):
            print(
                Input.mouse_position(),
                Input.mouse_movement(),
                Input.mouse_wheel(),
                Input.just_released(Mouse.LEFT),
            )
        for event in Input.mouse_events():
            if event.is_press() or event.kind == MouseEventKind.MOVE:
                print(event.position, event.time)

        if Input.is_pressed(Gamepad.START) or Input.just_pressed(Gamepad.EAST):
            print(
                Input.gamepad_left_stick(),
                Input.gamepad_right_stick(),
                Input.just_released(Gamepad.NORTH),
            )
        for event in Input.gamepad_events():
            if (
                event.is_press(Gamepad.SOUTH)
                or event.kind == GamepadEventKind.AXIS
            ):
                print(event.time)
        print(
            Key.from_name("space").or_else(Key.NONE),
            Mouse.from_name("left"),
        )
        print(Gamepad.from_name("south"), GamepadAxis.LEFT_TRIGGER)


def exercise() raises:
    print(run_headless[Controls](160, 120, frames=3).width())


def main() raises:
    exercise()
