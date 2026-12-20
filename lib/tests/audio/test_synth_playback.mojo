# Requires SDL_AUDIO_DRIVER=dummy (set globally by the `test` pixi task) so
# this runs without real audio hardware. The dummy driver plays in real time,
# so a test of a playback ending waits for it.

from std.testing import TestSuite, assert_true, assert_false
from std.time import sleep

from create.audio import Audio, Envelope, Oscillator, Playback, Sound, Synth


def _wait_until_stale(audio: Audio, playback: Playback) raises -> Bool:
    for _ in range(200):
        if not audio.is_playing(playback):
            return True
        sleep(0.01)
    return False


def _fed(audio: Audio, playback: Playback) raises -> Int:
    """Bytes the playback's callback has queued, read under the stream's
    lock."""
    ref slot = audio._slots[Audio._decode(playback._id)[0]]
    audio._sdl.lock(slot.stream)
    var fed = slot.feed.value()[].fed
    audio._sdl.unlock(slot.stream)
    return fed


def test_a_synth_plays_until_stopped() raises -> None:
    var audio = Audio()
    var tone = audio.play(Oscillator.sine(440), volume=0.5)
    sleep(0.2)
    assert_true(audio.is_playing(tone))
    assert_true(_fed(audio, tone) > 0)
    audio.stop(tone)
    assert_false(audio.is_playing(tone))


def test_a_released_synth_fades_out_and_turns_stale() raises -> None:
    var audio = Audio()
    var note = audio.play(
        Synth(Oscillator.sawtooth(220), Envelope(release=0.1))
    )
    sleep(0.1)
    audio.release(note)
    assert_true(audio.is_playing(note))  # still fading
    assert_true(_wait_until_stale(audio, note))


def test_a_synth_without_sustain_ends_by_itself() raises -> None:
    var audio = Audio()
    var pluck = audio.play(
        Synth(Oscillator.triangle(330), Envelope(decay=0.05, sustain=0))
    )
    assert_true(_wait_until_stale(audio, pluck))


def test_a_synth_pauses_and_resumes() raises -> None:
    var audio = Audio()
    var tone = audio.play(Oscillator.square(110))
    audio.pause(tone)
    assert_true(audio.is_paused(tone))
    audio.release(tone)  # held, so the release can't play out
    sleep(0.1)
    assert_true(audio.is_paused(tone))
    audio.resume(tone)
    assert_true(_wait_until_stale(audio, tone))


def test_releasing_a_sound_stops_it() raises -> None:
    var audio = Audio()
    var noise = audio.loop(
        Sound.synthesize(Oscillator.white_noise(), duration=0.1)
    )
    audio.release(noise)
    assert_false(audio.is_playing(noise))


def test_a_stale_synth_playback_ignores_every_call() raises -> None:
    var audio = Audio()
    var tone = audio.play(Oscillator.sine(440))
    audio.stop(tone)
    audio.release(tone)
    audio.pause(tone)
    audio.resume(tone)
    audio.set_volume(tone, 0.5)
    assert_false(audio.is_playing(tone))
    assert_false(audio.is_playing(Playback.NONE))
    audio.release(Playback.NONE)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
