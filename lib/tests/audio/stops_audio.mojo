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
    elif which == "triangle-frequency":
        _ = Oscillator.triangle(-1)
    elif which == "white-noise-amplitude":
        _ = Oscillator.white_noise(-1)
    elif which == "noise-amplitude":
        _ = Oscillator.pink_noise(-0.5)
    elif which == "oscillator-with":
        _ = Oscillator.triangle(440).with(frequency=-5)
    elif which == "synthesize-duration":
        _ = Sound.synthesize(Oscillator.sine(440), duration=-1)
    elif which == "synthesize-infinite":
        _ = Sound.synthesize(
            Oscillator.sine(440), duration=inf[DType.float64]()
        )
    elif which == "synthesize-sample-rate":
        _ = Sound.synthesize(Oscillator.sine(440), duration=1, sample_rate=0)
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
    elif which == "filter-with":
        _ = Filter.low_pass(1000).with(cutoff=nan[DType.float64]())
