"""Calls tested by test_audio_stops.mojo."""

from std.math import inf, nan
from std.sys import argv

from create import *


def main():
    var which = String(argv()[1])
    var samples: List[Float64] = [0.0, 0.0, 0.0]
    if which == "channels":
        _ = Sound.from_samples(samples, channels=0)
    elif which == "sample-rate":
        _ = Sound.from_samples(samples, sample_rate=0)
    elif which == "frames":
        _ = Sound.from_samples(samples, channels=2)
    elif which == "oscillator-frequency":
        _ = Oscillator.sine(0)
    elif which == "oscillator-amplitude":
        _ = Oscillator.square(440, amplitude=-1)
    elif which == "oscillator-nan":
        _ = Oscillator.sawtooth(nan[DType.float64]())
    elif which == "oscillator-infinite":
        _ = Oscillator.sine(inf[DType.float64]())
    elif which == "amplitude-infinite":
        _ = Oscillator.white_noise(inf[DType.float64]())
    elif which == "triangle-frequency":
        _ = Oscillator.triangle(-1)
    elif which == "white-noise-amplitude":
        _ = Oscillator.white_noise(-1)
    elif which == "noise-amplitude":
        _ = Oscillator.pink_noise(-0.5)
    elif which == "oscillator-with":
        _ = Oscillator.triangle(440).with(frequency=-5)
    elif which == "synthesize-hold":
        _ = Sound.synthesize(Oscillator.sine(440), hold=-1)
    elif which == "synthesize-infinite":
        _ = Sound.synthesize(Oscillator.sine(440), hold=inf[DType.float64]())
    elif which == "synthesize-sample-rate":
        _ = Sound.synthesize(Oscillator.sine(440), hold=1, sample_rate=0)
    elif which == "envelope-attack":
        _ = Envelope(attack=-1)
    elif which == "envelope-sustain":
        _ = Envelope(sustain=2)
    elif which == "envelope-release":
        _ = Envelope(release=nan[DType.float64]())
    elif which == "envelope-infinite":
        _ = Envelope(release=inf[DType.float64]())
    elif which == "envelope-with":
        _ = Envelope().with(decay=-1)
    elif which == "low-pass-cutoff":
        _ = Filter.low_pass(0)
    elif which == "high-pass-resonance":
        _ = Filter.high_pass(1000, resonance=-1)
    elif which == "low-pass-infinite":
        _ = Filter.low_pass(inf[DType.float64]())
    elif which == "resonance-infinite":
        _ = Filter.high_pass(1000, resonance=inf[DType.float64]())
    elif which == "filter-with":
        _ = Filter.low_pass(1000).with(cutoff=nan[DType.float64]())
    elif which == "set-frequency":
        try:
            var audio = Audio()
            var tone = audio.play(Oscillator.sine(440))
            audio.set_frequency(tone, 0)
        except:
            pass
    elif which == "set-frequency-of-a-sound" or which.startswith("of-a-sound"):
        try:
            var audio = Audio()
            var sound = audio.loop(Sound.from_samples(samples))
            if which == "set-frequency-of-a-sound":
                audio.set_frequency(sound, 440)
            elif which == "of-a-sound-frequency":
                _ = audio.frequency(sound)
            elif which == "of-a-sound-oscillator":
                audio.set_oscillator(sound, Oscillator.sine(440))
            elif which == "of-a-sound-read-oscillator":
                _ = audio.oscillator(sound)
            elif which == "of-a-sound-read-filter":
                _ = audio.filter(sound)
            elif which == "of-a-sound-read-envelope":
                _ = audio.envelope(sound)
            elif which == "of-a-sound-envelope":
                audio.set_envelope(sound, Envelope())
            else:
                audio.set_filter(sound, Filter.NONE)
        except:
            pass
    elif which.startswith("of-a-synth"):
        try:
            var audio = Audio()
            var tone = audio.play(Oscillator.sine(440))
            if which == "of-a-synth-speed":
                audio.set_speed(tone, 2)
            else:
                audio.set_position(tone, 1)
        except:
            pass
    elif which.startswith("fade-"):
        try:
            var audio = Audio()
            var sound = Sound.from_samples(samples)
            if which == "fade-play":
                _ = audio.play(sound, fade=-1)
            elif which == "fade-loop":
                _ = audio.loop(sound, fade=inf[DType.float64]())
            elif which == "fade-stop":
                audio.stop(Playback.NONE, fade=-1)
            else:
                audio.set_volume(Playback.NONE, 1, fade=-1)
        except:
            pass
    elif which.startswith("nan-pan"):
        try:
            var audio = Audio()
            var sound = Sound.from_samples(samples)
            var pan = nan[DType.float64]()
            if which == "nan-pan-play":
                _ = audio.play(sound, pan=pan)
            elif which == "nan-pan-loop":
                _ = audio.loop(sound, pan=pan)
            else:
                audio.set_pan(Playback.NONE, pan)
        except:
            pass
    elif which == "nan-position":
        try:
            var audio = Audio()
            audio.set_position(Playback.NONE, nan[DType.float64]())
        except:
            pass
    elif which == "release-at":
        try:
            var audio = Audio()
            audio.release(Playback.NONE, at=inf[DType.float64]())
        except:
            pass
    elif which == "play-hold":
        try:
            var audio = Audio()
            _ = audio.play(Oscillator.sine(440), hold=-1)
        except:
            pass
    elif which == "speed-zero":
        try:
            var audio = Audio()
            _ = audio.play(Sound.from_samples(samples), speed=0)
        except:
            pass
    elif which == "play-at":
        try:
            var audio = Audio()
            _ = audio.play(Sound.from_samples(samples), at=nan[DType.float64]())
        except:
            pass
    elif which == "play-at-infinite":
        try:
            var audio = Audio()
            _ = audio.play(Sound.from_samples(samples), at=inf[DType.float64]())
        except:
            pass
    elif which == "loop-at":
        try:
            var audio = Audio()
            _ = audio.loop(Sound.from_samples(samples), at=nan[DType.float64]())
        except:
            pass
    elif which.startswith("nan-speed"):
        try:
            var audio = Audio()
            var sound = Sound.from_samples(samples)
            var speed = nan[DType.float64]()
            if which == "nan-speed-play":
                _ = audio.play(sound, speed=speed)
            elif which == "nan-speed-loop":
                _ = audio.loop(sound, speed=speed)
            else:
                audio.set_speed(audio.loop(sound), speed)
        except:
            pass
    elif which.startswith("nan-volume"):
        try:
            var audio = Audio()
            var sound = Sound.from_samples(samples)
            var volume = nan[DType.float64]()
            if which == "nan-volume-play":
                _ = audio.play(sound, volume=volume)
            elif which == "nan-volume-loop":
                _ = audio.loop(sound, volume=volume)
            elif which == "nan-volume-synth":
                _ = audio.play(Synth(Oscillator.sine(440)), volume=volume)
            elif which == "nan-volume-set-playback":
                audio.set_volume(audio.loop(sound), volume)
            else:
                audio.set_volume(volume)
        except:
            pass
    elif which == "spectrum-bands":
        try:
            var audio = Audio()
            _ = audio.spectrum(bands=0)
        except:
            pass
    elif which == "smoothing":
        try:
            var audio = Audio()
            audio.set_smoothing(-1)
        except:
            pass
    elif which == "playback-spectrum-bands":
        try:
            var audio = Audio()
            _ = audio.spectrum(Playback.NONE, bands=-1)
        except:
            pass
    elif which == "microphone-spectrum":
        try:
            var microphone = Microphone()
            _ = microphone.spectrum(bands=0)
        except:
            pass
    elif which == "microphone-smoothing":
        try:
            var microphone = Microphone()
            microphone.set_smoothing(nan[DType.float64]())
        except:
            pass
    elif which == "crop-start":
        _ = Sound.from_samples(samples).crop(-1)
    elif which == "crop-end":
        _ = Sound.from_samples(samples).crop(0.5, 0.25)
    elif which == "mix-at":
        _ = Sound.from_samples(samples).mix(Sound.from_samples(samples), at=-1)
    elif which == "mix-volume":
        _ = Sound.from_samples(samples).mix(
            Sound.from_samples(samples), volume=nan[DType.float64]()
        )
    elif which == "save-extension":
        try:
            Sound.from_samples(samples).save("sound.aiff")
        except:
            pass
