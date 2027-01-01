# `create.audio` internals

`create.audio` loads, synthesises, plays, and measures sound. This page is for working on the
package: how a playback is fed on SDL's audio thread, what code runs there and the rules it keeps,
how a synth is rendered, how the audio clock is kept, and how sound is measured. The [user
guide](../../../../docs/guide/README.md)'s [Audio](../../../../docs/guide/media/audio.md),
[Synthesis](../../../../docs/guide/media/synthesis.md), and [Sound
analysis](../../../../docs/guide/media/sound-analysis.md) pages cover using it, and
[ARCHITECTURE.md](../../../ARCHITECTURE.md) where it sits and the layering rules.

## Files

| File | Role |
|---|---|
| `sound.mojo` | `Sound`, the asset: 16-bit samples behind an `ArcPointer`, loaded and saved through the compiled library, built from samples, or rendered from a synth by `Sound.synthesize` |
| `_edit.mojo` | What `Sound.join` and `Sound.mix` work out, in the compiled library: two sounds brought to one format, and added or put end to end |
| `note_frequency.mojo` | `note_frequency`, a note's pitch by its name or number |
| `audio.mojo` | `Audio`, the device: its playback slots, the public calls on a `Playback`, the synth setters, and the audio clock |
| `playback.mojo` | `Playback`, a slot's index and generation packed into one `Int` |
| `oscillator.mojo`, `envelope.mojo`, `filter.mojo`, `synth.mojo` | The parts of a synth, as values |
| `_voice.mojo` | `_Voice`, the synthesis kernel: one synth rendered a sample at a time |
| `_feed.mojo` | `_Feed` and `_feed`, the stream callback that feeds every playback |
| `microphone.mojo` | `Microphone`, the recording device and what it hears measured |
| `_tap.mojo` | `_Tap` and `_postmix`, the device's postmix callback, which counts the frames mixed and keeps the latest |
| `sound_meter.mojo` | `SoundMeter`, the trait `Audio` and `Microphone` share for measuring |
| `_listener.mojo` | `_Listener` and `_listen`, a microphone's recording stream's callback |
| `_analyser.mojo`, `_fft.mojo` | `_Ring`, the latest samples a source writes, and `_Analyser`, which measures them: level and spectrum |
| `_sdl_audio.mojo`, `_sndfile.mojo`, `_mpg123.mojo` | The SDL3, libsndfile, and libmpg123 bindings: SDL decodes WAV, libmpg123 decodes MP3, and libsndfile decodes every other format and encodes every format `Sound.save` writes |
| `_pcm.mojo` | Decoded samples turned into a `Sound`'s 16-bit ones, clipped to their range |

## Playbacks and streams

**Every playback is an SDL audio stream bound to the one device** that `Audio` opens, so SDL mixes
them. A slot (`_Slot`) holds the stream, the playback's own volume, speed, and pan, and whether it
is paused; a `Playback` names a slot by its index and generation, so a stale handle never reaches
the slot's next playback. Pausing unbinds the stream, which keeps its queued samples, and resuming
binds it again. A slot is freed when its playback is stopped, or by the next `play` once it has
played to its end.

**Every playback is fed by a stream callback, `_feed`,** from a `_Feed` on the heap: SDL calls it
when the device wants more of the stream than is queued, so a playback is fed whatever the program's
frame rate, or with no frames at all. The feed fills its `scratch`, up to 1024 frames at a time,
then gives them the playback's pan and volume and queues them as `Float32`, in stereo, or in a
sound's own channels where it has more than two:

- **A `Sound`'s frames** come from a copy of it that shares its samples, and go round again if it
  loops. After its last, a one-shot flushes the stream, so the resampler gives up what it holds
  back, and marks its feed `done`; the playback is finished once its feed is done and its stream has
  drained.
- **A `Synth`'s** are rendered as they are asked for (see [Synthesis](#synthesis)), and the feed is
  done once its envelope has faded out.

**The feed counts frames, so what happens to a playback happens on a sample.** A fade moves `gain` a
step each frame, `held` counts down to a note's release, and `ending` to the end of a `stop` with a
`fade`; the scratch is filled only as far as the next of them. The stream's own gain is the overall
volume alone. `position` is the frames fed, less those SDL says the stream still holds.

## The audio thread

`_feed`, `_postmix`, and `_listen` run on SDL's audio thread, which mixes the device. They are
compiled into the compiled library, as `create_audio_feed`, `create_audio_postmix`, and
`create_microphone_listen`, and `Audio` and `Microphone` take their addresses from it after
comparing the layout of the values they read with the library's (`create_audio_layout`), so a
program compiles none of what runs there. `Sound.synthesize` renders through the library too
(`create_sound_synthesize`). Three rules keep the callbacks safe:

- **They never raise or allocate.** An error can't unwind through C, and an allocation can block the
  thread that must deliver the next buffer in time. Everything a callback writes into is allocated
  before it is set: a feed's `scratch`, a voice's state.
- **They call SDL through function pointers** held in their state (`PutAudioStreamData`,
  `FlushAudioStream`, `MutexCall`), since a `_DLHandle` belongs to the main thread's `SDLAudio`.
- **The main thread touches their state only under a lock.** SDL runs a stream's callback with the
  stream locked, so `Audio` locks the stream (`SDLAudio.lock`) to read a feed's `done` or to change
  a playing synth. The tap has no stream, so it has a mutex of its own.

## Synthesis

**One kernel, `_Voice`, renders a synth** for both `Sound.synthesize`, which renders a whole sound
into a list, and a live synth's feed, which renders at the device's sample rate. So the tests check
the samples offline, deterministically, and a live synth plays the same ones. A sample is the
oscillator, then the filter, then the envelope:

- **The oscillator** keeps its phase from 0 to 1. Square and sawtooth round their jumps with
  PolyBLEP, so a high note doesn't alias. White noise comes from a `Random`; pink noise filters it
  with Paul Kellet's filter.
- **The filter** is a topology-preserving state-variable filter (Zavalishin's, in Andrew Simper's
  form), which stays stable while its cutoff changes every sample. Its coefficients are worked out
  again only when the cutoff or resonance changes.
- **The envelope** steps through its stages a whole number of samples each, and a release starts
  from the level the note has reached.

**Live settings glide.** `voice.synth` holds the settings asked for; the frequency, amplitude,
cutoff, and resonance the voice renders with move towards them by a one-pole smoothing with a 5 ms
time constant, so a setting changed every frame neither clicks nor zippers. The phase carries over a
change of frequency or waveform. A new envelope keeps the note as far through its stage as it was,
and what the level would jump by, `offset`, fades away at the same rate.

## The audio clock

`_Tap` is the device's postmix callback's state: SDL calls `_postmix` with each buffer it has mixed,
and it adds the buffer's frames to `frames`, under the tap's mutex. `Audio.time()` reads it, divided
by the device's sample rate.

**A playback started `at=` a time** carries the device frame it starts at. At its first request, its
feed reads the tap's frame count, without the mutex, since a stream's callback and the postmix run
on the same audio thread, and works out how much silence to queue first: the frames still to go,
converted to the stream's own rate and speed. A release `at=` a time is worked out the same way, but
again at each request, so it keeps its time through a pause or a change of speed; the frames already
in the stream, ahead of the next one fed, are taken off.

## Recording

A `Microphone`'s recording is an SDL audio stream bound to no device, which only holds what it is
given. `_listen` puts each chunk it takes into it, as well as into the ring, and SDL grows it, so
the callback allocates nothing of its own and a recording has no set length. `stop_recording` takes
the stream out of the listener, under the lock, and reads it all back as 16-bit samples.

## Measuring sound

**Every source keeps its latest samples in a `_Ring`,** 2048 of them, mono, written on the audio
thread: the tap writes the device's mix, each playback's feed writes what it queues, and a
microphone's listener writes what it records. Each is written under the lock the main thread reads
it under: the tap's mutex, or the stream's lock.

**The main thread measures a copy.** An `_Analyser` copies a ring, under its lock, scaled by the
playback's volume where it is one playback's, and then works out, without the lock:

- **The level:** the root mean square of the last 1024 samples.
- **The spectrum:** a Hann-windowed 2048-point FFT (`_FFT`, radix 2, with its tables worked out
  once), gathered into bands spaced logarithmically from 20 Hz to 20 kHz, or half the sample rate. A
  band takes the strongest bin in it, or, narrower than a bin, the bin its middle falls in. Its
  magnitude is scaled so a full-scale sine is 0 dB, and mapped from -90 dB, `0.0`, to -10 dB, `1.0`.

Both are smoothed by a half-life in the source's own samples (`written`), so the smoothing doesn't
depend on the frame rate, and `animation` stays the only package that reads the run clock. The
measuring runs in the compiled library (`create_analyser_level` and `create_analyser_spectrum`), so
a program compiles none of the FFT. A playback's analyser is made the first time it is asked for.
