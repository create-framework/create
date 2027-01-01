# Requires SDL_AUDIO_DRIVER=dummy (set globally by the `test` pixi task) so
# this runs without real audio hardware.

from std.ffi import _Global
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_true,
    assert_false,
)
from std.time import sleep
from create._library import load_library
from create.audio import (
    Audio,
    Microphone,
    Oscillator,
    Playback,
    Sound,
    SoundMeter,
)
from create.audio._sdl_audio import SDL_INIT_AUDIO
from create.audio._tap import _Tap, _postmix


def _tone() raises -> Sound:
    """Half a second: long enough not to end while a test checks it."""
    return Sound.from_samples(List[Float64](length=22050, fill=0.0))


def _blip() raises -> Sound:
    """256 samples, under 6 ms: for a test that waits for a playback to end, or
    a loop shorter than a frame."""
    return Sound.from_samples(List[Float64](length=256, fill=0.0))


def test_play_returns_valid_id() raises -> None:
    var audio = Audio()
    var id = audio.play(_tone())
    assert_true(audio.is_playing(id))


def test_stop_invalidates_id() raises -> None:
    var audio = Audio()
    var id = audio.play(_tone())
    audio.stop(id)
    assert_false(audio.is_playing(id))


def test_stop_all() raises -> None:
    var audio = Audio()
    var a = audio.play(_tone())
    var b = audio.play(_tone())
    audio.stop_all()
    assert_false(audio.is_playing(a))
    assert_false(audio.is_playing(b))


def test_pause_all_holds_every_playback_and_resume_all_continues_them() raises -> (
    None
):
    var audio = Audio()
    var one_shot = audio.play(_tone())
    var looping = audio.loop(_tone())
    var held = audio.loop(_tone())
    audio.pause(held)
    audio.pause_all()
    assert_true(audio.is_paused(one_shot))
    assert_true(audio.is_paused(looping))
    assert_true(audio.is_paused(held))
    var menu = audio.play(_tone())
    assert_true(audio.is_playing(menu))
    audio.resume_all()
    assert_true(audio.is_playing(one_shot))
    assert_true(audio.is_playing(looping))
    assert_true(audio.is_playing(held))


def test_pause_resume() raises -> None:
    var audio = Audio()
    var id = audio.play(_tone())
    audio.pause(id)
    assert_false(audio.is_playing(id))
    audio.resume(id)
    assert_true(audio.is_playing(id))


def test_is_paused_tells_a_paused_playback_from_a_stale_one() raises -> None:
    var audio = Audio()
    var playback = audio.loop(_tone())
    assert_false(audio.is_paused(playback))
    audio.pause(playback)
    assert_true(audio.is_paused(playback))
    assert_false(audio.is_playing(playback))
    audio.resume(playback)
    assert_false(audio.is_paused(playback))
    audio.pause(playback)
    audio.stop(playback)
    assert_false(audio.is_paused(playback))
    assert_false(audio.is_playing(playback))
    assert_false(audio.is_paused(Playback.NONE))


def test_stale_id_after_slot_recycle() raises -> None:
    var audio = Audio()
    var first = audio.play(_tone())
    audio.stop(first)
    var second = audio.play(_tone())
    # first's slot was recycled into second; the stale id must not alias it.
    assert_false(audio.is_playing(first))
    assert_true(audio.is_playing(second))


def test_pausing_one_playback_leaves_the_others_playing() raises -> None:
    # Every playback shares one device, so a pause must hold only its own stream.
    var audio = Audio()
    var held = audio.loop(_tone())
    var other = audio.loop(_tone())
    audio.pause(held)
    assert_false(audio.is_playing(held))
    assert_true(audio.is_playing(other))


def test_pause_twice_then_resume() raises -> None:
    var audio = Audio()
    var id = audio.loop(_tone())
    audio.pause(id)
    audio.pause(id)
    audio.resume(id)
    audio.resume(id)
    assert_true(audio.is_playing(id))


def test_play_loop_returns_valid_id() raises -> None:
    var audio = Audio()
    var id = audio.loop(_tone())
    assert_true(audio.is_playing(id))


def _fed(audio: Audio, playback: Playback) raises -> Int:
    """Frames a looping playback's callback has queued, read under the stream's
    lock, since the callback writes it on SDL's audio thread."""
    ref slot = audio._slots[Audio._decode(playback._id)[0]]
    audio._sdl.lock(slot.stream)
    var fed = slot.feed.value()[].fed
    audio._sdl.unlock(slot.stream)
    return fed


comptime _FRAMES_PER_SECOND = 44100
"""The rate of `_tone` and `_blip`."""


def _wait_until_fed(
    audio: Audio, playback: Playback, frames: Int
) raises -> Bool:
    """Poll for a looping playback's callback to have queued `frames`, for up
    to three seconds. The dummy driver plays in real time, so the wait is as
    long as the sound, and longer on a busy machine."""
    for _ in range(300):
        if _fed(audio, playback) >= frames:
            return True
        sleep(0.01)
    return False


def test_a_short_loop_keeps_sounding() raises -> None:
    # Under 6 ms of sound, and nothing done each frame: the device asks for
    # more on its own thread, until a fifth of a second has been queued.
    var audio = Audio()
    var playback = audio.loop(_blip())
    assert_true(_wait_until_fed(audio, playback, _FRAMES_PER_SECOND // 5))
    assert_true(audio.is_playing(playback))


def test_a_faster_loop_is_fed_faster() raises -> None:
    # Played side by side, a loop at four times the speed is fed four times
    # the samples. Half of that is asked for, since each is fed in chunks, at
    # moments of its own.
    var audio = Audio()
    var normal = audio.loop(_blip())
    var fast = audio.loop(_blip(), speed=4.0)
    assert_true(_wait_until_fed(audio, normal, _FRAMES_PER_SECOND // 5))
    var normal_fed = _fed(audio, normal)
    var fast_fed = _fed(audio, fast)
    assert_true(
        fast_fed >= 2 * normal_fed,
        String("fed ", fast_fed, " frames at 4x, ", normal_fed, " at 1x"),
    )


def test_a_long_loop_is_fed_as_asked_not_whole() raises -> None:
    # Ten seconds of sound: not queued whole at the start.
    var audio = Audio()
    var playback = audio.loop(
        Sound.from_samples(List[Float64](length=441000, fill=0.0))
    )
    sleep(0.1)
    assert_true(_fed(audio, playback) < 10 * _FRAMES_PER_SECOND)


def test_a_paused_loop_is_not_fed() raises -> None:
    var audio = Audio()
    var playback = audio.loop(_blip())
    audio.pause(playback)
    var fed = _fed(audio, playback)
    sleep(0.2)
    assert_true(_fed(audio, playback) - fed < _FRAMES_PER_SECOND // 20)


def test_stop_releases_looping_playback() raises -> None:
    var audio = Audio()
    var id = audio.loop(_tone())
    audio.stop(id)
    assert_false(audio.is_playing(id))


def test_stop_all_releases_looping_and_one_shot_together() raises -> None:
    var audio = Audio()
    var one_shot = audio.play(_tone())
    var looping = audio.loop(_tone())
    audio.stop_all()
    assert_false(audio.is_playing(one_shot))
    assert_false(audio.is_playing(looping))


def test_looping_playback_shares_sound_via_refcount() raises -> None:
    var audio = Audio()
    var sound = _tone()
    assert_equal(sound._samples.count(), 1)
    var id = audio.loop(sound)
    # `loop` copies the sound into the playback's feed, sharing its samples.
    assert_equal(sound._samples.count(), 2)
    audio.stop(id)
    assert_equal(sound._samples.count(), 1)


def test_playback_none_is_never_valid() raises -> None:
    var audio = Audio()
    assert_false(audio.is_playing(Playback.NONE))
    audio.stop(Playback.NONE)
    audio.pause(Playback.NONE)
    audio.resume(Playback.NONE)
    audio.set_volume(Playback.NONE, 1.0)
    var id = audio.play(_tone())
    assert_false(audio.is_playing(Playback.NONE))
    assert_true(audio.is_playing(id))


def test_a_negative_id_is_invalid() raises -> None:
    var audio = Audio()
    var id = audio.play(_tone())
    assert_false(audio.is_playing(Playback(_id=-1)))
    audio.stop(Playback(_id=-1))
    assert_true(audio.is_playing(id))


def test_out_of_range_id_is_invalid() raises -> None:
    var audio = Audio()
    var id = audio.play(_tone())
    var out_of_range = Playback(_id=(1 << 32) | 9999)  # past the end of _slots
    assert_false(audio.is_playing(out_of_range))
    audio.stop(out_of_range)
    audio.pause(out_of_range)
    audio.resume(out_of_range)
    audio.set_volume(out_of_range, 1.0)
    assert_true(audio.is_playing(id))


def _wait_until_stale(audio: Audio, playback: Playback) raises -> Bool:
    """Poll for a one-shot to play out: under the dummy driver a 256-sample
    buffer drains in real time, so only waiting can show it."""
    for _ in range(200):
        if not audio.is_playing(playback):
            return True
        sleep(0.01)
    return False


def test_a_finished_one_shot_is_stale() raises -> None:
    var audio = Audio()
    var one_shot = audio.play(_blip())
    var looping = audio.loop(_blip())
    assert_true(_wait_until_stale(audio, one_shot))
    assert_true(audio.is_playing(looping))


def test_a_one_shot_is_fed_as_asked_and_plays_to_its_end() raises -> None:
    # Half a second is more than the device's first request, so the callback
    # feeds it over several calls before it ends.
    var audio = Audio()
    var one_shot = audio.play(_tone())
    sleep(0.1)
    assert_true(audio.is_playing(one_shot))
    assert_true(_fed(audio, one_shot) < _FRAMES_PER_SECOND // 2)
    assert_true(_wait_until_stale(audio, one_shot))


def test_the_audio_clock_runs_in_real_time() raises -> None:
    var audio = Audio()
    var start = audio.time()
    assert_true(start >= 0.0 and start < 0.5)
    sleep(0.3)
    var elapsed = audio.time() - start
    assert_true(elapsed > 0.15 and elapsed < 0.6, String(elapsed))


def _offset(audio: Audio, playback: Playback) raises -> Int:
    """Frames of the sound a playback has queued, read under the stream's
    lock."""
    ref slot = audio._slots[Audio._decode(playback._id)[0]]
    audio._sdl.lock(slot.stream)
    var offset = slot.feed.value()[].offset
    audio._sdl.unlock(slot.stream)
    return offset


def _wait_until_started(audio: Audio, playback: Playback) raises -> Bool:
    for _ in range(300):
        if not audio.is_waiting(playback):
            return True
        sleep(0.01)
    return False


def test_a_playback_scheduled_on_the_clock_waits_for_its_time() raises -> None:
    var audio = Audio()
    var later = audio.loop(_tone(), at=audio.time() + 0.4)
    var now = audio.loop(_tone(), at=audio.time() - 1)
    sleep(0.15)
    assert_false(audio.is_playing(later))
    assert_true(audio.is_waiting(later))
    assert_equal(audio.position(later), 0.0)
    assert_equal(_offset(audio, later), 0)
    assert_true(_offset(audio, now) > 0)
    assert_false(audio.is_waiting(now))
    audio.pause(later)
    assert_false(audio.is_waiting(later))
    assert_true(audio.is_paused(later))
    audio.resume(later)
    assert_true(_wait_until_started(audio, later))
    assert_true(audio.is_playing(later))
    assert_true(_offset(audio, later) > 0)


def test_a_scheduled_playback_keeps_its_time_when_its_speed_changes() raises -> (
    None
):
    var audio = Audio()
    var later = audio.loop(_tone(), at=audio.time() + 0.4)
    # Twice as fast, its input is used up twice as fast, so it waits for
    # twice as much of it.
    audio.set_speed(later, 2.0)
    sleep(0.25)
    assert_equal(_offset(audio, later), 0)
    sleep(0.4)
    assert_true(_offset(audio, later) > 0)


def test_the_audio_clock_follows_the_rate_the_device_mixes_at() raises -> None:
    var audio = Audio()
    var tap = _Tap(
        48000,
        audio._sdl.create_mutex(),
        audio._sdl.mutex_function("SDL_LockMutex"),
        audio._sdl.mutex_function("SDL_UnlockMutex"),
        audio._sdl.mutex_function("SDL_DestroyMutex"),
    )
    # An `SDL_AudioSpec`: the format, the channels, and the sample rate.
    var spec: List[Int32] = [0, 1, 44100]
    var buffer = List[Float32](length=44100, fill=0.0)
    _postmix(
        Int(Pointer(to=tap)),
        Int(spec.unsafe_ptr()),
        Int(buffer.unsafe_ptr()),
        Int32(44100 * 4),
    )
    assert_almost_equal(tap.seconds(), 1.0)
    spec[2] = 48000
    _postmix(
        Int(Pointer(to=tap)),
        Int(spec.unsafe_ptr()),
        Int(buffer.unsafe_ptr()),
        Int32(24000 * 4),
    )
    assert_almost_equal(tap.seconds(), 1.5)
    assert_equal(tap.rate, 48000)
    # `_postmix` reads them by address, so they must outlive its calls.
    _ = spec^
    _ = buffer^


def test_a_one_shot_scheduled_on_the_clock_is_not_stale_while_it_waits() raises -> (
    None
):
    var audio = Audio()
    var later = audio.play(_blip(), at=audio.time() + 0.3)
    sleep(0.15)
    assert_true(audio.is_waiting(later))
    assert_true(_wait_until_started(audio, later))
    assert_true(_wait_until_stale(audio, later))


def _wait_for_level(mut audio: Audio, above: Float64) raises -> Bool:
    for _ in range(100):
        if audio.level() > above:
            return True
        sleep(0.01)
    return False


def test_the_level_of_nothing_playing_is_zero() raises -> None:
    var audio = Audio()
    sleep(0.1)
    assert_equal(audio.level(), 0.0)
    for band in audio.spectrum(16):
        assert_equal(band, 0.0)


def test_a_loud_tone_raises_the_level_and_peaks_in_its_band() raises -> None:
    var audio = Audio()
    audio.set_smoothing(0)
    var tone = audio.play(Oscillator.sine(1000), volume=0.8)
    assert_true(_wait_for_level(audio, 0.3))
    var bands = audio.spectrum(bands=32)
    assert_equal(len(bands), 32)
    var peak = 0
    for i in range(len(bands)):
        assert_true(bands[i] >= 0.0 and bands[i] <= 1.0)
        if bands[i] > bands[peak]:
            peak = i
    # 1 kHz, in 32 bands from 20 Hz to 20 kHz, falls in band 18.
    assert_true(peak >= 17 and peak <= 19, String(peak))
    audio.stop(tone)


def test_each_playback_is_measured_alone() raises -> None:
    var audio = Audio()
    audio.set_smoothing(0)
    var silent = audio.loop(_tone())
    var loud = audio.play(Oscillator.sine(440), volume=0.9)
    var heard = False
    for _ in range(100):
        if audio.level(loud) > 0.3:
            heard = True
            break
        sleep(0.01)
    assert_true(heard)
    assert_equal(audio.level(silent), 0.0)
    assert_equal(len(audio.spectrum(loud, bands=8)), 8)
    # Its own volume scales what it measures.
    audio.set_volume(loud, 0.0)
    assert_equal(audio.level(loud), 0.0)
    audio.stop(loud)
    assert_equal(audio.level(loud), 0.0)
    for band in audio.spectrum(loud, bands=4):
        assert_equal(band, 0.0)


def test_a_paused_playback_measures_as_silent() raises -> None:
    var audio = Audio()
    var tone = audio.play(Oscillator.sine(440))
    var heard = False
    for _ in range(100):
        if audio.level(tone) > 0.3:
            heard = True
            break
        sleep(0.01)
    assert_true(heard)
    audio.pause(tone)
    assert_equal(audio.level(tone), 0.0)
    var bands = audio.spectrum(tone, bands=4)
    assert_equal(len(bands), 4)
    for band in bands:
        assert_equal(band, 0.0)
    audio.resume(tone)
    assert_true(audio.level(tone) > 0.3)


comptime _FreedOpen = _Global["test_audio_freed_open", _new_freed_open]
"""Whether SDL's audio was still running when a tap was freed; -1 before one
is."""


def _new_freed_open() -> Int:
    return -1


def _note_tap_freed(mutex: Int) abi("C"):
    """Stands in for a tap's `SDL_DestroyMutex`: notes whether audio is still
    running."""
    try:
        var running = load_library("libSDL3", 0).call["SDL_WasInit", UInt32](
            SDL_INIT_AUDIO
        )
        _FreedOpen.get_or_create_ptr()[] = 1 if running != 0 else 0
    except:
        pass


def test_the_tap_outlives_the_device() raises -> None:
    # The device's callback writes into the tap until the device is closed.
    var audio = Audio()
    audio._tap[].destroy = _note_tap_freed
    _ = audio^
    assert_equal(_FreedOpen.get_or_create_ptr()[], 0)


def test_a_playback_is_measured_at_the_speed_it_plays() raises -> None:
    var audio = Audio()
    audio.set_smoothing(0)
    var tone = audio.loop(Sound.synthesize(Oscillator.sine(1000), hold=1.0))
    # Twice as fast, it sounds an octave higher, at 2 kHz.
    audio.set_speed(tone, 2.0)
    var heard = False
    for _ in range(100):
        if audio.level(tone) > 0.3:
            heard = True
            break
        sleep(0.01)
    assert_true(heard)
    var bands = audio.spectrum(tone, bands=32)
    var peak = 0
    for i in range(len(bands)):
        if bands[i] > bands[peak]:
            peak = i
    # 2 kHz, in 32 bands from 20 Hz to 20 kHz, falls in band 21.
    assert_true(peak >= 20 and peak <= 22, String(peak))
    audio.stop(tone)


def test_smoothing_reads_back() raises -> None:
    var audio = Audio()
    assert_equal(audio.smoothing(), 0.05)
    audio.set_smoothing(0.2)
    assert_equal(audio.smoothing(), 0.2)


def test_play_reuses_a_finished_playback_slot() raises -> None:
    var audio = Audio()
    var first = audio.play(_blip())
    assert_true(_wait_until_stale(audio, first))
    var second = audio.play(_blip())
    assert_equal(len(audio._slots), 1)
    assert_true(second != first)


def test_a_paused_one_shot_is_never_freed() raises -> None:
    var audio = Audio()
    var playback = audio.play(_tone())
    audio.pause(playback)
    sleep(0.1)
    _ = audio.play(_tone())  # frees every slot whose playback has ended
    assert_true(audio.is_paused(playback))
    audio.resume(playback)
    assert_true(audio.is_playing(playback))


def test_many_concurrent_playbacks() raises -> None:
    var audio = Audio()
    var ids = List[Playback]()
    for _ in range(16):
        ids.append(audio.play(_tone()))

    for i in range(16):
        assert_true(audio.is_playing(ids[i]))
    for i in range(16):
        for j in range(i + 1, 16):
            assert_true(ids[i] != ids[j])

    for i in range(0, 16, 2):
        audio.stop(ids[i])
    for i in range(16):
        if i % 2 == 0:
            assert_false(audio.is_playing(ids[i]))
        else:
            assert_true(audio.is_playing(ids[i]))

    var more = List[Playback]()
    for _ in range(8):
        more.append(audio.play(_tone()))
    for i in range(8):
        for j in range(0, 16, 2):
            assert_true(more[i] != ids[j])


def test_playback_volume_does_not_disturb_is_playing() raises -> None:
    var audio = Audio()
    var id = audio.play(_tone())
    audio.set_volume(id, 0.3)
    assert_true(audio.is_playing(id))


def test_playback_volume_on_stale_id_is_a_no_op() raises -> None:
    var audio = Audio()
    var first = audio.play(_tone())
    audio.stop(first)
    var second = audio.play(_tone())
    audio.set_volume(first, 0.5)
    assert_false(audio.is_playing(first))
    assert_true(audio.is_playing(second))


def _gain(audio: Audio, playback: Playback) raises -> Float32:
    """What the playback's samples are multiplied by: its own volume, by its
    feed, and then the overall one, by its stream."""
    ref slot = audio._slots[Audio._decode(playback._id)[0]]
    audio._sdl.lock(slot.stream)
    var own = slot.feed.value()[].gain
    audio._sdl.unlock(slot.stream)
    return audio._sdl.gain(slot.stream) * Float32(own)


def test_playback_volume_reads_back() raises -> None:
    var audio = Audio()
    var playback = audio.play(_tone())
    assert_equal(audio.volume(playback), 1.0)
    audio.set_volume(playback, 0.4)
    assert_equal(audio.volume(playback), 0.4)
    audio.stop(playback)
    assert_equal(audio.volume(playback), 0.0)


def test_play_and_loop_start_at_the_volume_given() raises -> None:
    var audio = Audio()
    audio.set_volume(0.5)
    var one_shot = audio.play(_tone(), volume=0.4)
    var looping = audio.loop(_tone(), volume=0.6)
    assert_equal(audio.volume(one_shot), 0.4)
    assert_equal(audio.volume(looping), 0.6)
    assert_equal(_gain(audio, one_shot), Float32(0.2))
    assert_equal(_gain(audio, looping), Float32(0.3))


def test_a_negative_volume_is_silent_not_an_error() raises -> None:
    var audio = Audio()
    audio.set_volume(-0.5)
    assert_equal(audio.volume(), 0.0)
    audio.set_volume(1.0)
    var playback = audio.play(_tone(), volume=-1.0)
    assert_equal(audio.volume(playback), 0.0)
    audio.set_volume(playback, -2.0)
    assert_equal(audio.volume(playback), 0.0)
    assert_equal(_gain(audio, playback), Float32(0.0))


def test_a_volume_above_one_amplifies() raises -> None:
    var audio = Audio()
    var playback = audio.play(_tone(), volume=2.0)
    assert_equal(_gain(audio, playback), Float32(2.0))


def _ratio(audio: Audio, playback: Playback) raises -> Float32:
    return audio._sdl.frequency_ratio(
        audio._slots[Audio._decode(playback._id)[0]].stream
    )


def test_speed_reads_back_and_reaches_the_stream() raises -> None:
    var audio = Audio()
    var playback = audio.loop(_tone())
    assert_equal(audio.speed(playback), 1.0)
    audio.set_speed(playback, 2.0)
    assert_equal(audio.speed(playback), 2.0)
    assert_equal(_ratio(audio, playback), Float32(2.0))
    audio.stop(playback)
    assert_equal(audio.speed(playback), 0.0)
    audio.set_speed(playback, 3.0)


def test_play_starts_at_the_speed_given() raises -> None:
    var audio = Audio()
    var slow = audio.play(_tone(), speed=0.5)
    var slowest = audio.loop(_tone(), speed=0.01)
    var fastest = audio.loop(_tone(), speed=100)
    assert_equal(_ratio(audio, slow), Float32(0.5))
    assert_equal(audio.speed(slowest), 0.01)
    assert_equal(audio.speed(fastest), 100.0)


def test_position_moves_on_and_can_be_set() raises -> None:
    var audio = Audio()
    var long = Sound.from_samples(List[Float64](length=441000, fill=0.0))
    var playback = audio.play(long)
    assert_true(_wait_until_fed(audio, playback, 4410))
    var heard = audio.position(playback)
    assert_true(heard > 0.0 and heard < 5.0, String(heard))
    audio.pause(playback)
    audio.set_position(playback, 6)
    assert_equal(audio.position(playback), 6.0)
    assert_true(audio.is_paused(playback))
    audio.set_position(playback, -1)
    assert_equal(audio.position(playback), 0.0)
    audio.set_position(playback, 100)
    audio.resume(playback)
    assert_true(_wait_until_stale(audio, playback))
    assert_equal(audio.position(playback), 0.0)
    audio.set_position(playback, 1)


def test_moving_a_waiting_playback_leaves_it_waiting() raises -> None:
    var audio = Audio()
    var later = audio.loop(_tone(), at=audio.time() + 60)
    audio.set_position(later, 0.25)
    assert_true(audio.is_waiting(later))
    assert_equal(audio.position(later), 0.25)


def test_pan_reads_back_and_stays_in_range() raises -> None:
    var audio = Audio()
    var playback = audio.loop(_tone(), pan=-0.5)
    assert_equal(audio.pan(playback), -0.5)
    audio.set_pan(playback, 3)
    assert_equal(audio.pan(playback), 1.0)
    audio.stop(playback)
    assert_equal(audio.pan(playback), 0.0)
    audio.set_pan(playback, 1)


def _wait_for_gain(
    audio: Audio, playback: Playback, gain: Float32
) raises -> Bool:
    for _ in range(300):
        if _gain(audio, playback) == gain:
            return True
        sleep(0.01)
    return False


def test_a_fade_moves_the_volume_over_time() raises -> None:
    var audio = Audio()
    var playback = audio.loop(_tone(), volume=0.5, fade=30)
    assert_equal(audio.volume(playback), 0.5)
    assert_true(_gain(audio, playback) < 0.25)
    audio.set_volume(playback, 1, fade=0.05)
    assert_equal(audio.volume(playback), 1.0)
    assert_true(_wait_for_gain(audio, playback, 1.0))


def test_stop_with_a_fade_ends_a_loop_once_it_is_silent() raises -> None:
    var audio = Audio()
    var playback = audio.loop(_tone())
    audio.stop(playback, fade=0.2)
    assert_true(audio.is_playing(playback))
    assert_true(_wait_until_stale(audio, playback))
    # One that isn't sounding has nothing to fade.
    var waiting = audio.loop(_tone(), at=audio.time() + 60)
    audio.stop(waiting, fade=30)
    assert_false(audio.is_waiting(waiting))
    var paused = audio.loop(_tone())
    audio.pause(paused)
    audio.stop(paused, fade=30)
    assert_false(audio.is_paused(paused))


def test_a_sound_released_at_a_time_ends_then() raises -> None:
    var audio = Audio()
    var playback = audio.loop(_tone())
    audio.release(playback, at=audio.time() + 0.2)
    assert_true(audio.is_playing(playback))
    assert_true(_wait_until_stale(audio, playback))


def test_audio_is_connected_to_the_driver_asked_for() raises -> None:
    assert_true(Audio().is_connected())


def _meter_level[M: SoundMeter](mut meter: M) -> Float64:
    meter.set_smoothing(0)
    return meter.level() + meter.spectrum(bands=4)[0] + meter.smoothing()


def test_audio_and_a_microphone_are_measured_alike() raises -> None:
    var audio = Audio()
    var microphone = Microphone()
    assert_equal(_meter_level(audio), 0.0)
    assert_equal(_meter_level(microphone), 0.0)


def test_volume_reads_back_its_default_and_what_was_set() raises -> None:
    var audio = Audio()
    assert_equal(audio.volume(), 1.0)
    audio.set_volume(0.25)
    assert_equal(audio.volume(), 0.25)


def test_volume_reaches_playbacks_already_playing() raises -> None:
    var audio = Audio()
    var one_shot = audio.play(_tone())
    var looping = audio.loop(_tone())
    audio.set_volume(0.5)
    assert_equal(_gain(audio, one_shot), Float32(0.5))
    assert_equal(_gain(audio, looping), Float32(0.5))
    assert_equal(_gain(audio, audio.play(_tone())), Float32(0.5))


def test_playback_volume_is_scaled_by_the_volume() raises -> None:
    var audio = Audio()
    var id = audio.play(_tone())
    audio.set_volume(id, 0.5)
    audio.set_volume(0.5)
    assert_equal(_gain(audio, id), Float32(0.25))
    audio.set_volume(1.0)
    assert_equal(_gain(audio, id), Float32(0.5))


def _play_and_drop_scope() raises:
    var audio = Audio()
    _ = audio.play(_tone())
    _ = audio.loop(_tone())
    _ = audio.play(_tone())


def test_clean_teardown_with_live_playbacks() raises -> None:
    # `audio` from the helper above drops at the end of its scope, exercising
    # `__deinit__` with live one-shot and looping playbacks still open. There is
    # little to assert since `__deinit__` swallows exceptions -- that's the
    # finding -- but a second `Audio` working afterward proves teardown
    # didn't abort the process or leave the device in a broken state.
    _play_and_drop_scope()
    var audio = Audio()
    var id = audio.play(_tone())
    assert_true(audio.is_playing(id))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
