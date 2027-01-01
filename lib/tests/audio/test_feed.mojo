"""What a playback's feed queues, sample by sample, with no device: the tests
call the stream callback themselves, and collect what it puts."""

from std.ffi import _Global
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)

from create.audio import Envelope, Oscillator, Sound, Synth
from create.audio._feed import _Feed, _feed
from create.audio._tap import _Tap
from create.audio._voice import _Voice

comptime _RATE = 1000
comptime _Queued = _Global["test_feed_queued", _new_queued]
"""Every sample put, left and right in turn."""


def _new_queued() -> List[Float32]:
    return List[Float32]()


def _put(stream: Int, buffer: Int, length: Int32) abi("C") -> Bool:
    try:
        ref queued = _Queued.get_or_create_ptr()[]
        var samples = Pointer[Float32, MutUntrackedOrigin](
            unsafe_from_address=buffer
        )
        for i in range(Int(length) // 4):
            queued.append(samples.unsafe_offset(i).unsafe_load())
        return True
    except:
        return False


def _flush(stream: Int) abi("C") -> Bool:
    return True


def _no_mutex(mutex: Int) abi("C"):
    pass


def _tap() -> _Tap:
    return _Tap(_RATE, 0, _no_mutex, _no_mutex, _no_mutex)


def _steady(frames: Int, level: Float64 = 0.5) -> Sound:
    return Sound.from_samples(
        List[Float64](length=frames, fill=level), sample_rate=_RATE
    )


def _feed_of(
    sound: Sound,
    tap: _Tap,
    *,
    looping: Bool = False,
    gain: Float64 = 1.0,
    pan: Float64 = 0.0,
) -> _Feed:
    return _Feed(
        sound,
        None,
        looping=looping,
        put=_put,
        flush=_flush,
        tap=Int(Pointer(to=tap)),
        rate=Float64(_RATE),
        gain=gain,
        pan=pan,
    )


def _ask(
    mut feed: _Feed, mut tap: _Tap, frames: Int, queued: Int = 0
) raises -> List[Float32]:
    """What the feed queues when asked for `frames`, with `queued` frames in
    the stream already. The clock moves on by `frames`, as it would once the
    device has mixed them."""
    _Queued.get_or_create_ptr()[].clear()
    var bytes = feed.frame_bytes()
    _feed(
        Int(Pointer(to=feed)),
        0,
        Int32(frames * bytes),
        Int32((frames + queued) * bytes),
    )
    tap.frames += frames
    return _Queued.get_or_create_ptr()[].copy()


def _loud(samples: List[Float32]) -> Int:
    """How many frames sound on the left."""
    var count = 0
    for i in range(0, len(samples), 2):
        if samples[i] != 0.0:
            count += 1
    return count


def test_a_mono_sound_plays_the_same_on_both_sides() raises:
    var tap = _tap()
    var feed = _feed_of(_steady(10), tap)
    var out = _ask(feed, tap, 4)
    assert_equal(len(out), 8)
    for sample in out:
        assert_almost_equal(sample, 0.5, atol=1e-4)
    assert_false(feed.done)
    assert_equal(len(_ask(feed, tap, 100)), 12)  # the six frames left
    assert_true(feed.done)
    _ = tap^


def test_pan_turns_the_other_side_down() raises:
    var tap = _tap()
    var left = _feed_of(_steady(10), tap, pan=-1)
    var out = _ask(left, tap, 1)
    assert_almost_equal(out[0], 0.5, atol=1e-4)
    assert_almost_equal(out[1], 0.0, atol=1e-6)
    var right = _feed_of(_steady(10), tap, pan=0.5)
    out = _ask(right, tap, 1)
    assert_almost_equal(out[0], 0.5 * 0.70711, atol=1e-4)
    assert_almost_equal(out[1], 0.5, atol=1e-4)
    _ = tap^


def test_a_change_of_pan_glides() raises:
    var tap = _tap()
    var feed = _feed_of(_steady(1000), tap)
    _ = _ask(feed, tap, 10)
    feed.set_pan(1)
    var out = _ask(feed, tap, 100)
    assert_true(out[0] > 0.3 and out[0] < 0.5, String(out[0]))
    assert_almost_equal(out[198], 0.0, atol=1e-4)
    assert_almost_equal(out[199], 0.5, atol=1e-4)
    _ = tap^


def test_a_fade_moves_the_volume_in_a_straight_line() raises:
    var tap = _tap()
    var feed = _feed_of(_steady(1000), tap, gain=0)
    feed.fade_to(1.0, 0.1)  # 100 frames
    var out = _ask(feed, tap, 150)
    assert_almost_equal(out[2 * 49], 0.25, atol=1e-3)
    assert_almost_equal(out[2 * 99], 0.5, atol=1e-3)
    assert_almost_equal(out[2 * 149], 0.5, atol=1e-3)
    _ = tap^


def test_a_fade_lasts_as_long_when_the_speed_changes() raises:
    var tap = _tap()
    var feed = _feed_of(_steady(1000), tap, gain=0)
    feed.fade_to(1.0, 0.1)
    _ = _ask(feed, tap, 50)
    feed.set_rate(2.0 * Float64(_RATE))  # the 50 frames left become 100
    var out = _ask(feed, tap, 120)
    assert_almost_equal(out[2 * 49], 0.375, atol=1e-3)
    assert_almost_equal(out[2 * 99], 0.5, atol=1e-3)
    _ = tap^


def test_a_fade_out_ends_a_loop() raises:
    var tap = _tap()
    var feed = _feed_of(_steady(7), tap, looping=True)
    _ = _ask(feed, tap, 20)
    assert_false(feed.done)
    feed.fade_out(0.05)
    var out = _ask(feed, tap, 200)
    assert_equal(len(out), 100)
    assert_almost_equal(out[2 * 24], 0.25, atol=1e-3)
    assert_almost_equal(out[2 * 49], 0.0, atol=1e-6)
    assert_true(feed.done)
    _ = tap^


def test_a_scheduled_sound_starts_and_ends_on_its_samples() raises:
    var tap = _tap()
    var feed = _feed_of(_steady(7), tap, looping=True)
    feed.start = 0.03
    feed.release_at = 0.08
    assert_true(feed.is_waiting())
    assert_equal(_loud(_ask(feed, tap, 20)), 0)
    assert_true(feed.is_waiting())
    var out = _ask(feed, tap, 20)
    assert_equal(_loud(out), 10)
    assert_equal(out[2 * 9], 0.0)
    assert_true(out[2 * 10] != 0.0)
    assert_false(feed.is_waiting())
    assert_equal(_loud(_ask(feed, tap, 100)), 40)  # frames 40 to 80
    assert_true(feed.done)
    _ = tap^


def test_a_release_counts_what_the_stream_holds_already() raises:
    var tap = _tap()
    var feed = _feed_of(_steady(1000), tap)
    feed.release_at = 0.05
    # Ten frames are queued ahead of the next, so 40 are left to queue.
    assert_equal(_loud(_ask(feed, tap, 100, queued=10)), 40)
    assert_true(feed.done)
    _ = tap^


def test_a_held_synth_plays_what_synthesize_renders() raises:
    var synth = Synth(
        Oscillator.triangle(50),
        envelope=Envelope(attack=0.01, decay=0.02, sustain=0.5, release=0.03),
    )
    var sound = Sound._synthesize(synth, 0.1, _RATE)
    var tap = _tap()
    var feed = _Feed(
        Sound.from_samples([]),
        _Voice(synth, _RATE),
        looping=False,
        put=_put,
        flush=_flush,
        tap=Int(Pointer(to=tap)),
        rate=Float64(_RATE),
        gain=1.0,
        pan=0.0,
    )
    feed.held = feed.frames(0.1)
    var out = List[Float32]()
    while not feed.done:
        # An odd length, so the release falls inside a request.
        out.extend(_ask(feed, tap, 37))
    assert_true(len(out) // 2 >= sound.frame_count())
    for frame in range(sound.frame_count()):
        assert_almost_equal(
            Float64(out[2 * frame]), sound.sample(frame), atol=1e-4
        )
    _ = tap^


def test_position_follows_what_has_left_the_stream() raises:
    var tap = _tap()
    var feed = _feed_of(_steady(100), tap)
    _ = _ask(feed, tap, 30)
    assert_equal(feed.position(queued=0), 30)
    assert_equal(feed.position(queued=10), 20)
    assert_equal(feed.position(queued=50), 0)
    assert_true(feed.move_to(90))
    assert_equal(feed.position(queued=0), 90)
    _ = _ask(feed, tap, 30)
    assert_equal(feed.position(queued=0), 100)
    assert_true(feed.done)
    # Its last samples are still to play, so it can go back.
    assert_true(feed.move_to(0))
    assert_false(feed.done)
    _ = tap^


def test_a_loop_s_position_goes_round() raises:
    var tap = _tap()
    var feed = _feed_of(_steady(100), tap, looping=True)
    _ = _ask(feed, tap, 250)
    assert_equal(feed.position(queued=0), 50)
    assert_equal(feed.position(queued=60), 90)
    assert_true(feed.move_to(100))  # its end is its start
    assert_equal(feed.position(queued=0), 0)
    _ = tap^


def test_a_sound_told_to_end_does_not_start_again() raises:
    var tap = _tap()
    var feed = _feed_of(_steady(100), tap)
    feed.fade_out(0.01)
    _ = _ask(feed, tap, 50)
    assert_true(feed.done)
    assert_false(feed.move_to(0))
    assert_true(feed.done)
    _ = tap^


def test_moving_past_the_end_ends_a_one_shot() raises:
    var tap = _tap()
    var feed = _feed_of(_steady(100), tap)
    assert_true(feed.move_to(100))
    assert_equal(len(_ask(feed, tap, 10)), 0)
    assert_true(feed.done)
    _ = tap^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
