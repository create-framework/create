# `create.audio` internals

`create.audio` loads, synthesises, and plays sound. This page is for working on the package: how a
playback is fed on SDL's audio thread, what code runs there and the rules it keeps, how a synth is
rendered, and how the audio clock is kept. The [user guide](../../../../docs/guide/README.md)'s
[Audio](../../../../docs/guide/media/audio.md) and
[Synthesis](../../../../docs/guide/media/synthesis.md) pages cover using it, and
[ARCHITECTURE.md](../../../ARCHITECTURE.md) where it sits and the layering rules.

## Files

| File | Role |
|---|---|
| `sound.mojo` | `Sound`, the asset: 16-bit samples behind an `ArcPointer`, loaded through the compiled library, built from samples, or rendered from a synth by `Sound.synthesize` |
| `audio.mojo` | `Audio`, the device: its playback slots, the public calls on a `Playback`, the synth setters, and the audio clock |
| `playback.mojo` | `Playback`, a slot's index and generation packed into one `Int` |
| `oscillator.mojo`, `envelope.mojo`, `filter.mojo`, `synth.mojo` | The parts of a synth, as values |
| `_voice.mojo` | `_Voice`, the synthesis kernel: one synth rendered a sample at a time |
| `_feed.mojo` | `_Feed` and `_feed`, the stream callback that feeds every playback |
| `_tap.mojo` | `_Tap` and `_postmix`, the device's postmix callback, which counts the frames mixed |
| `_sdl_audio.mojo`, `_sndfile.mojo` | The SDL3 and libsndfile bindings |

## Playbacks and streams

**Every playback is an SDL audio stream bound to the one device** that `Audio` opens, so SDL mixes
them. A slot (`_Slot`) holds the stream, the playback's own volume and speed, and whether it is
paused; a `Playback` names a slot by its index and generation, so a stale handle never reaches the
slot's next playback. Pausing unbinds the stream, which keeps its queued samples, and resuming binds
it again. A slot is freed when its playback is stopped, or by the next `play` once it has played to
its end.

**Every playback is fed by a stream callback, `_feed`,** from a `_Feed` on the heap: SDL calls it
when the device wants more of the stream than is queued, so a playback is fed whatever the program's
frame rate, or with no frames at all. A playback of a `Sound` queues the sound's own samples, from a
copy that shares them, and goes round again if it loops. A one-shot flushes the stream after its
last sample, so the resampler gives up what it holds back, and marks its feed `done`; the playback
is finished once its feed is done and its stream has drained. A playback of a `Synth` renders its
samples as they are asked for (see [Synthesis](#synthesis)), and is done once its envelope has faded
out.

## The audio thread

`_feed` and `_postmix` run on SDL's audio thread, which mixes the device. They are compiled into the
compiled library, as `create_audio_feed` and `create_audio_postmix`, and `Audio` takes their
addresses from it after comparing the layout of `_Feed`, `_Tap`, and `Synth` with the library's
(`create_audio_layout`), so a program compiles none of what runs there. `Sound.synthesize` renders
through the library too (`create_sound_synthesize`). Three rules keep the callbacks safe:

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
into a list, and a live synth's feed, which renders into its `scratch` and queues it as mono
`Float32` at the device's sample rate. So the tests check the samples offline, deterministically,
and a live synth plays the same ones. A sample is the oscillator, then the filter, then the
envelope:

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
change of frequency or waveform.

## The audio clock

`_Tap` is the device's postmix callback's state: SDL calls `_postmix` with each buffer it has mixed,
and it adds the buffer's frames to `frames`, under the tap's mutex. `Audio.time()` reads it, divided
by the device's sample rate.

**A playback started `at=` a time** carries the device frame it starts at. At its first request, its
feed reads the tap's frame count, without the mutex, since a stream's callback and the postmix run
on the same audio thread, and works out how much silence to queue first: the frames still to go,
converted to the stream's own rate and speed. Silence is queued from the zeroed `scratch`.
