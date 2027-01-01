# Synth

```mojo
struct Synth
```

A synthesised sound, built from parts: an `oscillator` makes the wave, a `filter` shapes its tone, and an `envelope` shapes its volume over the note. Play one live with `audio.play(synth)`, or render it into a `Sound` with `Sound.synthesize(synth, hold)`.

The parts are given in the order the sound passes through them:

```mojo
var bass = Synth(
    Oscillator.sawtooth(55),
    Filter.low_pass(400),
    Envelope(decay=0.2, sustain=0.5),
)
var brighter = bass.with(filter=Filter.low_pass(1200))
```

An `Oscillator` converts to a `Synth` of just that oscillator, with no
filter and the default envelope, so either
can be passed where a `Synth` is taken. A value: changing a field of one
changes nothing already playing; `audio`'s setters change a playing synth.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `oscillator: Oscillator`: Makes the wave.
- `filter: Filter`: Shapes the tone, after the oscillator: `Filter.NONE` unless set.
- `envelope: Envelope`: Shapes the volume over the note: a 5 ms fade in and out unless set.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    oscillator: Oscillator,
    filter: Filter = Filter.NONE,
    envelope: Envelope = Envelope(Number(0.0050000000000000001), Number(0), Number(1), Number(0.0050000000000000001)),
)
```

## Methods

### `with`

```mojo
def with(
    self,
    *,
    oscillator: Optional[Oscillator] = None,
    filter: Optional[Filter] = None,
    envelope: Optional[Envelope] = None,
) -> Self
```

This synth with some of its parts changed; a part left out keeps its value.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
