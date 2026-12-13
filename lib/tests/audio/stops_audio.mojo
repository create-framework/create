"""Calls tested by test_audio_stops.mojo."""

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
