# Microphone

```mojo
struct Microphone
```

The computer's microphone, listened to: how loud it is, and how strong each pitch in it is, for visuals that react to a voice, a clap, or music in the room. It can also record what it hears, as a `Sound`.

Build one in `__init__` and keep it as a field; it listens from then on,
on SDL's audio thread, whatever the frame rate. `level()` and
`spectrum()` measure the latest sound, as `Audio`'s do for what plays.
Where no recording device can be opened, it hears silence rather than
raising, so the program still runs, and `is_connected` is false. On macOS,
the system asks the person
running the program for permission to use the microphone the first
time.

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

Whether it listens to a real microphone: false where none could be opened when this `Microphone` was built, so it hears only silence. A microphone the system doesn't let the program hear still counts as connected.

### `start_recording`

```mojo
def start_recording(mut self) raises
```

Keep everything heard from now on, until `stop_recording` gives it as a `Sound`.

```mojo
# In `update`, with `microphone: Microphone` and `voice: Sound` fields:
if app.input.just_pressed(Key.R):
    self.microphone.start_recording()
if app.input.just_released(Key.R):
    self.voice = self.microphone.stop_recording()
```

It records whatever the frame rate, and takes about 12 MB of memory a
minute. A recording already being made is dropped, and a new one
started. Raises if there is no memory for one.

### `stop_recording`

```mojo
def stop_recording(mut self) -> Sound
```

End the recording being made, and return it: mono, at 48,000 samples a second. It is empty, lasting 0 seconds, if none was being made, or there is no microphone to hear.

### `is_recording`

```mojo
def is_recording(self) -> Bool
```

Whether a recording started by `start_recording` is being made.

### `level`

```mojo
def level(mut self) -> Float64
```

How loud the microphone is, from `0.0`, silent, to `1.0`: the root mean square of about the last 20 ms, as `Audio.level()` measures. Smoothed over time, as `set_smoothing` sets.

### `spectrum`

```mojo
def spectrum(mut self, bands: Int = Int(64)) -> List[Float64]
```

How strong each pitch is in what the microphone hears: `bands` numbers from the lowest pitches to the highest, each from `0.0` to `1.0`, spaced and measured as `Audio.spectrum()`'s are. The program stops unless `bands` is more than 0.

### `smoothing`

```mojo
def smoothing(self) -> Float64
```

How smoothly `level` and `spectrum` follow the sound: the seconds a reading takes to move half way to a new one, `0.05` unless set.

### `set_smoothing`

```mojo
def set_smoothing(mut self, half_life: Number)
```

Set how smoothly `level` and `spectrum` follow the sound, as the seconds a reading takes to move half way to a new one. The program stops unless `half_life` is 0 or more.
