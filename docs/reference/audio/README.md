# create.audio

Sound: `Sound` (the asset), `Audio` (the playback device), `Playback` (one playback), `Microphone` (the recording device), `SoundMeter` (what measures sound), and the parts a sound is synthesised from: `Synth` and its `Oscillator`, `Filter`, and `Envelope`, with `note_frequency` for the pitch.

## Types

| Type | Description |
|---|---|
| [`Sound`](sound.md) | Decoded samples, the asset, not a playing playback: 16-bit integers, channels interleaved, whatever the file held. |
| [`Audio`](audio.md) | Program-owned playback device. Construct once, hold as a Program field, call `play` from `update`. Where no audio device can be opened, it plays silently rather than raising, and `is_connected` is false. |
| [`Playback`](playback.md) | One playback of a `Sound` or a `Synth`, as `audio.play` and `audio.loop` return it: the handle `stop`, `release`, `pause`, `resume`, `volume`, `pan`, `speed`, `position`, `is_playing`, `is_waiting`, and `is_paused` take. |
| [`Oscillator`](oscillator.md) | The source of a synthesised sound: a waveform repeating at a `frequency`, or noise. It is where a `Synth` starts, and converts to one, so `audio.play(Oscillator.sine(440))` plays a tone. |
| [`Synth`](synth.md) | A synthesised sound, built from parts: an `oscillator` makes the wave, a `filter` shapes its tone, and an `envelope` shapes its volume over the note. Play one live with `audio.play(synth)`, or render it into a `Sound` with `Sound.synthesize(synth, hold)`. |
| [`Envelope`](envelope.md) | How a synth's volume rises and falls over a note, in four stages. |
| [`Filter`](filter.md) | What a synth lets through of its oscillator's sound, by pitch. |
| [`Microphone`](microphone.md) | The computer's microphone, listened to: how loud it is, and how strong each pitch in it is, for visuals that react to a voice, a clap, or music in the room. It can also record what it hears, as a `Sound`. |

## Traits

| Trait | Description |
|---|---|
| [`SoundMeter`](soundmeter.md) | Something that measures sound as it is heard: `Audio`, for what plays, and `Microphone`, for what it hears. |

## Functions

| Function | Description |
|---|---|
| [`note_frequency`](note_frequency.md) | The frequency, in hertz, of the note with a MIDI `number`, which counts semitones. |
