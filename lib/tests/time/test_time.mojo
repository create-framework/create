from std.testing import (
    TestSuite,
    assert_equal,
    assert_almost_equal,
    assert_false,
    assert_true,
)
from create.time.time import Time
from create.time.frame_mode import FrameMode
from create.time.run_clock import RunClock


def _started(now: Int) raises -> Time:
    var t = Time()
    t._start(now)
    return t^


def test_fresh_time_is_zeroed() raises -> None:
    var t = Time()
    assert_equal(t.delta(), 0.0)
    assert_equal(t.elapsed(), 0.0)
    assert_equal(t.real_delta(), 0.0)
    assert_equal(t.real_elapsed(), 0.0)


def test_first_tick_measures_from_the_seed_not_the_epoch() raises -> None:
    # The regression this struct exists to prevent: the window clock counts
    # from process start, so an unseeded Time would report 900_016 ms here.
    var t = _started(900_000_000_000)
    t._tick(900_016_000_000)
    assert_almost_equal(t.delta(), 0.016)


def test_delta_is_nanoseconds_in_seconds() raises -> None:
    var t = _started(0)
    t._tick(50_000_000)
    assert_almost_equal(t.delta(), 0.05)


def test_a_slow_frame_moves_scaled_time_by_the_limit() raises -> None:
    # A 3 s hitch: scaled time takes one 0.1 s step, and real time all of it.
    var t = _started(0)
    t._tick(3_000_000_000)
    assert_almost_equal(t.delta(), 0.1)
    assert_almost_equal(t.elapsed(), 0.1)
    assert_almost_equal(t.real_delta(), 3.0)
    assert_almost_equal(t.real_elapsed(), 3.0)
    # The next frame is an ordinary one: the time cut off is never made up.
    t._tick(3_016_000_000)
    assert_almost_equal(t.delta(), 0.016)
    assert_almost_equal(t.elapsed(), 0.116)


def test_a_frame_as_long_as_the_limit_counts_in_full() raises -> None:
    var t = _started(0)
    t._tick(100_000_000)
    assert_almost_equal(t.delta(), 0.1)


def test_the_limit_applies_before_the_scale() raises -> None:
    # An ordinary frame at 10 times the speed isn't mistaken for a slow one,
    # and a slow frame is scaled from the limit.
    var t = _started(0)
    t._tick(16_000_000, 10.0)
    assert_almost_equal(t.delta(), 0.16)
    t._tick(3_016_000_000, 10.0)
    assert_almost_equal(t.delta(), 1.0)
    t._tick(6_016_000_000, 0.5)
    assert_almost_equal(t.delta(), 0.05)


def test_the_limit_applies_after_a_wait_is_left_out() raises -> None:
    # 5 s since the last frame: 4.98 s waiting, then 4 s of 5 s waiting.
    var t = _started(0)
    t._tick(5_000_000_000, 1.0, waited=4_980_000_000)
    assert_almost_equal(t.delta(), 0.02)
    t._tick(10_000_000_000, 1.0, waited=4_000_000_000)
    assert_almost_equal(t.delta(), 0.1)


def test_a_low_frame_rate_cap_raises_the_limit() raises -> None:
    # Frames held to 5 a second last 0.2 s on purpose, or a little more when
    # the loop wakes late, and count in full; a hitch is still limited.
    var time = Time()
    time._start(0)
    time.set_max_frame_rate(5)
    time._advance(200_000_000)
    assert_almost_equal(time.delta(), 0.2)
    time._advance(410_000_000)
    assert_almost_equal(time.delta(), 0.21)
    time._advance(3_410_000_000)
    assert_almost_equal(time.delta(), 0.4)
    # A cap of 60 leaves the limit at 0.1 s.
    time.set_max_frame_rate(60)
    time._advance(6_410_000_000)
    assert_almost_equal(time.delta(), 0.1)


def test_delta_spans_only_the_last_frame() raises -> None:
    var t = _started(1_000_000_000)
    t._tick(1_016_000_000)
    t._tick(1_048_000_000)
    assert_almost_equal(t.delta(), 0.032)


def test_elapsed_accumulates_across_frames() raises -> None:
    var t = _started(1_000_000_000)
    t._tick(1_016_000_000)
    t._tick(1_048_000_000)
    t._tick(1_064_000_000)
    assert_almost_equal(t.elapsed(), 0.064)


def test_elapsed_tracks_total_span_since_the_seed() raises -> None:
    # Summing deltas and differencing the endpoints must agree, so a sketch
    # can use `elapsed` in place of its own accumulator without drifting.
    var t = _started(5_000_000_000)
    t._tick(5_010_000_000)
    t._tick(5_037_000_000)
    t._tick(5_100_000_000)
    assert_almost_equal(t.elapsed(), 0.100)


def test_delta_keeps_fractions_of_a_millisecond() raises -> None:
    # A 144 Hz frame lasts 6.944 ms, which a millisecond clock would round
    # to 6 or 7: a jitter in everything moved by delta.
    var t = _started(0)
    t._tick(6_944_444)
    assert_almost_equal(t.delta(), 0.006944444, atol=1e-12)
    t._tick(13_888_889)
    assert_almost_equal(t.delta(), 0.006944445, atol=1e-12)
    assert_almost_equal(t.real_elapsed(), 0.013888889, atol=1e-12)


def test_zero_length_frame_is_harmless() raises -> None:
    # Two ticks with the same stamp: a frame the clock can't tell apart from
    # the last reports no elapsed time.
    var t = _started(2_000_000_000)
    t._tick(2_000_000_000)
    assert_equal(t.delta(), 0.0)
    assert_equal(t.elapsed(), 0.0)


def test_restart_rebases_without_disturbing_totals() raises -> None:
    var t = _started(0)
    t._tick(16_000_000)
    t._start(10_000_000_000)
    t._tick(10_016_000_000)
    assert_almost_equal(t.delta(), 0.016)
    assert_almost_equal(t.elapsed(), 0.032)


def test_scale_multiplies_the_scaled_clock_only() raises -> None:
    var t = _started(0)
    t._tick(100_000_000, 0.5)
    assert_almost_equal(t.delta(), 0.05)
    assert_almost_equal(t.elapsed(), 0.05)
    assert_almost_equal(t.real_delta(), 0.1)
    assert_almost_equal(t.real_elapsed(), 0.1)


def test_a_new_scale_does_not_make_elapsed_jump() raises -> None:
    # Summed per step, not derived from real time: the half-speed frame
    # still counts half when the scale goes back to 1.
    var t = _started(0)
    t._tick(100_000_000, 0.5)
    t._tick(200_000_000, 1.0)
    assert_almost_equal(t.elapsed(), 0.15)
    assert_almost_equal(t.real_elapsed(), 0.2)


def test_a_zero_scale_holds_scaled_time() raises -> None:
    var t = _started(0)
    t._tick(100_000_000)
    t._tick(300_000_000, 0.0)
    assert_equal(t.delta(), 0.0)
    assert_almost_equal(t.elapsed(), 0.1)
    assert_almost_equal(t.real_delta(), 0.2)


def test_a_waited_span_is_left_out_of_scaled_time_only() raises -> None:
    # A frame 1 s after the last, 0.98 s of it spent waiting for an event:
    # the scaled clock moves by the 20 ms the loop ran, the real one by all.
    var t = _started(0)
    t._tick(1_000_000_000, 1.0, waited=980_000_000)
    assert_almost_equal(t.delta(), 0.02)
    assert_almost_equal(t.elapsed(), 0.02)
    assert_almost_equal(t.real_delta(), 1.0)
    assert_almost_equal(t.real_elapsed(), 1.0)


def test_a_waited_span_is_left_out_before_the_scale() raises -> None:
    var t = _started(0)
    t._tick(1_000_000_000, 0.5, waited=900_000_000)
    assert_almost_equal(t.delta(), 0.05)


def test_a_wait_longer_than_the_step_gives_no_scaled_time() raises -> None:
    var t = _started(0)
    t._tick(100_000_000, 1.0, waited=200_000_000)
    assert_equal(t.delta(), 0.0)
    assert_equal(t.elapsed(), 0.0)
    assert_almost_equal(t.real_delta(), 0.1)


def test_an_event_time_is_seconds_on_the_real_clock() raises -> None:
    # The same clock real_elapsed reads, from the same origin.
    var t = _started(5_000_000_000)
    t._tick(5_500_000_000)
    assert_almost_equal(t._seconds_at(5_250_000_000), 0.25)
    assert_almost_equal(t._seconds_at(5_500_000_000), t.real_elapsed())


def test_an_event_before_the_clock_started_has_a_negative_time() raises -> None:
    var t = _started(5_000_000_000)
    assert_almost_equal(t._seconds_at(4_900_000_000), -0.1)


def test_an_unstamped_event_is_at_zero() raises -> None:
    var t = _started(5_000_000_000)
    assert_equal(t._seconds_at(0), 0.0)


def test_time_writes_its_public_fields() raises -> None:
    var t = Time()
    t._start(1_000_000_000)
    t._tick(1_250_000_000)
    assert_equal(
        String(t),
        "Time(delta=0.1, elapsed=0.1, real_delta=0.25, real_elapsed=0.25)",
    )


def test_frame_count_is_zero_before_the_first_frame() raises -> None:
    assert_equal(Time().frame_count(), 0)


def test_scale_and_pause_default_to_running_at_one() raises -> None:
    var time = Time()
    assert_equal(time.scale(), 1.0)
    assert_false(time.is_paused())


def test_pausing_stops_the_scaled_clock_and_keeps_the_scale() raises -> None:
    var time = Time()
    time._start(0)
    time.set_scale(2.0)
    time.set_paused(True)
    assert_true(time.is_paused())
    time._advance(100_000_000)
    assert_equal(time.delta(), 0.0)
    time.set_paused(False)
    time._advance(200_000_000)
    assert_almost_equal(time.delta(), 0.2)


def test_advancing_after_a_wait_leaves_it_out_of_scaled_time() raises -> None:
    var time = Time()
    time._start(0)
    time.set_scale(2.0)
    time._advance(1_000_000_000, waited=900_000_000)
    assert_almost_equal(time.delta(), 0.2)
    assert_almost_equal(time.real_delta(), 1.0)


def test_pause_and_resume_switch_the_scaled_clock() raises -> None:
    var time = Time()
    time._start(0)
    time.pause()
    assert_true(time.is_paused())
    time._advance(100_000_000)
    assert_equal(time.delta(), 0.0)
    time.resume()
    assert_true(not time.is_paused())
    time._advance(150_000_000)
    assert_almost_equal(time.delta(), 0.05)


def test_frame_rate_ignores_the_scale() raises -> None:
    var time = Time()
    time._start(0)
    time.set_scale(0.5)
    for frame in range(1, 5):
        time._advance(frame * 125_000_000)
    assert_almost_equal(time.frame_rate(), 8.0)
    time.set_paused(True)
    for frame in range(1, 3):
        time._advance(500_000_000 + frame * 250_000_000)
    assert_almost_equal(time.frame_rate(), 4.0)


def test_frame_rate_is_zero_before_the_first_tick() raises -> None:
    assert_equal(Time().frame_rate(), 0.0)


def test_frame_rate_averages_frames_and_holds_between_samples() raises -> None:
    var time = Time()
    time._start(0)
    for pair in range(15):
        time._advance(pair * 33_000_000 + 16_000_000)
        time._advance((pair + 1) * 33_000_000)
    assert_almost_equal(time.frame_rate(), 62.5)

    time._advance(511_000_000)
    assert_almost_equal(time.frame_rate(), 31.0 / 0.511)

    time._advance(636_000_000)
    assert_almost_equal(time.frame_rate(), 31.0 / 0.511)
    for frame in range(2, 5):
        time._advance(511_000_000 + frame * 125_000_000)
    assert_almost_equal(time.frame_rate(), 8.0)


def test_frame_rate_counts_frames_with_the_same_timestamp() raises -> None:
    var time = Time()
    time._start(0)
    time._advance(0)
    assert_equal(time.frame_rate(), 0.0)
    time._advance(500_000_000)
    assert_almost_equal(time.frame_rate(), 4.0)


def test_max_frame_rate_reads_back_what_was_set() raises -> None:
    var time = Time()
    time.set_max_frame_rate(30)
    assert_equal(time.max_frame_rate(), 30)


def test_max_frame_rate_zero_lifts_the_cap() raises -> None:
    var time = Time()
    time.set_max_frame_rate(30)
    time.set_max_frame_rate(0)
    assert_equal(time.max_frame_rate(), 0)


def test_frame_mode_prints_by_name() raises -> None:
    assert_equal(String(FrameMode.CONTINUOUS), "FrameMode.CONTINUOUS")
    assert_equal(String(FrameMode.ON_DEMAND), "FrameMode.ON_DEMAND")
    assert_equal(String(FrameMode(7)), "FrameMode(7)")


def test_frame_mode_is_continuous_until_set() raises -> None:
    var time = Time()
    assert_equal(time.frame_mode(), FrameMode.CONTINUOUS)
    time.set_frame_mode(FrameMode.ON_DEMAND)
    assert_equal(time.frame_mode(), FrameMode.ON_DEMAND)


def test_a_continuous_run_wakes_at_once() raises -> None:
    var time = Time()
    assert_false(time._wake_time(every_frame=False))


def test_a_mode_other_than_on_demand_wakes_at_once() raises -> None:
    # An unnamed mode runs as `CONTINUOUS` does, in the wait as in keeping
    # the last image.
    var time = Time()
    time.set_frame_mode(FrameMode(7))
    assert_false(time._wake_time(every_frame=False))
    assert_false(time._keeps_last_image(drew=False, recording=False))


def test_an_idle_on_demand_run_waits_for_an_event() raises -> None:
    var time = Time()
    time.set_frame_mode(FrameMode.ON_DEMAND)
    assert_equal(time._wake_time(every_frame=False).value(), Float64.max)


def test_a_request_or_every_frame_wakes_at_once() raises -> None:
    var time = Time()
    time.set_frame_mode(FrameMode.ON_DEMAND)
    assert_false(time._wake_time(every_frame=True))
    time.request_frame()
    assert_false(time._wake_time(every_frame=False))


def test_an_on_demand_run_wakes_at_the_earliest_time_asked_for() raises -> None:
    var time = Time()
    time.set_frame_mode(FrameMode.ON_DEMAND)
    time._request_frame_at(2.0)
    time._request_frame_at(0.5)
    time._request_frame_at(1.0)
    assert_equal(time._wake_time(every_frame=False).value(), 0.5)


def test_requests_last_until_the_next_frame_starts() raises -> None:
    var time = Time()
    time.set_frame_mode(FrameMode.ON_DEMAND)
    time._start(0)
    time.request_frame()
    time._request_frame_at(0.5)
    time._advance(16_000_000)
    assert_equal(time._wake_time(every_frame=False).value(), Float64.max)


def test_a_redraw_is_needed_only_on_demand() raises -> None:
    var time = Time()
    time._redraw_needed = True
    assert_false(time.is_redraw_needed())
    time.set_frame_mode(FrameMode.ON_DEMAND)
    assert_true(time.is_redraw_needed())


def test_the_last_image_is_kept_only_for_an_empty_on_demand_frame() raises -> (
    None
):
    var time = Time()
    assert_false(time._keeps_last_image(drew=False, recording=False))
    time.set_frame_mode(FrameMode.ON_DEMAND)
    assert_true(time._keeps_last_image(drew=False, recording=False))
    assert_false(time._keeps_last_image(drew=True, recording=False))
    assert_false(time._keeps_last_image(drew=False, recording=True))
    time._redraw_needed = True
    assert_false(time._keeps_last_image(drew=False, recording=False))


def test_a_delayed_request_counts_from_the_frame() raises -> None:
    var time = Time()
    time.set_frame_mode(FrameMode.ON_DEMAND)
    time._start(0)
    time._advance(2_000_000_000)
    time.request_frame(delay=5)
    time.request_frame(delay=0.5)
    assert_equal(time._wake_time(every_frame=False).value(), 2.5)
    # A request without a delay comes before any with one.
    time.request_frame()
    assert_false(time._wake_time(every_frame=False))
    time._advance(2_100_000_000)
    assert_equal(time._wake_time(every_frame=False).value(), Float64.max)


def _count_every(
    frames: Int, step: Int, seconds: Float64, since: Float64 = 0.0
) raises -> Int:
    """How many of `frames` frames, each `step` nanoseconds, `every` is true
    in."""
    var time = _started(0)
    var count = 0
    for frame in range(1, frames + 1):
        time._tick(frame * step)
        if time.every(seconds, since=since):
            count += 1
    return count


def test_every_is_true_once_an_interval() raises -> None:
    var time = _started(0)
    assert_false(time.every(0.1))  # the start is no interval
    time._tick(60_000_000)
    assert_false(time.every(0.1))
    time._tick(120_000_000)
    assert_true(time.every(0.1))
    time._tick(180_000_000)
    assert_false(time.every(0.1))
    time._tick(240_000_000)
    assert_true(time.every(0.1))


def test_every_never_drifts_or_counts_twice() raises -> None:
    # An hour at 60 frames a second, whose steps and sums all round.
    assert_equal(_count_every(216_000, 16_666_667, 0.7), 5142)


def test_every_is_true_at_most_once_a_frame() raises -> None:
    assert_equal(_count_every(10, 50_000_000, 0.001), 10)


def test_every_counts_from_since() raises -> None:
    # 1 s in frames of 0.05 s, from 0.33 s: at 0.63 and 0.93 s.
    assert_equal(_count_every(20, 50_000_000, 0.3, since=0.33), 2)
    assert_equal(_count_every(20, 50_000_000, 0.3, since=5.0), 0)


def test_every_keeps_to_its_clock() raises -> None:
    var time = _started(0)
    time._tick(90_000_000, 0.0)
    time._tick(120_000_000, 0.0)
    assert_false(time.every(0.1))
    assert_true(time.every(0.1, clock=RunClock.REAL))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
