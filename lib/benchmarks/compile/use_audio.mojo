"""Compile benchmark: the `audio` package, used as programs use it.

See lib/scripts/benchmark_compile.py.
"""

from std.sys import argv

from create import *


def exercise() raises:
    var samples = List[Float64](length=441, fill=0.0)
    for i in range(len(samples)):
        samples[i] = sin(Float64(i) * 0.1)
    var beep = Sound.from_samples(samples, channels=1, sample_rate=44100)
    print(beep.duration(), beep.channels(), beep.sample_rate())
    print(beep.frame_count(), beep.sample(10), Playback.NONE == Playback.NONE)
    var synth = Synth(
        Oscillator.sawtooth(110),
        Filter.low_pass(800, resonance=2),
        Envelope(attack=0.01, decay=0.1, sustain=0.5, release=0.2),
    )
    var jump = Sound.synthesize(synth, hold=0.1)
    var hiss = Sound.synthesize(Oscillator.white_noise(0.5), hold=0.05)
    print(jump.crop(0, 0.05).join(hiss).mix(beep, at=0.01).duration())
    print(note_frequency("C#4"), note_frequency(61))
    print(jump.duration(), hiss.duration(), synth)
    if len(argv()) > 99:  # never true: no file or audio device is opened
        var music = Sound.load("music.ogg")
        var audio = Audio()
        audio.set_volume(0.8)
        var playing = audio.loop(music, volume=0.5)
        var once = audio.play(beep, speed=1.5)
        audio.set_volume(playing, 0.3)
        audio.set_speed(once, 2)
        print(
            audio.is_playing(playing), audio.volume(playing), audio.speed(once)
        )
        audio.set_pan(playing, 0.5)
        audio.set_position(playing, 10)
        print(audio.pan(playing), audio.position(playing))
        audio.pause(playing)
        print(audio.is_paused(playing))
        audio.resume(playing)
        audio.pause_all()
        audio.resume_all()
        var note = audio.play(synth, volume=0.5, at=audio.time() + 0.1, hold=1)
        audio.set_frequency(note, 220)
        audio.set_oscillator(note, Oscillator.square(220))
        audio.set_filter(note, Filter.high_pass(300))
        audio.set_envelope(note, Envelope(release=1))
        print(audio.frequency(note), audio.time(), audio.is_waiting(note))
        audio.set_smoothing(0.1)
        print(audio.level(), audio.spectrum(bands=32)[0], audio.smoothing())
        print(audio.level(note), audio.spectrum(note)[0])
        var microphone = Microphone()
        microphone.set_smoothing(0.2)
        print(microphone.level(), microphone.spectrum()[0])
        print(microphone.smoothing())
        microphone.start_recording()
        print(microphone.stop_recording().duration())
        audio.release(note)
        audio.stop(once, fade=0.5)
        audio.stop_all()


def main() raises:
    exercise()
