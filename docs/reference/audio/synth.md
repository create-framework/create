# Synth

```mojo
struct Synth
```

A synthesised sound, built from parts: an `oscillator` makes the wave. Play one live with `audio.play(synth)`, or render it into a `Sound` with `Sound.synthesize(synth, duration)`.

An `Oscillator` converts to a `Synth` of just that oscillator, so either
can be passed where a `Synth` is taken. A value: changing a field of one
changes nothing already playing; `audio`'s setters change a playing synth.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `oscillator: Oscillator`: Makes the wave.

## Constructors

```mojo
@staticmethod
def __init__(out self, oscillator: Oscillator)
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
