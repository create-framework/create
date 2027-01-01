from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.image import Image
from create.animation import Animation, Animator
from create.time import Clock
from create.color import Color
from create.time._run_clock import _scaled_now, _real_now, _set_run_clock


def _advance(seconds: Float64):
    """Move the run's clock on, as the run loop does between frames."""
    _set_run_clock(_scaled_now() + seconds, _real_now() + seconds)


def _animation(count: Int, fps: Float64 = 10.0) raises -> Animation:
    var frames = List[Image]()
    for i in range(count):
        frames.append(Image.solid(1, 1, Color(UInt8(i), 0, 0)))
    return Animation(frames^, fps)


def test_starts_stopped_on_frame_zero() raises -> None:
    var a = Animator(_animation(4))
    assert_equal(a.frame_index(), 0)
    assert_false(a.is_playing())
    _advance(10.0)
    assert_equal(a.frame_index(), 0)


def test_advances_at_the_animation_rate() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.play()
    _advance(0.09)
    assert_equal(a.frame_index(), 0)
    _advance(0.02)  # 0.11s total -- one frame duration passed
    assert_equal(a.frame_index(), 1)


def test_loop_wraps() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.loop()
    for _ in range(10):
        _advance(0.1)
    # 10 steps over 4 frames: 0 -> 10 % 4 == 2
    assert_equal(a.frame_index(), 2)
    assert_true(a.is_playing())
    assert_false(a.is_finished())


def test_play_holds_the_last_frame() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.play()
    for _ in range(10):
        _advance(0.1)
    assert_equal(a.frame_index(), 3)
    assert_false(a.is_playing())
    assert_true(a.is_finished())


def test_a_long_frame_skips_ahead() raises -> None:
    var a = Animator(_animation(8, fps=10.0))
    a.loop()
    _advance(1.0)
    # Ten frame durations over eight frames.
    assert_equal(a.frame_index(), 2)


def test_pause_freezes_and_resume_continues() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.loop()
    _advance(0.1)
    a.pause()
    assert_false(a.is_playing())
    _advance(10.0)
    assert_equal(a.frame_index(), 1)
    a.resume()
    _advance(0.1)
    assert_equal(a.frame_index(), 2)


def test_stop_rewinds() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.loop()
    _advance(0.2)
    a.stop()
    assert_equal(a.frame_index(), 0)
    assert_false(a.is_playing())
    _advance(10.0)
    assert_equal(a.frame_index(), 0)


def test_resume_after_finish_does_not_restart() raises -> None:
    var a = Animator(_animation(2, fps=10.0))
    a.play()
    _advance(1.0)
    assert_true(a.is_finished())
    a.resume()
    assert_false(a.is_playing())
    assert_equal(a.frame_index(), 1)


def test_resume_leaves_a_stopped_animator_stopped() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.resume()
    _advance(0.2)
    assert_false(a.is_playing())
    assert_equal(a.frame_index(), 0)


def test_setting_the_current_animation_keeps_its_place() raises -> None:
    var anim = _animation(4, fps=10.0)
    var a = Animator(anim)
    a.loop()
    _advance(0.2)
    assert_equal(a.frame_index(), 2)
    for _ in range(3):
        a.set_animation(anim)
        assert_equal(a.frame_index(), 2)
        assert_true(a.is_playing())


def test_setting_the_animation_each_frame_keeps_it_playing() raises -> None:
    var anim = _animation(4, fps=10.0)
    var a = Animator(anim)
    for _ in range(6):
        a.set_animation(anim)
        _advance(0.1)
    # Six steps over four frames wrap round to frame two.
    assert_equal(a.frame_index(), 2)
    assert_true(a.is_playing())


def test_setting_the_animation_starts_a_stopped_animator() raises -> None:
    var anim = _animation(4, fps=10.0)
    var a = Animator(anim)
    a.set_animation(anim)
    assert_true(a.is_playing())
    _advance(0.2)
    a.stop()
    a.set_animation(anim)
    assert_true(a.is_playing())
    assert_equal(a.frame_index(), 0)


def test_setting_the_current_animation_keeps_it_paused() raises -> None:
    var anim = _animation(4, fps=10.0)
    var a = Animator(anim)
    a.set_animation(anim)
    _advance(0.1)
    a.pause()
    for _ in range(3):
        a.set_animation(anim)
        _advance(0.1)
    assert_false(a.is_playing())
    assert_equal(a.frame_index(), 1)
    a.resume()
    _advance(0.1)
    assert_equal(a.frame_index(), 2)


def test_setting_a_finished_animation_keeps_its_last_frame() raises -> None:
    var anim = _animation(2, fps=10.0)
    var a = Animator(anim)
    a.play()
    _advance(1.0)
    a.set_animation(anim)
    assert_true(a.is_finished())
    assert_equal(a.frame_index(), 1)


def test_setting_another_animation_starts_a_new_loop() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.loop()
    _advance(0.2)
    a.set_animation(_animation(2, fps=10.0))
    assert_equal(a.frame_index(), 0)
    assert_true(a.is_playing())
    assert_equal(a.animation().frame_count(), 2)
    for _ in range(3):
        _advance(0.1)
    assert_equal(a.frame_index(), 1)
    assert_false(a.is_finished())


def test_setting_another_frame_rate_keeps_its_place() raises -> None:
    var anim = _animation(4, fps=10.0)
    var a = Animator(anim)
    a.loop()
    _advance(0.25)
    a.set_animation(anim.with(fps=20.0))
    assert_equal(a.animation().fps(), 20.0)
    assert_equal(a.frame_index(), 2)
    # Half of frame 2 is left, which takes 0.025 s at the new rate.
    _advance(0.02)
    assert_equal(a.frame_index(), 2)
    _advance(0.01)
    assert_equal(a.frame_index(), 3)


def test_a_frame_rate_changed_every_frame_keeps_it_playing() raises -> None:
    var anim = _animation(8, fps=10.0)
    var a = Animator(anim)
    a.set_animation(anim)
    for i in range(6):
        a.set_animation(anim.with(fps=10 + i))
        _advance(0.1)
    # 1.0 + 1.1 + ... + 1.5 frames.
    assert_equal(a.frame_index(), 7)


def test_setting_an_animation_lets_a_one_shot_finish() raises -> None:
    var idle = _animation(4, fps=10.0)
    var attack = _animation(3, fps=10.0)
    var a = Animator(idle)
    a.set_animation(idle)
    a.play(attack)
    for i in range(3):
        a.set_animation(idle)
        assert_equal(a.animation().frame_count(), 3)
        assert_equal(a.frame_index(), i)
        _advance(0.1)
    assert_true(a.is_finished())
    a.set_animation(idle)
    assert_equal(a.animation().frame_count(), 4)
    assert_equal(a.frame_index(), 0)
    assert_true(a.is_playing())


def test_setting_another_frame_rate_leaves_a_one_shot_alone() raises -> None:
    var anim = _animation(4, fps=10.0)
    var a = Animator(anim)
    a.play()
    _advance(0.1)
    a.set_animation(anim.with(fps=20.0))
    assert_equal(a.animation().fps(), 10.0)
    _advance(1.0)
    a.set_animation(anim.with(fps=20.0))
    assert_true(a.is_finished())
    assert_equal(a.frame_index(), 3)


def test_setting_another_animation_keeps_a_pause() raises -> None:
    var run = _animation(4, fps=10.0)
    var idle = _animation(2, fps=10.0)
    var a = Animator(run)
    a.loop()
    _advance(0.2)
    a.pause()
    for _ in range(3):
        a.set_animation(idle)
        _advance(0.1)
    assert_equal(a.animation().frame_count(), 4)
    assert_equal(a.frame_index(), 2)
    a.resume()
    a.set_animation(idle)
    assert_equal(a.animation().frame_count(), 2)
    assert_equal(a.frame_index(), 0)
    assert_true(a.is_playing())


def test_setting_an_animation_keeps_a_paused_one_shot() raises -> None:
    var a = Animator(_animation(3, fps=10.0))
    a.play()
    _advance(0.1)
    a.pause()
    a.set_animation(_animation(2, fps=10.0))
    a.resume()
    a.set_animation(_animation(2, fps=10.0))
    assert_equal(a.animation().frame_count(), 3)
    assert_equal(a.frame_index(), 1)


def test_setting_an_animation_after_stop_starts_it() raises -> None:
    var a = Animator(_animation(3, fps=10.0))
    a.play()
    a.stop()
    a.set_animation(_animation(2, fps=10.0))
    assert_equal(a.animation().frame_count(), 2)
    assert_true(a.is_playing())


def test_play_with_an_animation_switches_and_starts() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.play(_animation(2, fps=10.0))
    assert_true(a.is_playing())
    assert_equal(a.animation().frame_count(), 2)
    _advance(0.1)
    assert_equal(a.frame_index(), 1)


def test_play_restarts_the_current_animation() raises -> None:
    var anim = _animation(4, fps=10.0)
    var a = Animator(anim)
    a.loop()
    _advance(0.2)
    a.play(anim)
    assert_equal(a.frame_index(), 0)
    assert_true(a.is_playing())


def test_play_replays_a_finished_one_shot() raises -> None:
    var anim = _animation(2, fps=10.0)
    var a = Animator(anim)
    a.play(anim)
    _advance(1.0)
    assert_true(a.is_finished())
    a.play(anim)
    assert_equal(a.frame_index(), 0)
    assert_true(a.is_playing())
    assert_false(a.is_finished())


def test_loop_restarts_the_current_animation() raises -> None:
    var anim = _animation(4, fps=10.0)
    var a = Animator(anim)
    a.loop(anim)
    _advance(0.2)
    a.loop(anim)
    assert_equal(a.frame_index(), 0)
    assert_true(a.is_playing())


def test_single_frame_animation_finishes() raises -> None:
    var a = Animator(_animation(1, fps=10.0))
    a.play()
    _advance(0.1)
    assert_equal(a.frame_index(), 0)
    assert_true(a.is_finished())


def test_ping_pong_shows_each_end_once() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.ping_pong()
    for expected in [0, 1, 2, 3, 2, 1, 0, 1, 2, 3, 2]:
        assert_equal(a.frame_index(), expected)
        assert_true(a.is_playing())
        _advance(0.1)
    assert_false(a.is_finished())


def test_ping_pong_of_one_or_two_frames() raises -> None:
    var one = Animator(_animation(1, fps=10.0))
    var two = Animator(_animation(1, fps=10.0))
    one.ping_pong()
    two.ping_pong(_animation(2, fps=10.0))
    for i in range(5):
        assert_equal(one.frame_index(), 0)
        assert_equal(one.progress(), 0.0)
        assert_equal(two.frame_index(), i % 2)
        _advance(0.1)


def test_play_and_loop_end_a_ping_pong() raises -> None:
    var a = Animator(_animation(3, fps=10.0))
    a.ping_pong()
    a.loop()
    _advance(0.3)
    assert_equal(a.frame_index(), 0)
    a.ping_pong()
    a.play()
    _advance(0.3)
    assert_equal(a.frame_index(), 2)
    assert_true(a.is_finished())


def test_setting_another_frame_rate_keeps_a_ping_pong() raises -> None:
    var anim = _animation(4, fps=10.0)
    var a = Animator(anim)
    a.ping_pong()
    _advance(0.4)
    a.set_animation(anim.with(fps=20.0))
    assert_equal(a.frame_index(), 2)
    _advance(0.05)
    assert_equal(a.frame_index(), 1)


def test_progress_runs_from_0_to_1() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    assert_equal(a.progress(), 0.0)
    a.play()
    _advance(0.05)
    assert_almost_equal(a.progress(), 0.125)
    _advance(0.35)
    assert_equal(a.progress(), 1.0)
    _advance(1.0)
    assert_equal(a.progress(), 1.0)


def test_progress_of_a_loop_starts_again() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.loop()
    for _ in range(4):
        _advance(0.1)
    # Exactly a lap, however the steps round.
    assert_equal(a.progress(), 0.0)
    _advance(0.1)
    assert_almost_equal(a.progress(), 0.25)


def test_progress_of_a_ping_pong_runs_back_down() raises -> None:
    var a = Animator(_animation(5, fps=10.0))
    a.ping_pong()
    _advance(0.2)
    assert_almost_equal(a.progress(), 0.5)
    _advance(0.2)
    assert_almost_equal(a.progress(), 1.0)
    _advance(0.1)
    assert_almost_equal(a.progress(), 0.75)


def test_frame_is_the_image_showing() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.loop()
    _advance(0.2)
    assert_equal(a.frame().pixel(0, 0), Color(2, 0, 0))


def test_is_paused_until_resumed_stopped_or_started() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.pause()
    assert_false(a.is_paused())
    a.loop()
    a.pause()
    assert_true(a.is_paused())
    a.resume()
    assert_false(a.is_paused())
    a.pause()
    a.stop()
    assert_false(a.is_paused())
    a.loop()
    a.pause()
    a.play()
    assert_false(a.is_paused())


def test_just_finished_for_one_frame() raises -> None:
    var a = Animator(_animation(2, fps=10.0))
    for _ in range(2):
        a.play()
        assert_false(a.just_finished())
        _advance(0.1)
        assert_false(a.just_finished())
        _advance(0.1)
        assert_true(a.just_finished())
        # Asking again in the same frame gives the same answer.
        assert_true(a.just_finished())
        a.set_animation(a.animation())
        assert_true(a.just_finished())
        _advance(0.1)
        assert_true(a.is_finished())
        assert_false(a.just_finished())


def test_just_finished_after_a_pause() raises -> None:
    var a = Animator(_animation(2, fps=10.0), clock=Clock.REAL)
    a.play()
    _advance(0.15)
    a.pause()
    _advance(1.0)
    assert_false(a.just_finished())
    a.resume()
    assert_false(a.just_finished())
    _advance(0.1)
    assert_true(a.just_finished())
    _advance(0.1)
    assert_false(a.just_finished())


def test_a_loop_never_just_finished() raises -> None:
    var a = Animator(_animation(2, fps=10.0))
    a.loop()
    for _ in range(5):
        _advance(0.1)
        assert_false(a.just_finished())


def test_writes_the_playhead() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.loop()
    _advance(0.2)
    assert_equal(
        String(a),
        (
            "Animator(frame_index=2, progress=0.5, clock=Clock.SCALED,"
            " playing=True, paused=False, finished=False)"
        ),
    )


def test_a_copy_keeps_time_until_commanded() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.loop()
    _advance(0.1)
    var b = a
    _advance(0.1)
    assert_equal(a.frame_index(), 2)
    assert_equal(b.frame_index(), 2)
    b.loop()
    _advance(0.1)
    assert_equal(a.frame_index(), 3)
    assert_equal(b.frame_index(), 1)
    assert_true(a.animation()._shares_frames(b.animation()))


def test_keeps_time_without_being_ticked() raises -> None:
    var a = Animator(_animation(4, fps=10.0))
    a.loop()
    _advance(0.25)
    assert_equal(a.frame_index(), 2)
    # Asking again in the same frame gives the same answer.
    assert_equal(a.frame_index(), 2)


def test_lands_on_a_frame_exactly_at_its_start() raises -> None:
    var a = Animator(_animation(8, fps=10.0))
    a.loop()
    for _ in range(3):
        _advance(0.1)
    assert_equal(a.frame_index(), 3)


def test_holds_while_the_run_time_is_paused() raises -> None:
    var a = Animator(_animation(8, fps=10.0))
    a.loop()
    _advance(0.2)
    _set_run_clock(_scaled_now(), _real_now() + 0.5)
    assert_equal(a.frame_index(), 2)


def test_on_real_time_runs_through_a_pause() raises -> None:
    var a = Animator(_animation(8, fps=10.0), clock=Clock.REAL)
    assert_equal(a.clock(), Clock.REAL)
    a.loop()
    _advance(0.2)
    _set_run_clock(_scaled_now(), _real_now() + 0.5)
    assert_equal(a.frame_index(), 7)


def test_a_clock_restarted_behind_it_shows_frame_zero() raises -> None:
    _set_run_clock(100.0, 100.0)
    var a = Animator(_animation(4, fps=10.0))
    a.loop()
    _set_run_clock(0.0, 0.0)
    assert_equal(a.frame_index(), 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
