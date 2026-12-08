"""Two ways to build an animation, the playback modes and the run's time.

`idle` and `run` are cut out of one sprite sheet (row 0 and row 1 of the
same PNG), while `spin` is loaded from a folder of numbered frames. Both
end up as the same type, so nothing downstream cares which path was used.

Nothing ticks the animator: it reads its frame off the run's scaled time, so
Up and Down change the time scale and P pauses it, and the character's
animation and movement slow and stop together. The "Paused" banner pulses on
a tween built on real time, which the pause leaves running.

A and D (or Left and Right) run, Space spins, Up/Down scale time, P pauses.
"""

from create import *

comptime SIZE = 128
comptime GROUND = -140.0

# Transparent rows under the feet in the source cell, at the rendered scale.
comptime FOOT_PAD = 12.0

comptime SCALE_STEP = 0.25
comptime MIN_SCALE = 0.25
comptime MAX_SCALE = 2.0

comptime COLORS = ColorScheme.dark()
comptime BACKGROUND = COLORS.background
comptime GROUND_COLOR = COLORS.surface_container
comptime HINT = COLORS.on_surface_variant


@fieldwise_init
struct Game(Program):
    var idle: Animation
    var run: Animation
    var spin: Animation
    var animator: Animator
    var x: Float64
    var spinning: Bool
    var pulse: Tween

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Game:
        var sheet = Image.load("assets/character.png")

        # Row-major: the first four cells are the idle cycle, the next four
        # the run cycle. One sheet, two animations, no sheet type.
        var idle = Animation.from_sheet(sheet, 32, 32, start=0, count=4, fps=6)
        var run = Animation.from_sheet(sheet, 32, 32, start=4, count=4, fps=12)

        # The folder holds spin_1.png to spin_8.png, ordered by their
        # trailing number rather than alphabetically, so spin_10 would
        # follow spin_9.
        var spin = Animation.from_folder("assets/spin", fps=16)

        var animator = Animator(idle)
        animator.loop()

        # On real time, so it keeps pulsing while the run's time is paused.
        var pulse = Tween(0.8, Easing.IN_OUT_SINE, clock=Clock.REAL)
        pulse.ping_pong()

        return Game(idle^, run^, spin^, animator^, 0, False, pulse)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        var speed = 240 * context.time.delta

        if context.keyboard.just_pressed(Key.SPACE) and not self.spinning:
            # A one-shot: it holds its last frame and reports is_finished().
            self.animator.play(self.spin)
            self.spinning = True

        if self.spinning:
            if self.animator.is_finished():
                self.spinning = False
        else:
            var dx = 0.0
            if context.keyboard.is_down(Key.A) or context.keyboard.is_down(
                Key.LEFT
            ):
                dx -= speed
            if context.keyboard.is_down(Key.D) or context.keyboard.is_down(
                Key.RIGHT
            ):
                dx += speed
            self.x += dx

            # Called every single frame with whichever animation applies.
            # `set_animation` of the one already showing is a no-op, so this neither
            # rewinds to frame 0 sixty times a second nor undoes a pause;
            # `loop(...)` here would restart it every frame.
            if dx != 0:
                self.animator.set_animation(self.run)
            else:
                self.animator.set_animation(self.idle)

        # The run's time, not the animator's own: everything timed by
        # scaled time (the animator, and the movement by `delta` above)
        # slows and pauses together. Both apply from the next frame.
        if context.keyboard.just_pressed(Key.P):
            context.set_time_paused(not context.is_time_paused())

        if context.keyboard.just_pressed(Key.UP):
            context.set_time_scale(
                min(context.time_scale() + SCALE_STEP, MAX_SCALE)
            )

        if context.keyboard.just_pressed(Key.DOWN):
            context.set_time_scale(
                max(context.time_scale() - SCALE_STEP, MIN_SCALE)
            )

        var margin = Float64(SIZE) / 2
        self.x = clamp(self.x, canvas.left() + margin, canvas.right() - margin)

        canvas.background(BACKGROUND)

        canvas.set_stroke_enabled(False)

        # The ground runs from its surface all the way to the bottom edge, so
        # it never floats over the background however tall the window is.
        var height = GROUND - canvas.bottom()
        canvas.set_fill(GROUND_COLOR)
        canvas.rectangle(
            (0, canvas.bottom() + height / 2), canvas.right() * 2, height
        )

        # Rendered four times the 32x32 source size: pixel art wants to be
        # scaled up, and the sized overload does it without touching the asset.
        canvas.image(
            self.animator,
            (self.x, GROUND + SIZE / 2.0 - FOOT_PAD),
            SIZE,
            SIZE,
        )

        canvas.set_text_color(HINT)
        canvas.set_text_alignment(Align.TOP)
        canvas.set_font_size(20)
        canvas.text(
            "A/D: run   Space: spin   Up/Down: time scale   P: pause",
            (0, 140),
        )

        canvas.text(
            "Time scale: " + String(context.time_scale()) + "x",
            (0, 110),
        )

        if context.is_time_paused():
            canvas.set_text_color(
                HINT.lerp(COLORS.on_surface, self.pulse.value())
            )
            canvas.set_font_size(40)
            canvas.text("Paused", (0, 40))


def main() raises:
    run[Game]("Animation", width=800, height=600)
