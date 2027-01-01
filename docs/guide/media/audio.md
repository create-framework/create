# Audio

Sound effects and music bring a program to life. This page explains how to load a sound from a file
or make one from scratch, how to play it, and how to control each sound while it plays.

## How sound is stored

Sound is a vibration of the air, and a speaker makes it by moving back and forth. A digital sound
stores that movement as a long list of numbers called **samples**, each one the speaker's position
at one instant, from -1 to 1. Played back fast enough, usually 44,100 samples a second (the **sample
rate**), they make the sound again. A stereo sound has two **channels**, one for each speaker, left
and right.

## A first sound

A program that builds a short beep from samples and plays it when Space is pressed:

```mojo
from create import *


struct Beep(Program):
    var audio: Audio
    var beep: Sound

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var samples = List[Float64](capacity=22050)  # half a second
        for i in range(22050):
            var fade = 1.0 - Float64(i) / 22050.0
            var wave = sin(TAU * 440.0 * Float64(i) / 44100.0)  # 440 Hz
            samples.append(0.5 * fade * wave)
        self.audio = Audio()
        self.beep = Sound.from_samples(samples)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        canvas.text("Press Space", (0, 0))
        if app.input.just_pressed(Key.SPACE):
            _ = self.audio.play(self.beep)  # `_ =`: this program never needs the playback


def main() raises:
    run[Beep]("Beep")
```

A bigger one, loading sounds from files, is
[lib/examples/audio](../../../lib/examples/audio/main.mojo). [Synthesis](synthesis.md) makes the
beep with an oscillator instead of working out its samples. [Sound analysis](sound-analysis.md)
measures what plays, for visuals that react to it.

## Sounds

A `Sound` is a sound's samples, ready to play. Like an `Image`, it is an asset (see [Assets and
playheads](../basics/programs.md#assets-and-playheads)): it never changes, and it is cheap to copy,
since copies share their samples.

```mojo
# In `__init__`:
var chime = Sound.load("assets/chime.wav")
```

- **Loading:** `Sound.load(path)` reads WAV, OGG, FLAC, or MP3, chosen by the file's contents, not
  its extension. The whole file is decoded at load, to 16-bit samples whatever the file held. It
  raises, naming the path, for a file it can't read or one with no samples.
- **Synthesising:** `Sound.synthesize(synth, hold)` renders a synth, built from an oscillator, an
  envelope, and a filter, into a sound: [Synthesis](synthesis.md) explains it, and how to play a
  synth live instead. `Sound.from_samples(samples, channels=1, sample_rate=44100)` makes a sound
  from a list of `Float64` samples you work out yourself, from `-1.0` to `1.0`; a sample outside
  that range is cut off at its end. With several channels, the samples take turns, one per channel:
  left, right, left, right. Each such group, one sample for every channel, is called an audio
  *frame*, which has nothing to do with the frames a program draws. The program stops unless
  `channels` and `sample_rate` are each more than 0 and the samples make up whole frames.
- **Reading:** `channels()`, `sample_rate()`, `frame_count()`, and `duration()`, in seconds,
  describe the sound. `sample(frame, channel=0)` reads one sample back, from `-1.0` to `1.0`, and is
  `0.0` outside the sound, so drawing its waveform needs no checks for running off either end.
- **Editing:** each of these gives a new sound, and leaves the ones it is made from as they were.
  `sound.crop(start, end)` is the part between two times, in seconds. `first.join(second)` plays one
  after the other. `sound.mix(other, at=0.5, volume=0.4)` plays both at once, `other` starting half
  a second in, at four tenths of its volume. Two loud sounds mixed can go past the loudest a sample
  can be, where they are cut off and sound harsh, so mix quieter ones. The sounds may have different
  channels and sample rates.
- **Saving:** `sound.save(path)` writes the sound to a file, in the format the file's extension
  names: WAV (`.wav`) or FLAC (`.flac`) keep every sample as it is, and OGG (`.ogg`) or MP3 (`.mp3`)
  make a smaller file that loses a little of the sound. It replaces a file already there, whole or
  not at all, as `save_text` does (see [Files](../data/files.md)), and raises, naming the path, for
  a file it can't write. The program stops for any other extension.

## Playing

An `Audio` is the program's connection to the computer's speakers: build one in `__init__` and keep
it as a field. On a computer with no sound output, such as a test server, it plays silently rather
than raising an error, so the program still runs. `audio.is_connected()` is then false, so a program
can say why nothing is heard.

`audio.play(sound)` plays a sound once, and `audio.loop(sound)` plays it over and over until
stopped. Each returns a `Playback`, which stands for that one playing of the sound, so the program
can pause it, change its volume, or stop it later. It is a playhead in the sound, as an `Animator`
is in an animation. One sound can be playing several times at once, each with its own `Playback`:

```mojo
# In `update`, with `audio: Audio`, `music: Sound`, `jump: Sound` and
# `music_playback: Playback` fields:
if app.input.just_pressed(Key.SPACE):
    _ = self.audio.play(self.jump, volume=0.6)
if app.input.just_pressed(Key.M):
    if self.audio.is_playing(self.music_playback):
        self.audio.stop(self.music_playback)
    else:
        self.music_playback = self.audio.loop(self.music)
```

An `Audio` needs nothing each frame. Sound plays separately from the program's frames, so it carries
on smoothly through a slow frame or a long load.

## Playbacks

A playback becomes **stale** when it ends: a one-shot that has played to its end, or any playback
that was stopped. A call on a stale playback does nothing, safely, even if a newer sound has started
playing since. Only building an `Audio` and starting a playback can raise an error; a call on a
playback never does. `Playback.NONE` is no playback, for a field before anything plays.

| Call | Does |
|---|---|
| `stop(playback)` | Stops it for good: it is stale from now on. `fade=2` fades it out over 2 seconds first |
| `release(playback)` | Lets go of a synth's note, which fades out (see [Synthesis](synthesis.md#playing-a-synth-live)); stops a sound |
| `pause(playback)`, `resume(playback)` | Holds it where it is, and continues it from there |
| `is_playing(playback)`, `is_paused(playback)`, `is_waiting(playback)` | Whether it sounds, is held, or waits for the time it was scheduled to start. None of them means stale |
| `volume(playback)`, `set_volume(playback, v)` | Its own volume, `1.0` unless set; `0.0` once stale. `fade=2` moves it there over 2 seconds |
| `pan(playback)`, `set_pan(playback, p)` | Where it sounds from, from `-1.0`, left, to `1.0`, right; `0.0` unless set |
| `speed(playback)`, `set_speed(playback, s)` | A sound's speed, `1.0` unless set; `0.0` once stale |
| `position(playback)`, `set_position(playback, seconds)` | How far into its sound it is, in seconds; `0.0` once stale |
| `stop_all()`, `pause_all()`, `resume_all()` | The same for every playback at once |

`play` and `loop` take a starting `volume=`, `pan=`, and, for a sound, `speed=`, applied before the
first sample plays. Pass them there rather than setting them right after: by then the first moment
may have played at the old values. All but the volume must be named. They also take `at=`, a time on
the audio clock to start at, to the sample, which [Playing in time](synthesis.md#playing-in-time)
explains.

- **Volume.** `0.0` and below are silent, `1.0` plays as recorded, and anything higher amplifies.
  Read the overall volume with `audio.volume()` and change it with `audio.set_volume(v)`. It scales
  every playback's own volume, so two settings of `0.5` give a quarter of the recorded volume. A
  change applies at once, including to playbacks already playing. The program stops if a volume is
  NaN.
- **Fades** change a volume gradually. `audio.loop(music, fade=3)` starts the music in silence and
  brings it up over 3 seconds, `audio.set_volume(playback, 0.2, fade=1)` turns it down over a
  second, and `audio.stop(playback, fade=3)` fades it out and then stops it. Starting one piece of
  music as another stops, both with the same fade, moves smoothly from one to the other. The program
  stops if a fade is less than 0.
- **Pan** moves a playback between the left and right speakers by turning the other one down, so a
  stereo sound panned all the way plays one of its channels. It can follow something that moves:
  `audio.set_pan(engine, car.x / canvas.right())`. A pan beyond `-1.0` or `1.0` stays at that side,
  and a sound with more than two channels ignores it.
- **Speed** plays a sound faster and higher, or slower and lower, as a record sped up or slowed
  down: `2.0` is twice as fast and an octave up. The program stops unless it is from `0.01` to
  `100`. A synth has no speed, so the program stops if one is set: change its pitch with
  `set_frequency` (see [Synthesis](synthesis.md#changing-it-while-it-plays)).
- **Position** is measured in the sound's own seconds, whatever the speed, as `sound.duration()` is:
  `audio.position(playback) / music.duration()` is how much of a progress bar to fill. Setting it
  before the start goes to the start; past the end, it ends a one-shot and starts a loop again. A
  synth's position is the seconds it has played, and can't be set.
- **A pause screen** calls `pause_all()` on the way in and `resume_all()` on the way out. Playbacks
  played in between play as usual, so the screen can have sounds of its own; `resume_all` also
  resumes a playback that had been paused on its own before `pause_all`.
