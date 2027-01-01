# Sound analysis

Visuals that react to sound are among the most common creative-coding projects: bars that jump with
the music, a circle that swells with the volume, shapes that move when someone claps or sings. This
page explains how to measure how loud a sound is and which pitches are in it, for everything
playing, for one playback, or for the microphone. [Audio](audio.md) explains playing sounds, which
this page builds on.

## A first visualiser

A program that plays a drone and draws a circle that swells with its loudness, and bars for its
pitches:

```mojo
from create import *


struct Visualiser(Program):
    var audio: Audio

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.audio = Audio()
        var drone = Synth(Oscillator.sawtooth(55), filter=Filter.low_pass(1200, resonance=4))
        _ = self.audio.play(drone, volume=0.4)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.fill(Color.CYAN)
        canvas.circle((0, 100), 20 + self.audio.level() * 200)

        var bands = self.audio.spectrum(bands=32)
        var width = canvas.width() / 32
        canvas.fill(Color.BLUE)
        for i in range(32):
            var height = bands[i] * 200
            var x = canvas.left() + width * (Float64(i) + 0.5)
            canvas.rectangle((x, canvas.bottom() + height / 2), width - 2, height)


def main() raises:
    run[Visualiser]("Visualiser")
```

A bigger one, which can listen to the microphone too, is
[lib/examples/visualiser](../../../lib/examples/visualiser/main.mojo).

## Loudness

`audio.level()` is how loud everything playing is, from `0.0`, silence, to `1.0`, as the speakers
play it: each playback's volume and the overall volume count. It is measured over about the last
fiftieth of a second, as the **root mean square** of the samples: each sample is squared, so that
the wave's swings below zero count as much as those above, then the squares are averaged and the
square root taken. A steady sine wave at full volume reads about `0.707`, and music rarely comes
near `1.0`, so scale the level to suit what you draw:

```mojo
# In `update`: a circle that swells with the music.
canvas.circle((0, 0), 20 + self.audio.level() * 300)
```

## The spectrum

A sound is usually many pitches at once: a bass note, a voice, a cymbal's hiss. Its **spectrum**
says how strong each pitch is. `audio.spectrum(bands=64)` divides the pitches people hear, from 20
Hz to 20,000 Hz, into `bands` bands, and returns a `List[Float64]` with a number for each, from the
lowest pitches to the highest, each from `0.0` to `1.0`. Drawn side by side, they are the bars of a
music visualiser.

**The bands are spaced as hearing is.** Each step up an octave doubles a pitch, so the octave from
10,000 to 20,000 Hz spans as many hertz as everything below it. People hear each octave as an equal
step, though, so each band covers the same fraction of an octave rather than the same number of
hertz: a bass line and a melody get as many bands as the hiss above them.

**Each band is measured in decibels**, a scale that, like hearing, treats each doubling of strength
as one more equal step. A band reads `0.0` at -90 dB, too quiet to matter, and `1.0` at -10 dB, a
loud sound; a full-scale sine reads 0 dB. The spectrum is worked out from about the last twentieth
of a second of sound, using the Fourier transform, which finds the strength of each pitch in a list
of samples.

## Smoothing

Sound changes very quickly, so a level or band read raw jumps from frame to frame and looks nervous.
Both are smoothed: each reading moves towards the new sound a little at a time.
`audio.set_smoothing(half_life)` sets how quickly, as the seconds a reading takes to move half way
to a new value. The default, `0.05`, follows the beat closely; `0.2` is calm; `0.0` follows at once,
flicker and all. `audio.smoothing()` reads it back.

```mojo
# In `__init__`: slow, calm bars.
self.audio.set_smoothing(0.2)
```

The smoothing is measured in sound, not frames, so it looks the same at any frame rate. The program
stops if `bands` is not more than 0, or `half_life` is less than 0.

## One playback

`audio.level(playback)` and `audio.spectrum(playback, bands=64)` measure one playback alone, so the
drums and the bass can drive different things on the screen. Its own volume and the overall volume
count, as they do for everything playing. A paused or stale playback reads `0.0`, and every band
`0.0`.

```mojo
# In `update`, with `drums` and `bass` playbacks: the drums shake the camera,
# and the bass swells the circle.
canvas.camera.shake(self.audio.level(self.drums) * 10, 0.1)
canvas.circle((0, 0), 50 + self.audio.level(self.bass) * 200)
```

## The microphone

A `Microphone` listens to the computer's microphone. Build one in `__init__`, keep it as a field,
and read it as you read `Audio`: `level()`, `spectrum(bands=64)`, and `set_smoothing(half_life)`.

```mojo
# In `__init__`, building the `microphone` field:
var microphone = Microphone()

# In `update`: a circle that grows when someone speaks or claps.
canvas.circle((0, 0), 20 + self.microphone.level() * 400)
```

It listens from the moment it is built, whatever the frame rate. On a computer with no microphone,
it hears silence rather than raising an error, so the program still runs, and
`microphone.is_connected()` is false. On macOS, the system asks the person running the program for
permission to use the microphone the first time it listens.

### Recording

`microphone.start_recording()` keeps everything heard from then on, and
`microphone.stop_recording()` gives it back as a `Sound`, to play, cut, or save like any other (see
[Sounds](audio.md#sounds)):

```mojo
# In `update`, with `audio: Audio` and `microphone: Microphone` fields: hold R
# to record, and hear it when R is let go.
if app.input.just_pressed(Key.R):
    self.microphone.start_recording()
if app.input.just_released(Key.R):
    _ = self.audio.play(self.microphone.stop_recording())
```

`microphone.is_recording()` says whether a recording is being made. Starting another drops the one
being made. Stopping when there is none gives an empty sound. A recording is mono, at 48,000 samples
a second, and takes about 12 MB of memory a minute while it is made.

## Measuring either

`Audio` and `Microphone` are both a `SoundMeter`, the trait with `level`, `spectrum`, `smoothing`,
and `set_smoothing`. So one function can draw what either hears:

```mojo
def draw_bars[M: SoundMeter](mut canvas: Canvas, mut meter: M):
    var bands = meter.spectrum(bands=32)
    for i in range(32):
        var x = canvas.left() + canvas.width() * (Float64(i) + 0.5) / 32
        canvas.rectangle((x, 0), 10, bands[i] * 200)
```
