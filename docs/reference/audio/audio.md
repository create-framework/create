# Audio

```mojo
struct Audio
```

Program-owned playback device. Construct once, hold as a Program field, call `play` from `update`. Where no audio device can be opened, it plays silently rather than raising, and `is_connected` is false.

It needs nothing each frame: every playback is fed on SDL's audio thread,
as the device asks, and a one-shot playback reads as stale once it has
played to its end, its slot freed by the next `play`.

Building one raises if it can't start at all, and `play` and `loop` raise
if they can't start a playback. No call on a playback raises: on a stale
one it does nothing.

Implements `Deinitable`, `Movable`, `SoundMeter`.

## Constructors

```mojo
@staticmethod
def __init__(out self) raises
```

## Methods

### `is_connected`

```mojo
def is_connected(self) -> Bool
```

Whether sound plays on a real device: false where none could be opened when this `Audio` was built, so everything plays silently. Use it to tell the person running the program why they hear nothing.

### `volume`

```mojo
def volume(self) -> Float64
```

The volume every playback plays at, `1.0` unless set.

```mojo
def volume(self, playback: Playback) -> Float64
```

`playback`'s own volume, `1.0` unless set, or the one it is fading to; `0.0` once it is stale.

### `set_volume`

```mojo
def set_volume(mut self, volume: Number)
```

Set the volume every playback plays at, `0.0` silent and `1.0` as recorded; above `1.0` amplifies, and below `0.0` is silent too. Applies at once, to the playbacks already playing as well as later ones; each playback's own `set_volume(playback, ...)` scales it. The program stops if `volume` is NaN.

```mojo
def set_volume(mut self, playback: Playback, volume: Number, *, fade: Number = 0)
```

Set `playback`'s own volume, which `volume()` scales: a playback at `0.5` under a volume of `0.5` plays at a quarter. Given `fade`, it moves there over that many seconds of playing rather than at once. Below `0.0` is silent, as for `volume()`. No-op if stale. The program stops if `volume` is NaN, and unless `fade` is finite and 0 or more.

### `play`

```mojo
def play(
    mut self,
    sound: Sound,
    volume: Number = 1,
    *,
    speed: Number = 1,
    pan: Number = 0,
    at: OptionalNumber = None,
    fade: Number = 0,
) raises -> Playback
```

Play `sound` once, as a new `Playback` at its own `volume`, `speed`, and `pan`; it is stale once the sound ends. Given `at`, a time on the audio clock (`time()`), it starts then, to the sample, rather than at once; a time already past starts it at once. Given `fade`, its volume rises from silence over that many seconds. The program stops unless `at` is finite, `speed` is from `0.01` to `100`, and `fade` is finite and 0 or more, and if `volume` or `pan` is NaN.

```mojo
def play(
    mut self,
    synth: Synth,
    volume: Number = 1,
    *,
    pan: Number = 0,
    at: OptionalNumber = None,
    hold: OptionalNumber = None,
) raises -> Playback
```

Play `synth` live, as a new `Playback` at its own `volume` and `pan`. Its envelope rises and holds at its sustain until the note is let go: after `hold` seconds, where given, or by `release(playback)`. The playback is stale once the release has faded out. An envelope with no sustain fades out by itself. The synth is rendered as the device asks, at the device's own sample rate. Given `at`, it starts then on the audio clock, as for playing a `Sound`. The program stops unless `at` is finite and `hold` is finite and 0 or more, and if `volume` or `pan` is NaN.

### `loop`

```mojo
def loop(
    mut self,
    sound: Sound,
    volume: Number = 1,
    *,
    speed: Number = 1,
    pan: Number = 0,
    at: OptionalNumber = None,
    fade: Number = 0,
) raises -> Playback
```

Play `sound` over and over until stopped, as `Animator.loop` and `Tween.loop` repeat, as a new `Playback` at its own `volume`, `speed`, and `pan`. Like every playback, it is fed as the device asks, from a copy of `sound` that shares its samples. `at` and `fade` start it as they do for `play`, and the program stops for the same arguments.

### `time`

```mojo
def time(self) -> Float64
```

The audio clock: the seconds of sound the device has played since this `Audio` was built. It runs at the speakers' pace, whatever the frame rate, and neither pauses nor scales as `app.time` does, so a sequencer that schedules notes on it with `play(..., at=)` keeps time to the sample.

### `level`

```mojo
def level(mut self) -> Float64
```

How loud everything playing is, from `0.0`, silent, to `1.0`, as the speakers play it, overall volume included: the root mean square of about the last 20 ms, so a sine at full volume reads about `0.707`. Smoothed over time, as `set_smoothing` sets, so it doesn't flicker. Read it once a frame, such as to swell a shape with the music.

```mojo
def level(mut self, playback: Playback) -> Float64
```

How loud `playback` alone is, as `level()` measures everything playing, its own volume and the overall volume included; `0.0` while it is paused, and once it is stale.

### `spectrum`

```mojo
def spectrum(mut self, bands: Int = Int(64)) -> List[Float64]
```

How strong each pitch is in everything playing: `bands` numbers, from the lowest pitches to the highest, each from `0.0` to `1.0`, for a visualiser's bars. The bands are spaced as hearing is, each octave getting as many, from 20 Hz to 20 kHz, and each is measured in decibels, from -90 dB, which reads `0.0`, to -10 dB, which reads `1.0`. Smoothed over time, as `set_smoothing` sets. The program stops unless `bands` is more than 0.

```mojo
def spectrum(mut self, playback: Playback, bands: Int = Int(64)) -> List[Float64]
```

How strong each pitch is in `playback` alone, as `spectrum()` measures everything playing; every band `0.0` while it is paused, and once it is stale. The program stops unless `bands` is more than 0.

### `smoothing`

```mojo
def smoothing(self) -> Float64
```

How smoothly `level` and `spectrum`, of everything playing or of one playback, follow the sound: the seconds a reading takes to move half way to a new one, `0.05` unless set.

### `set_smoothing`

```mojo
def set_smoothing(mut self, half_life: Number)
```

Set how smoothly `level` and `spectrum` follow the sound, as the seconds a reading takes to move half way to a new one: `0.0` follows at once, and flickers, and `0.2` is calm. The program stops unless `half_life` is 0 or more.

### `release`

```mojo
def release(mut self, playback: Playback, *, at: OptionalNumber = None)
```

Let go of the note `playback` plays: a synth's envelope fades it out over its release, and the playback is stale once it has. A playback of a `Sound` has no release, so it stops at once, as `stop` does.

Given `at`, a time on the audio clock (`time()`), the note is let go
then, to the sample, in place of any end it had been given before; a
time already past lets it go at once. No-op if it is already stale, or
already released. The program stops unless `at` is finite.

### `frequency`

```mojo
def frequency(self, playback: Playback) -> Float64
```

The frequency `playback`'s synth is playing at, or gliding to, in hertz; `0.0` once stale, or for noise. The program stops if `playback` plays a `Sound`.

### `set_frequency`

```mojo
def set_frequency(mut self, playback: Playback, frequency: Number)
```

Change the frequency of `playback`'s synth, in hertz, such as to follow the mouse. It glides there over a few milliseconds, so a change every frame sounds smooth. Noise has no frequency, so it ignores it. No-op if stale. The program stops unless `frequency` is finite and more than 0, and if `playback` plays a `Sound`: use `set_speed` to change a sound's pitch.

### `oscillator`

```mojo
def oscillator(self, playback: Playback) -> Optional[Oscillator]
```

The oscillator of `playback`'s synth, as played or last set; `None` once stale.

So one part of it can be changed:

```mojo
# In `update`, with a `note: Playback` field:
if case .some(wave) = self.audio.oscillator(self.note):
    self.audio.set_oscillator(self.note, wave.with(amplitude=0.5))
```

The program stops if `playback` plays a `Sound`.

### `set_oscillator`

```mojo
def set_oscillator(mut self, playback: Playback, oscillator: Oscillator)
```

Change the oscillator of `playback`'s synth, such as to switch its waveform. The wave carries on from where it was, and its frequency and amplitude glide to the new oscillator's. No-op if stale. The program stops if `playback` plays a `Sound`.

### `filter`

```mojo
def filter(self, playback: Playback) -> Optional[Filter]
```

The filter of `playback`'s synth, as played or last set, `Filter.NONE` where it has none; `None` once stale. The program stops if `playback` plays a `Sound`.

### `set_filter`

```mojo
def set_filter(mut self, playback: Playback, filter: Filter)
```

Change the filter of `playback`'s synth, such as to sweep its cutoff with the mouse: `audio.set_filter(note, Filter.low_pass(cutoff))`. The cutoff and resonance glide to the new ones over a few milliseconds. No-op if stale. The program stops if `playback` plays a `Sound`.

### `envelope`

```mojo
def envelope(self, playback: Playback) -> Optional[Envelope]
```

The envelope of `playback`'s synth, as played or last set; `None` once stale. The program stops if `playback` plays a `Sound`.

### `set_envelope`

```mojo
def set_envelope(mut self, playback: Playback, envelope: Envelope)
```

Change the envelope of `playback`'s synth, such as to let a held note go more slowly. The note stays in the stage it is in, as far through it as it was, and its level glides to the new envelope's over a few milliseconds. No-op if stale. The program stops if `playback` plays a `Sound`.

### `stop`

```mojo
def stop(mut self, playback: Playback, *, fade: Number = 0)
```

Stop and release `playback`. No-op if it is already stale.

Given `fade`, it fades to silence over that many seconds first, and is
stale once it has; one that is paused, or waiting for its time to
start, stops at once. The program stops unless `fade` is finite and 0
or more.

### `stop_all`

```mojo
def stop_all(mut self)
```

Stop and release every playback, playing or paused.

### `pause_all`

```mojo
def pause_all(mut self)
```

Pause every playing playback, as for a pause screen. Playbacks played afterwards play as usual, so the screen can have sounds of its own.

### `resume_all`

```mojo
def resume_all(mut self)
```

Resume every paused playback, whether `pause_all` or `pause` held it.

### `pause`

```mojo
def pause(mut self, playback: Playback)
```

Hold `playback` where it is; `resume` continues it.

### `pan`

```mojo
def pan(self, playback: Playback) -> Float64
```

Where `playback` sounds from, `-1.0` left to `1.0` right, `0.0` unless set, and once it is stale.

### `set_pan`

```mojo
def set_pan(mut self, playback: Playback, pan: Number)
```

Set where `playback` sounds from: `-1.0` is the left speaker alone, `1.0` the right alone, and `0.0` both, as recorded.

It turns down the other side, so a stereo sound panned all the way
plays one of its channels. It glides there over a few milliseconds, so
a pan can follow something that moves every frame:

```mojo
# In `update`, with `engine: Playback` and `car: Point` fields:
self.audio.set_pan(self.engine, self.car.x / canvas.right())
```

Beyond the range it stays at that side. A sound with more than two
channels already gives each speaker its own, so its pan does nothing.
No-op if stale. The program stops if `pan` is NaN.

### `speed`

```mojo
def speed(self, playback: Playback) -> Float64
```

`playback`'s speed, `1.0` unless set, and always for a synth; `0.0` once it is stale.

### `set_speed`

```mojo
def set_speed(mut self, playback: Playback, speed: Number)
```

Set `playback`'s speed: `2.0` plays it twice as fast and an octave higher, `0.5` half as fast and an octave lower, as a record sped up or slowed down. No-op if stale. The program stops unless `speed` is from `0.01` to `100`, and if `playback` plays a `Synth`: use `set_frequency` to change a synth's pitch.

### `position`

```mojo
def position(self, playback: Playback) -> Float64
```

How far into its sound `playback` is, in seconds of the sound at its own speed, as `sound.duration()` is: a loop's goes back to `0.0` each time round. For a synth, the seconds its note has played. `0.0` before it starts, and once it is stale.

### `set_position`

```mojo
def set_position(mut self, playback: Playback, position: Number)
```

Carry on `playback` from `position` seconds into its sound, such as to skip a track's introduction. Playing or paused, it stays so, and one waiting to start starts from there.

Below `0.0` is the sound's start. Past its end, a one-shot ends and a
loop starts again, so skipping ahead needs no check. No-op if stale.
The program stops if `position` is NaN, and if `playback` plays a
`Synth`, which has no place to move to.

### `resume`

```mojo
def resume(mut self, playback: Playback)
```

Continue a paused `playback` from where it was held.

### `is_playing`

```mojo
def is_playing(self, playback: Playback) -> Bool
```

Whether `playback` is sounding: false while it is paused or waits for the time it was scheduled `at`, and once it is stale.

### `is_waiting`

```mojo
def is_waiting(self, playback: Playback) -> Bool
```

Whether `playback` waits for the time it was scheduled `at`: false once it starts, and while it is paused.

### `is_paused`

```mojo
def is_paused(self, playback: Playback) -> Bool
```

Whether `playback` is held by `pause`, waiting for `resume`. A playback that is not playing, waiting, or paused is stale: it has ended or been stopped.
