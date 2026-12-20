# Microphone

```mojo
struct Microphone
```

The computer's microphone, listened to: how loud it is, and how strong each pitch in it is, for visuals that react to a voice, a clap, or music in the room.

Build one in `__init__` and keep it as a field; it listens from then on,
on SDL's audio thread, whatever the frame rate. `level()` and
`spectrum()` measure the latest sound, as `Audio`'s do for what plays.
Where no recording device can be opened, it hears silence rather than
raising, so the program still runs; on macOS, the system asks the person
running the program for permission to use the microphone the first
time.

Implements `Deinitable`, `Movable`.

## Constructors

```mojo
@staticmethod
def __init__(out self) raises
```

## Methods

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
