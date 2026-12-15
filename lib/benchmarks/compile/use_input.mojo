"""Compile benchmark: the `input` package, used as programs use it.

A `Program` run headless for a few frames, which reads every device's
presses, readings and events through `Input`, and each player's actions.
See lib/scripts/benchmark_compile.py.
"""

from create import *


@fieldwise_init
struct Controls(Program):
    var position: Point

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Self:
        ref input = context.input
        input.bind("jump", Key.SPACE, Key.W, GamepadButton.SOUTH)
        input.bind("fire", MouseButton.LEFT)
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
        context.input.bind("jump", GamepadButton.SOUTH, player=1)
        context.input.unbind("jump", player=1)
        return Self((0, 0))

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        ref input = context.input
        if input.just_pressed("jump") or input.is_pressed("fire"):
            self.position = self.position + Vector.UP
        if input.just_released("save"):
            print(input.axis("turn"))
        self.position = (
            self.position + input.vector("move") * context.time.delta
        )

        if input.is_pressed(Key.LEFT) or input.just_pressed(Key.SPACE):
            print(
                input.just_released(Key.CTRL),
                input.typed_text,
                input.just_typed(Key.A),
            )
        for event in input.keyboard_events():
            if (
                event.is_press(Key.SPACE)
                or event.kind == KeyboardEventKind.RELEASE
            ):
                print(event.time, event.key)

        if input.is_pressed(MouseButton.RIGHT) or input.just_pressed(
            MouseButton.LEFT
        ):
            print(
                input.mouse_position,
                input.mouse_movement,
                input.mouse_wheel,
                input.just_released(MouseButton.LEFT),
            )
        for event in input.mouse_events():
            if event.is_press() or event.kind == MouseEventKind.MOVE:
                print(event.position, event.time)

        if input.is_pressed(GamepadButton.START) or input.just_pressed(
            GamepadButton.EAST
        ):
            print(
                input.gamepad_left_stick(),
                input.gamepad_right_stick(),
                input.just_released(GamepadButton.NORTH),
            )
        for event in input.gamepad_events():
            if (
                event.is_press(GamepadButton.SOUTH)
                or event.kind == GamepadEventKind.AXIS
            ):
                print(event.time)
        print(
            Key.from_name("space").or_else(Key.NONE),
            MouseButton.from_name("left"),
        )
        print(GamepadButton.from_name("south"), GamepadAxis.LEFT_TRIGGER)


def exercise() raises:
    print(run_headless[Controls](160, 120, frames=3).width())


def main() raises:
    exercise()
