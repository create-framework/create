# Synth

```mojo
struct Synth
```

A synthesised sound, built from parts: an `oscillator` makes the wave, a `filter` shapes its tone, and an `envelope` shapes its volume over the note. Play one live with `audio.play(synth)`, or render it into a `Sound` with `Sound.synthesize(synth, duration)`.

An `Oscillator` converts to a `Synth` of just that oscillator, with the
default envelope and no filter, so either
can be passed where a `Synth` is taken. A value: changing a field of one
changes nothing already playing; `audio`'s setters change a playing synth.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `oscillator: Oscillator`: Makes the wave.
- `envelope: Envelope`: Shapes the volume over the note: a 5 ms fade in and out unless set.
- `filter: Filter`: Shapes the tone, after the oscillator: `Filter.NONE` unless set.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    oscillator: Oscillator,
    envelope: Envelope = Envelope(Number(SIMD(0.0050000000000000001)), Number(SIMD(0)), Number(SIMD(1)), Number(SIMD(0.0050000000000000001))),
    filter: Filter = Filter.NONE,
)
```

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
