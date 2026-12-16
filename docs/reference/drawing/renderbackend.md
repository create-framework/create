# RenderBackend

```mojo
struct RenderBackend
```

Which renderer draws a run's frames: `run`'s and `run_headless`'s `backend`.

Fixed for the run. Both draw the same frame, apart from tiny differences
along antialiased edges. Compare backends with `==`. The command line
can choose it, `--gpu` or `--cpu`, through `RunSettings.from_arguments`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `CPU = RenderBackend(Int(0))`: Create's own rasteriser, on the CPU. The default.
- `GPU = RenderBackend(Int(1))`: OpenGL 3.3.

## Fields

- `value: Int`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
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
