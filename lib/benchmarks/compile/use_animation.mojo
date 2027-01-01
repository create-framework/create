"""Compile benchmark: the `animation` package, used as programs use it.

See lib/scripts/benchmark_compile.py.
"""

from std.sys import argv

from create import *


def exercise() raises:
    var sheet = Image.solid(64, 16, Color.BLUE)
    var walk = Animation.from_sheet(sheet, 16, 16)
    var fast = walk.with(fps=24)
    print(
        walk.frame_count(),
        walk.frame(1).width(),
        fast.fps(),
        fast.frame_duration(),
        fast.duration(),
    )
    var animator = Animator(walk)
    animator.loop()
    animator.pause()
    animator.resume()
    animator.ping_pong()
    animator.play(fast)
    animator.set_animation(walk)
    print(animator.frame_index(), animator.is_playing(), animator.is_finished())
    print(animator.animation().frame_count(), animator)
    print(animator.frame().width(), animator.progress(), animator.is_paused())
    print(animator.just_finished())
    animator.stop()

    var fade = Tween(0.0, 1.0, 0.4, Easing.OUT_CUBIC)
    var real = Tween(0, 10, 2, clock=Clock.REAL)
    fade.play()
    real.ping_pong()
    fade.set_duration(0.8)
    print(
        fade.value(), fade.progress(), fade.duration(), fade.is_playing(), fade
    )
    fade.play_to(0)
    fade.pause()
    fade.resume()
    real.loop()
    print(real.is_finished(), real.just_finished(), real.value())
    real.stop()
    if len(argv()) > 99:  # never true: it keeps the loader compiled, not run
        var run = Animation.from_folder("assets/run", fps=10)
        print(run.frame_count())


def main() raises:
    exercise()
