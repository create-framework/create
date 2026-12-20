# Envelope

```mojo
struct Envelope
```

How a synth's volume rises and falls over a note, in four stages.

The stages are known by their initials, ADSR:

1. **Attack:** from silence up to full volume, over `attack` seconds.
2. **Decay:** down to the `sustain` level, over `decay` seconds.
3. **Sustain:** held at `sustain`, from `0.0` to `1.0`, for as long as the
   note is held.
4. **Release:** down to silence, over `release` seconds, once the note is
   let go: by `audio.release(playback)`, or at the end of the duration
   given to `Sound.synthesize`.

A note whose `sustain` is `0.0` fades out at the end of its decay without
being let go, like a plucked string or a drum. The default, `Envelope()`,
fades in and out over 5 ms and holds full volume between, so a synth
starts and stops without a click.

The program stops unless each time is finite and 0 or more, and `sustain` is from 0
to 1.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    attack: Number = SIMD(0.0050000000000000001),
    decay: Number = SIMD(0),
    sustain: Number = SIMD(1),
    release: Number = SIMD(0.0050000000000000001),
)
```

## Methods

### `attack`

```mojo
def attack(self) -> Float64
```

The seconds from silence to full volume.

### `decay`

```mojo
def decay(self) -> Float64
```

The seconds from full volume down to the sustain level.

### `sustain`

```mojo
def sustain(self) -> Float64
```

The level held while the note is, from `0.0` to `1.0`.

### `release`

```mojo
def release(self) -> Float64
```

The seconds from the note's level down to silence, once let go.

### `with`

```mojo
def with(
    self,
    *,
    attack: OptionalNumber = None,
    decay: OptionalNumber = None,
    sustain: OptionalNumber = None,
    release: OptionalNumber = None,
) -> Self
```

This envelope with some of its stages changed; a stage left out keeps its value. The program stops as the constructor does.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
