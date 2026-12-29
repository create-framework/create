# Filter

```mojo
struct Filter
```

What a synth lets through of its oscillator's sound, by pitch.

| Filter | Lets through |
|---|---|
| `Filter.low_pass(cutoff)` | What is below `cutoff` hertz, so the sound is darker, muffled as through a wall |
| `Filter.high_pass(cutoff)` | What is above `cutoff` hertz, so the sound is thinner, as through a telephone |
| `Filter.NONE` | Everything, the default |

Both fall away gradually past the cutoff, by 12 dB an octave. The
`resonance` boosts the pitches around the cutoff: `0.707`, the default,
boosts nothing, and higher values give the sharp, singing tone of a
synthesiser sweeping its filter. A cutoff above half the sample rate is
held just below it, the highest pitch the samples can hold.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `NONE = Filter(_kind=Int(0), _cutoff=SIMD(0), _resonance=SIMD(0.70699999999999996))`: No filter: the oscillator's sound passes unchanged.

## Constructors

### `low_pass`

```mojo
@staticmethod
def low_pass(cutoff: Number, resonance: Number = 0.70699999999999996) -> Self
```

A filter letting through what is below `cutoff` hertz. The program stops unless `cutoff` and `resonance` are finite and more than 0.

### `high_pass`

```mojo
@staticmethod
def high_pass(cutoff: Number, resonance: Number = 0.70699999999999996) -> Self
```

A filter letting through what is above `cutoff` hertz. The program stops unless `cutoff` and `resonance` are finite and more than 0.

## Methods

### `cutoff`

```mojo
def cutoff(self) -> Float64
```

The pitch, in hertz, where the filter starts to cut; `0.0` for `Filter.NONE`.

### `resonance`

```mojo
def resonance(self) -> Float64
```

How much the pitches around the cutoff are boosted, `0.707` unless set.

### `with`

```mojo
def with(
    self,
    *,
    cutoff: OptionalNumber = None,
    resonance: OptionalNumber = None,
) -> Self
```

This filter with another `cutoff` or `resonance`; a part left out keeps its value. `Filter.NONE` stays no filter. The program stops unless a part given is finite and more than 0.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
