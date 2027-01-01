# Synthesis

A program can make its sound from code instead of loading it from a file: a tone whose pitch follows
the mouse, a jump sound for a game, or a melody that plays in time with the visuals. This page
explains what a synthesised sound is made of, how to turn one into a `Sound`, how to play one live
and change it while it plays, and how to play notes in time. [Audio](audio.md) explains samples,
`Audio`, and playbacks, which this page builds on.

## A first synth

A program that plays a note while Space is held, its pitch following the mouse from left to right:

```mojo
from create import *


struct Theremin(Program):
    var audio: Audio
    var note: Playback

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.audio = Audio()
        self.note = Playback.NONE

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var pitch = map(app.input.mouse_position.x, canvas.left(), canvas.right(), 220, 880)
        pitch = clamp(pitch, 110, 1760)
        if app.input.just_pressed(Key.SPACE):
            self.note = self.audio.play(Oscillator.sine(pitch), volume=0.5)
        if app.input.just_released(Key.SPACE):
            self.audio.release(self.note)
        self.audio.set_frequency(self.note, pitch)  # does nothing once the note has ended
        canvas.text("Hold Space and move the mouse", (0, 0))


def main() raises:
    run[Theremin]("Theremin")
```

A bigger one, an instrument with a melody playing under it, is
[lib/examples/synth](../../../lib/examples/synth/main.mojo).

## Oscillators

A sound you hear as a note is a wave that repeats: the speaker moves back and forth the same way,
over and over. How many times it repeats in a second is its **frequency**, measured in hertz (Hz),
and it is what you hear as the note's pitch. 440 Hz is the A above middle C; doubling the frequency
plays the same note an octave higher, and halving it an octave lower. People hear from about 20 Hz,
a deep rumble, to about 20,000 Hz, a thin whistle.

An `Oscillator` makes such a wave. The shape of the wave, its **waveform**, gives the note its
character, as the same note sounds different on a flute and a trumpet:

| Oscillator | Waveform | Sounds |
|---|---|---|
| `Oscillator.sine(440)` | A smooth curve | Pure and soft, like a whistle |
| `Oscillator.square(440)` | Up half the time, down the other half | Hollow and buzzy, like an old video game |
| `Oscillator.triangle(440)` | Straight lines up and down | Between sine and square, like a soft flute |
| `Oscillator.sawtooth(440)` | A straight line up, then a drop | Bright and brassy |
| `Oscillator.white_noise()` | Random | A hiss, like wind or a snare drum |
| `Oscillator.pink_noise()` | Random, weaker in the highs | A deeper rush, like rain or the sea |

**To play a note by name, use `note_frequency`.** `note_frequency("C4")` is the frequency of middle
C, about 261.63 Hz. A name is a letter from A to G, `#` for a sharp or `b` for a flat if the note
has one, and its octave, which starts at C: `"F#3"`, `"Bb5"`. Any other name raises an error.

Notes also have numbers, the ones MIDI instruments use, which count **semitones**, the smallest
steps on a piano: middle C is 60, and the A above it 69. So a tune or a chord is easy to write as
steps from its first note, and a step of 12 is an octave:

```mojo
# In `__init__`: a major chord, its second and third notes 4 and 7 semitones
# above the first.
for step in [0, 4, 7]:
    _ = self.audio.play(Oscillator.sine(note_frequency(60 + step)), volume=0.2)
```

Noise repeats nothing, so it has no frequency. Each oscillator also takes an `amplitude`, how far
its wave swings, `1.0` unless given: `Oscillator.square(220, amplitude=0.5)` is half as loud.
`oscillator.with(frequency=330)` is a copy at another frequency.

The program stops if a frequency is not more than 0, an amplitude is less than 0, or either is
infinite.

## Synths

A `Synth` is a sound built from three parts, which the sound passes through in turn:

1. An `oscillator` makes the wave.
2. A `filter` shapes its tone, taking some of the pitches out (see [Filters](#filters)).
3. An `envelope` shapes its volume over the note (see [Envelopes](#envelopes)).

```mojo
# In `__init__`:
var bass = Synth(
    Oscillator.sawtooth(55),
    Filter.low_pass(400),
    Envelope(attack=0.01, decay=0.2, sustain=0.5, release=0.3),
)
```

An oscillator on its own converts to a synth with no filter and a short fade in and out, so
`Oscillator.sine(440)` works wherever a `Synth` is taken. A synth's parts are fields, so
`bass.filter = Filter.low_pass(800)` changes one, and `bass.with(filter=Filter.low_pass(800))` is a
copy with another. A synth is a value: changing it changes nothing already playing.

## Making a sound

`Sound.synthesize(synth, hold)` renders a synth into a `Sound`, which then plays like one loaded
from a file. It suits a game's sound effects, which are short and the same every time, so they are
made once in `__init__`:

```mojo
# In `__init__`, building the `jump` field:
var jump = Sound.synthesize(
    Synth(
        Oscillator.square(220),
        envelope=Envelope(attack=0.01, decay=0.1, sustain=0, release=0.1),
    ),
    hold=0.2,
)

# In `update`:
if app.input.just_pressed(Key.SPACE):
    _ = self.audio.play(self.jump)
```

The note is held for `hold` seconds and then let go, so the sound lasts that long and then the
envelope's release, and its `duration()` is the two together. It is mono, at 44,100 samples a second
unless `sample_rate=` says otherwise. Noise is random, so it differs each time it is rendered. The
program stops if `hold` is less than 0.

## Playing a synth live

`audio.play(synth)` plays a synth live: rather than playing a sound made in advance, it works out
each sample as the speakers need it. It returns a `Playback`, as playing a `Sound` does, and the
playback calls in [Audio](audio.md#playbacks) work on it too: `stop`, `pause`, `resume`,
`set_volume`, and the others. Only a sound has a speed and a position to set.

A live synth plays until its note is let go. `audio.release(playback)` lets go of it: its envelope
fades it out, and the playback becomes stale once it is silent. `audio.stop(playback)` cuts it off
at once instead, which can click. A synth whose envelope has no sustain fades out by itself, so it
needs no release, like a plucked string.

To play a note of a known length, give `play` a `hold`, the seconds until the note is let go, as for
`Sound.synthesize`: `audio.play(bass, hold=0.5)`.

```mojo
# In `update`, with `audio: Audio` and `note: Playback` fields:
if app.input.just_pressed(Key.SPACE):
    self.note = self.audio.play(Synth(Oscillator.sawtooth(110), envelope=Envelope(release=0.5)))
if app.input.just_released(Key.SPACE):
    self.audio.release(self.note)
```

Releasing a playback of a `Sound` stops it, since a sound has no release.

### Changing it while it plays

A live synth can change while it plays, as often as every frame:

| Call | Changes |
|---|---|
| `audio.set_frequency(playback, hz)` | The frequency, in hertz |
| `audio.set_oscillator(playback, oscillator)` | The oscillator, such as to switch the waveform |
| `audio.set_filter(playback, filter)` | The filter, such as to sweep its cutoff |
| `audio.set_envelope(playback, envelope)` | The envelope, such as to let a held note linger |

Each change glides to its new value over a few thousandths of a second, so a frequency or a cutoff
that follows the mouse sounds smooth rather than stepped. The wave carries on from where it was, so
a change never clicks. A note whose envelope changes stays in the stage it was in.

Each has a call that reads it back: `audio.frequency(playback)`, `audio.oscillator(playback)`,
`audio.filter(playback)`, and `audio.envelope(playback)`. The last three give an `Optional`, which
is `None` once the playback is stale.

Like every playback call, these do nothing once the playback is stale. A playback of a `Sound` has
none of them, and the program stops if it is given one: change a sound's pitch with `set_speed`
instead.

## Envelopes

A note on a real instrument doesn't start and stop at full volume: a piano's note starts sharply and
dies away, and a violin's swells. An `Envelope` gives a synth's volume that shape, in four stages:

1. **Attack:** from silence up to full volume, over `attack` seconds.
2. **Decay:** down to the sustain level, over `decay` seconds.
3. **Sustain:** held at `sustain`, from `0.0` to `1.0`, for as long as the note is held.
4. **Release:** from there down to silence, over `release` seconds, once the note is let go.

```mojo
# In `__init__`:
var pluck = Envelope(attack=0.005, decay=0.3, sustain=0)  # sharp, then dies away
var pad = Envelope(attack=0.5, sustain=1, release=1.5)  # swells, and lingers
```

`Envelope()` fades in and out over five thousandths of a second and holds full volume between: just
enough that the note starts and stops without a click. A note let go before its attack or decay has
finished fades out from the volume it has reached. The program stops if a time is less than 0, or
`sustain` is outside `0` to `1`.

## Filters

A sound with a sharp waveform, such as a sawtooth, holds more than its note: much higher pitches
sound along with it, which is what makes it bright. A `Filter` takes some of them out:

- **`Filter.low_pass(cutoff)`** lets through what is below `cutoff` hertz, so the sound is darker
  and softer, as if heard through a wall.
- **`Filter.high_pass(cutoff)`** lets through what is above it, so the sound is thinner, as if heard
  through a telephone.

The pitches past the cutoff fade out gradually rather than at once. The `resonance`, `0.707` unless
given, boosts the pitches right at the cutoff: higher values give the sharp, vowel-like sound of a
synthesiser sweeping its filter, `Filter.low_pass(800, resonance=5)`. `Filter.NONE` lets everything
through. The program stops if a cutoff or a resonance is infinite or not more than 0.

## Playing in time

A frame lasts about a sixtieth of a second, and the ear notices notes that are off the beat by much
less. So a note played from `update` on the beat can land up to a frame late, and a melody played
that way stumbles.

The **audio clock** keeps time to the sample instead. `audio.time()` is the seconds of sound the
speakers have played since the `Audio` was built. `at=` on `play` and `loop` starts a playback at a
time on that clock, rather than at once:

```mojo
# In `update`, with `audio: Audio`, `next_beat: Float64` and `step: Int`
# fields, and `next_beat` set to `audio.time()` when the melody starts:
var notes: List[String] = ["C4", "E4", "G4", "C5"]
# Schedule every beat in the next tenth of a second.
while self.next_beat < self.audio.time() + 0.1:
    _ = self.audio.play(
        Synth(
            Oscillator.triangle(note_frequency(notes[self.step % 4])),
            envelope=Envelope(decay=0.2, sustain=0),
        ),
        at=self.next_beat,
    )
    self.next_beat += 0.5  # 120 beats a minute
    self.step += 1
```

Each frame schedules the notes due a little ahead, so a note is always scheduled before its time
arrives, even after a slow frame. A time already past starts the playback at once. Until its time
comes, `audio.is_waiting(playback)` is true and `audio.is_playing(playback)` false. The program
stops unless `at` is finite.

A note can end on the clock too, either way:

```mojo
# In `update`, when a beat is due, with `audio: Audio` and
# `next_beat: Float64` fields:
# A note held for the length of a beat.
_ = self.audio.play(Oscillator.sine(440), at=self.next_beat, hold=0.5)
# A drone let go of on the beat after.
var drone = self.audio.play(Oscillator.sine(110))
self.audio.release(drone, at=self.next_beat + 0.5)
```

`release` with an `at` takes the place of any end the note had before. On a sound's playback, it
stops the sound then.

**The audio clock isn't `app.time`.** `app.time` can be paused and scaled (see
[Time](../motion/time.md)), and the frames it counts arrive unevenly, but the audio clock runs at
the speakers' pace and never stops. Schedule sound by the audio clock, and to draw something on the
beat, compare the audio clock with the beat's time, as `lib/examples/synth` does.
