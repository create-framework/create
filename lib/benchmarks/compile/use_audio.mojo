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
        audio.pause(playing)
        print(audio.is_paused(playing))
        audio.resume(playing)
        audio.pause_all()
        audio.resume_all()
        audio.stop(once)
        audio.stop_all()


def main() raises:
    exercise()
