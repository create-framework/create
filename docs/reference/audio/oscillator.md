# Oscillator

```mojo
struct Oscillator
```

The source of a synthesised sound: a waveform repeating at a `frequency`, or noise. It is where a `Synth` starts, and converts to one, so `audio.play(Oscillator.sine(440))` plays a tone.

| Oscillator | Sounds |
|---|---|
| `sine` | Pure and soft, a single pitch with nothing above it |
| `square` | Hollow and buzzy, as in old video games |
| `triangle` | Between sine and square, like a soft flute |
| `sawtooth` | Bright and brassy, the usual start of a synth lead or bass |
| `white_noise` | A hiss, every pitch at once, for wind or a snare |
| `pink_noise` | A deeper rush, like rain or the sea, weaker in the highs |

The `frequency` is in hertz, repeats a second: 440 is the A above middle
C, and doubling it plays an octave higher. The `amplitude` is how far the
wave swings, `1.0` from `-1.0` to `1.0`. Square and sawtooth are
band-limited, so a high note doesn't alias into notes that aren't there.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constructors

### `sine`

```mojo
@staticmethod
def sine(frequency: Number, amplitude: Number = 1) -> Self
```

A sine wave at `frequency` hertz. The program stops unless `frequency` is finite and more than 0 and `amplitude` is finite and 0 or more.

### `square`

```mojo
@staticmethod
def square(frequency: Number, amplitude: Number = 1) -> Self
```

A square wave at `frequency` hertz, half the time up and half down. The program stops unless `frequency` is finite and more than 0 and `amplitude` is finite and 0 or more.

### `triangle`

```mojo
@staticmethod
def triangle(frequency: Number, amplitude: Number = 1) -> Self
```

A triangle wave at `frequency` hertz, rising and falling in straight lines. The program stops unless `frequency` is finite and more than 0 and `amplitude` is finite and 0 or more.

### `sawtooth`

```mojo
@staticmethod
def sawtooth(frequency: Number, amplitude: Number = 1) -> Self
```

A sawtooth wave at `frequency` hertz, rising in a straight line and dropping at once. The program stops unless `frequency` is finite and more than 0 and `amplitude` is finite and 0 or more.

### `white_noise`

```mojo
@staticmethod
def white_noise(amplitude: Number = 1) -> Self
```

White noise: random samples, every pitch equally loud. The program stops unless `amplitude` is finite and 0 or more.

### `pink_noise`

```mojo
@staticmethod
def pink_noise(amplitude: Number = 1) -> Self
```

Pink noise: white noise filtered so each octave is as loud as the next, which sounds deeper and more even. The program stops unless `amplitude` is finite and 0 or more.

## Methods

### `frequency`

```mojo
def frequency(self) -> Float64
```

The frequency, in hertz; `0.0` for noise, which has none.

### `amplitude`

```mojo
def amplitude(self) -> Float64
```

How far the wave swings either side of 0, `1.0` unless set.

### `with`

```mojo
def with(
    self,
    *,
    frequency: OptionalNumber = None,
    amplitude: OptionalNumber = None,
) -> Self
```

This oscillator with another `frequency` or `amplitude`, the same waveform. A part left out keeps its value. The program stops unless a `frequency` given is finite and more than 0, and an `amplitude` finite and 0 or more. Noise has no frequency, so one given to it is ignored.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
