"""Compile benchmark: the `input` package, used as programs use it.

A `Program` run headless for a few frames, which reads every device's
presses, readings, and events through `Input`, and each player's actions.
See lib/scripts/benchmark_compile.py.
"""

from create import *


struct Controls(Program):
    var position: Point

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        ref input = app.input
        input.bind("jump", Key.SPACE, Key.W, Gamepad.SOUTH)
        input.bind("fire", Mouse.LEFT)
        input.bind("save", Binding(Key.S, ctrl=True))
        input.bind("redo", Binding(Key.Z, ctrl=True, shift=True))
        input.bind_axis(
            "turn",
            negative=Key.Q,
            positive=Key.E,
            gamepad_axis=GamepadAxis.RIGHT_X,
        )
        input.bind_vector(
            "move",
            left=Key.A,
            right=Key.D,
            down=Key.S,
            up=Key.W,
            stick=Stick.LEFT,
        )
        input.bind(Action.QUIT, Key.ESCAPE)
        input.unbind(Action.FULLSCREEN)
        app.input.bind("jump", Gamepad.SOUTH, player=1)
        app.input.unbind("jump", player=1)
        self.position = (0, 0)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        ref input = app.input
        if input.just_pressed("jump") or input.is_pressed("fire"):
            self.position = self.position + Vector.UP
        if input.just_released("save"):
            print(input.axis("turn"), input.axis("turn", player=None))
        if input.just_typed("jump") or input.just_pressed(
            Binding(Key.Z, ctrl=True)
        ):
            for binding in input.bindings("move", direction=Vector.LEFT):
                print(input.label(binding), binding.name())
        self.position = self.position + input.vector("move") * app.time.delta

        if input.is_pressed(Key.LEFT) or input.just_pressed(Key.SPACE):
            print(
                input.just_released(Key.CTRL),
                input.typed_text,
                input.just_typed(Key.A),
            )
        for event in input.keyboard_events():
            if event.is_press(Key.SPACE) or event.is_release():
                print(event.time, event.key)

        if input.is_pressed(Mouse.RIGHT) or input.just_pressed(Mouse.LEFT):
            print(
                input.mouse_position,
                input.mouse_movement,
                input.mouse_wheel,
                input.just_released(Mouse.LEFT),
            )
        for event in input.mouse_events():
            if event.is_press(Mouse.LEFT) or event.is_move():
                print(event.position, event.time)

        if input.is_pressed(Gamepad.START) or input.just_pressed(Gamepad.EAST):
            print(
                input.gamepad_left_stick(),
                input.gamepad_right_stick(),
                input.gamepad_stick(Stick.LEFT, player=None),
                input.just_released(Gamepad.NORTH),
            )
        for event in input.gamepad_events():
            if event.is_press(Gamepad.SOUTH) or event.is_axis():
                print(event.time)
        print(
            Binding.from_name("ctrl+space").or_else(Key.NONE),
            Key.from_name("space").or_else(Key.NONE),
            Mouse.from_name("left"),
        )
        print(Gamepad.from_name("south"), GamepadAxis.LEFT_TRIGGER)


def exercise() raises:
    print(run_headless[Controls](160, 120, frames=3).width())


def main() raises:
    exercise()
