"""Up to four players, one per gamepad: the left stick moves, the right
trigger boosts, `SOUTH` (Xbox A, PlayStation Cross) swaps colour with a
buzz and `START` returns home. A pad thumps as it joins, and the screen
says who joined or left.
"""

from create import *

comptime PLAYERS = 4
comptime SPEED = 300.0
comptime MESSAGE_SECONDS = 3.0

comptime COLORS = ColorScheme.dark()
comptime BACKGROUND = COLORS.background
comptime TEXT = COLORS.on_surface


@fieldwise_init
struct Gamepads(Program):
    var positions: List[Point]
    var colors: List[Int]
    var message: String
    var message_until: Float64

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Gamepads:
        var positions = List[Point]()
        var colors = List[Int]()
        for i in range(PLAYERS):
            positions.append(Point(Float64(i) * 120 - 180, 0))
            colors.append(i)

        return Gamepads(positions^, colors^, "", 0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.background(BACKGROUND)

        var palette = [
            Color.RED,
            Color.GREEN,
            Color.BLUE,
            Color.YELLOW,
            Color.CYAN,
            Color.MAGENTA,
        ]

        for i in range(PLAYERS):
            var player = "Player " + String(i + 1)
            var name = context.input.gamepad_name(player=i)

            # Say when a gamepad joins or leaves, and buzz it as it joins.
            if context.input.gamepad_just_connected(player=i):
                self.say(context, player + " joined: " + name)
                context.input.rumble(
                    0.3, low_frequency=1, high_frequency=0, player=i
                )
            if context.input.gamepad_just_disconnected(player=i):
                self.say(context, player + " left: " + name)

            if not context.input.is_gamepad_connected(player=i):
                continue

            # The left stick moves the player's circle, faster the further the
            # right trigger is pulled in.
            var speed = SPEED * (
                1 + context.input.gamepad_right_trigger(player=i)
            )
            var stick = context.input.gamepad_left_stick(player=i)
            self.positions[i] = (
                self.positions[i] + stick * speed * context.time.delta
            )

            if context.input.just_pressed(GamepadButton.SOUTH, player=i):
                self.colors[i] = (self.colors[i] + 1) % len(palette)
                context.input.rumble(
                    0.1, low_frequency=0, high_frequency=1, player=i
                )
            if context.input.just_pressed(GamepadButton.START, player=i):
                self.positions[i] = Point(Float64(i) * 120 - 180, 0)

            var pull = context.input.gamepad_left_trigger(player=i)
            canvas.fill(palette[self.colors[i]])
            canvas.circle(self.positions[i], 30 + 20 * pull)
            canvas.text_color(TEXT)
            canvas.text(String(i + 1), self.positions[i] + Vector(0, 45))

        canvas.text_color(TEXT)
        canvas.text_alignment(Align.LEFT)

        var connected = 0
        for i in range(PLAYERS):
            if context.input.is_gamepad_connected(player=i):
                connected += 1

        canvas.text(
            String(connected) + " of " + String(PLAYERS) + " gamepads",
            (canvas.left() + 20, canvas.top() - 30),
        )

        if context.time.elapsed < self.message_until:
            canvas.text(
                self.message, (canvas.left() + 20, canvas.bottom() + 20)
            )

        if connected == 0:
            canvas.text_alignment(Align.CENTER)
            canvas.text("Plug in a gamepad", (0, 0))

    def say(mut self, context: Context, message: String):
        self.message = message
        self.message_until = context.time.elapsed + MESSAGE_SECONDS


def main() raises:
    run[Gamepads](width=800, height=600)
