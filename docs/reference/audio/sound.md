# Sound

```mojo
struct Sound
```

Decoded samples, the asset, not a playing playback: 16-bit integers, channels interleaved, whatever the file held.

Decoding happens once, at load; `Audio.play` reads the samples without
touching the file again. Copying one is cheap, like copying an `Image`:
the copies share the samples, and so does every playback playing it.

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`.

## Constructors

### `load`

```mojo
@staticmethod
def load(path: String) raises -> Self
```

Load a WAV, OGG, FLAC, or MP3 file. Dispatches on the file's magic bytes, not its extension: `RIFF` (WAV) decodes via the zero-dependency `SDL_LoadWAV` path, MP3 via `libmpg123`, and everything else via `libsndfile`. Raises, naming `path`, when the file can't be read or holds no samples.

A relative `path` is resolved against the directory of the calling
source file, not the working directory, as `Image.load`'s is.

### `synthesize`

```mojo
@staticmethod
def synthesize(synth: Synth, hold: Number, sample_rate: Int = Int(44100)) -> Self
```

`synth` rendered into a mono sound at `sample_rate` samples a second, for a sound effect made without a file: `Sound.synthesize(Oscillator.square(220), hold=0.2)`. The note is held for `hold` seconds and then let go, as `audio.play(synth, hold=...)` plays it, so the sound's `duration()` is `hold` and the envelope's release; it ends sooner if the envelope fades out by itself first, as one with a `sustain` of 0 does. Noise differs each time it is rendered.

The program stops unless `hold` is finite and 0 or more, and
`sample_rate` is more than 0.

### `from_samples`

```mojo
@staticmethod
def from_samples(
    samples: List[Float64],
    channels: Int = Int(1),
    sample_rate: Int = Int(44100),
) -> Self
```

A sound of `samples`, from `-1.0` to `1.0`, such as a synthesized waveform. With more than one channel they interleave, a sample of each channel to a frame: left, right, left, right for stereo. A sample outside the range is clipped to it, and NaN is silent.

The program stops unless `channels` and `sample_rate` are more
than 0 and `samples` holds whole frames.

## Methods

### `channels`

```mojo
def channels(self) -> Int
```

How many channels the samples interleave: 1 mono, 2 stereo.

### `sample_rate`

```mojo
def sample_rate(self) -> Int
```

Samples per second, per channel.

### `frame_count`

```mojo
def frame_count(self) -> Int
```

How many frames the sound holds: one sample of every channel.

### `duration`

```mojo
def duration(self) -> Float64
```

How long the sound plays, in seconds.

### `sample`

```mojo
def sample(self, frame: Int, channel: Int = Int(0)) -> Float64
```

The sample of `channel` in `frame`, from `-1.0` to `1.0`, as `from_samples` takes them. Outside the sound it is `0.0`, silence.

### `crop`

```mojo
def crop(self, start: Number = 0, end: OptionalNumber = None) -> Self
```

The part of the sound from `start` to `end` seconds in, or to its end if `end` is left out, as a new sound.

```mojo
# In `__init__`: one word of a recording.
var hello = Sound.load("speech.wav").crop(1.2, 1.9)
```

Only the part inside the sound is kept, so an `end` past its own is
its end, and a part wholly outside it is empty. Cut in the middle of
a wave, a sound can click. The program stops unless `start` is
finite and 0 or more, and `end` is `start` or more.

### `join`

```mojo
def join(self, other: Self) -> Self
```

This sound with `other` after it, as a new sound. Two sounds of different kinds join too: the new one has as many channels as the one with more, and the higher of their sample rates.

### `mix`

```mojo
def mix(self, other: Self, at: Number = 0, volume: Number = 1) -> Self
```

This sound and `other` playing together, as a new sound, with `other` starting `at` seconds in, at `volume`.

```mojo
# In `__init__`: a drum hit with a quieter echo half a second later.
var echoed = hit.mix(hit, at=0.5, volume=0.4)
```

The new sound lasts until both have ended. Where the two together are
louder than a sample can hold, they are clipped, which sounds harsh:
mix in quieter sounds to leave room. The sounds may differ in kind, as
for `join`. The program stops unless `at` and `volume` are finite and
0 or more.

### `save`

```mojo
def save(self, path: String) raises
```

Save the sound to a file, replacing anything there, in the format the file's extension names, in any case: WAV (`.wav`) or FLAC (`.flac`) keep every sample as it is, and OGG (`.ogg`) or MP3 (`.mp3`) make a smaller file that loses a little of the sound.

```mojo
sound.save(save_path("my-game", "recording.wav"))
```

The save happens whole or not at all, as `save_text`'s does: a crash
or a power cut during the save leaves the old file as it was. A
missing folder on the way is created. A relative `path` is resolved
against the directory of the calling source file, as `load`'s is. A
file that can't be written raises, naming the file, and so does a
sound the format can't hold, such as MP3 at a sample rate it has no
place for.

The program stops unless `path` ends in `.wav`, `.flac`, `.ogg`, or
`.mp3`.
