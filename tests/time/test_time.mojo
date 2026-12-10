from std.testing import TestSuite, assert_equal, assert_almost_equal
from create.time.time import Time


def _started(now: Int) raises -> Time:
    var t = Time()
    t._start(now)
    return t^


def test_fresh_time_is_zeroed() raises -> None:
    var t = Time()
    assert_equal(t.delta, 0.0)
    assert_equal(t.elapsed, 0.0)
    assert_equal(t.real_delta, 0.0)
    assert_equal(t.real_elapsed, 0.0)


def test_first_tick_measures_from_the_seed_not_the_epoch() raises -> None:
    # The regression this struct exists to prevent: the window clock counts
    # from process start, so an unseeded Time would report 900_016 ms here.
    var t = _started(900_000_000_000)
    t._tick(900_016_000_000)
    assert_almost_equal(t.delta, 0.016)


def test_delta_is_nanoseconds_in_seconds() raises -> None:
    var t = _started(0)
    t._tick(250_000_000)
    assert_almost_equal(t.delta, 0.25)


def test_delta_spans_only_the_last_frame() raises -> None:
    var t = _started(1_000_000_000)
    t._tick(1_016_000_000)
    t._tick(1_048_000_000)
    assert_almost_equal(t.delta, 0.032)


def test_elapsed_accumulates_across_frames() raises -> None:
    var t = _started(1_000_000_000)
    t._tick(1_016_000_000)
    t._tick(1_048_000_000)
    t._tick(1_064_000_000)
    assert_almost_equal(t.elapsed, 0.064)


def test_elapsed_tracks_total_span_since_the_seed() raises -> None:
    # Summing deltas and differencing the endpoints must agree, so a sketch
    # can use `elapsed` in place of its own accumulator without drifting.
    var t = _started(5_000_000_000)
    t._tick(5_010_000_000)
    t._tick(5_037_000_000)
    t._tick(5_100_000_000)
    assert_almost_equal(t.elapsed, 0.100)


def test_delta_keeps_fractions_of_a_millisecond() raises -> None:
    # A 144 Hz frame lasts 6.944 ms, which a millisecond clock would round
    # to 6 or 7: a jitter in everything moved by delta.
    var t = _started(0)
    t._tick(6_944_444)
    assert_almost_equal(t.delta, 0.006944444, atol=1e-12)
    t._tick(13_888_889)
    assert_almost_equal(t.delta, 0.006944445, atol=1e-12)
    assert_almost_equal(t.real_elapsed, 0.013888889, atol=1e-12)


def test_zero_length_frame_is_harmless() raises -> None:
    # Two ticks with the same stamp: a frame the clock can't tell apart from
    # the last reports no elapsed time.
    var t = _started(2_000_000_000)
    t._tick(2_000_000_000)
    assert_equal(t.delta, 0.0)
    assert_equal(t.elapsed, 0.0)


def test_restart_rebases_without_disturbing_totals() raises -> None:
    var t = _started(0)
    t._tick(16_000_000)
    t._start(10_000_000_000)
    t._tick(10_016_000_000)
    assert_almost_equal(t.delta, 0.016)
    assert_almost_equal(t.elapsed, 0.032)


def test_scale_multiplies_the_scaled_clock_only() raises -> None:
    var t = _started(0)
    t._tick(100_000_000, 0.5)
    assert_almost_equal(t.delta, 0.05)
    assert_almost_equal(t.elapsed, 0.05)
    assert_almost_equal(t.real_delta, 0.1)
    assert_almost_equal(t.real_elapsed, 0.1)


def test_a_new_scale_does_not_make_elapsed_jump() raises -> None:
    # Summed per step, not derived from real time: the half-speed second
    # stays half a second when the scale goes back to 1.
    var t = _started(0)
    t._tick(1_000_000_000, 0.5)
    t._tick(2_000_000_000, 1.0)
    assert_almost_equal(t.elapsed, 1.5)
    assert_almost_equal(t.real_elapsed, 2.0)


def test_a_zero_scale_holds_scaled_time() raises -> None:
    var t = _started(0)
    t._tick(100_000_000)
    t._tick(300_000_000, 0.0)
    assert_equal(t.delta, 0.0)
    assert_almost_equal(t.elapsed, 0.1)
    assert_almost_equal(t.real_delta, 0.2)


def test_a_waited_span_is_left_out_of_scaled_time_only() raises -> None:
    # A frame 1 s after the last, 0.98 s of it spent waiting for an event:
    # the scaled clock moves by the 20 ms the loop ran, the real one by all.
    var t = _started(0)
    t._tick(1_000_000_000, 1.0, waited=980_000_000)
    assert_almost_equal(t.delta, 0.02)
    assert_almost_equal(t.elapsed, 0.02)
    assert_almost_equal(t.real_delta, 1.0)
    assert_almost_equal(t.real_elapsed, 1.0)


def test_a_waited_span_is_left_out_before_the_scale() raises -> None:
    var t = _started(0)
    t._tick(1_000_000_000, 0.5, waited=900_000_000)
    assert_almost_equal(t.delta, 0.05)


def test_a_wait_longer_than_the_step_gives_no_scaled_time() raises -> None:
    var t = _started(0)
    t._tick(100_000_000, 1.0, waited=200_000_000)
    assert_equal(t.delta, 0.0)
    assert_equal(t.elapsed, 0.0)
    assert_almost_equal(t.real_delta, 0.1)


def test_an_event_time_is_seconds_on_the_real_clock() raises -> None:
    # The same clock real_elapsed reads, from the same origin.
    var t = _started(5_000_000_000)
    t._tick(5_500_000_000)
    assert_almost_equal(t._seconds_at(5_250_000_000), 0.25)
    assert_almost_equal(t._seconds_at(5_500_000_000), t.real_elapsed)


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
        "Time(delta=0.25, elapsed=0.25, real_delta=0.25, real_elapsed=0.25)",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
