"""Compile benchmark: the `input` package, used as programs use it.

A `Program` run headless for a few frames, which reads each device, its
events and each player's actions. See lib/scripts/benchmark_compile.py.
"""

from create import *


@fieldwise_init
struct Controls(Program):
    var position: Point

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Self:
        ref actions = context.input.actions()
        actions.bind("jump", Key.SPACE, Key.W, GamepadButton.SOUTH)
        actions.bind("fire", MouseButton.LEFT)
        actions.bind("save", Binding(Key.S, ctrl=True))
        actions.bind("redo", Binding(Key.Z, ctrl=True, shift=True))
        actions.bind_axis(
            "turn",
            negative=Key.Q,
            positive=Key.E,
            gamepad_axis=GamepadAxis.RIGHT_X,
        )
        actions.bind_vector(
            "move",
            left=Key.A,
            right=Key.D,
            down=Key.S,
            up=Key.W,
            stick=Stick.LEFT,
        )
        actions.bind(Action.QUIT, Key.ESCAPE)
        actions.unbind(Action.FULLSCREEN)
        context.input.actions(1).bind("jump", GamepadButton.SOUTH)
        context.input.actions(1).unbind("jump")
        return Self((0, 0))

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        ref actions = context.input.actions()
        if actions.just_pressed("jump") or actions.is_pressed("fire"):
            self.position = self.position + Vector.UP
        if actions.just_released("save"):
            print(actions.axis("turn"))
        self.position = (
            self.position + actions.vector("move") * context.time.delta
        )

        ref keyboard = context.input.keyboard
        if keyboard.is_pressed(Key.LEFT) or keyboard.just_pressed(Key.SPACE):
            print(
                keyboard.just_released(Key.CTRL),
                keyboard.text,
                keyboard.just_typed(Key.A),
            )
        for event in keyboard.events():
            if (
                event.is_press(Key.SPACE)
                or event.kind == KeyboardEventKind.RELEASE
            ):
                print(event.time, event.key)

        ref mouse = context.input.mouse
        if mouse.is_pressed(MouseButton.RIGHT) or mouse.just_pressed():
            print(
                mouse.position,
                mouse.movement,
                mouse.wheel,
                mouse.just_released(),
            )
        for event in mouse.events():
            if event.is_press() or event.kind == MouseEventKind.MOVE:
                print(event.position, event.time)

        var pad = context.input.gamepad()
        if pad.is_pressed(GamepadButton.START) or pad.just_pressed(
            GamepadButton.EAST
        ):
            print(
                pad.left_stick,
                pad.right_stick,
                pad.just_released(GamepadButton.NORTH),
            )
        for event in pad.events():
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
