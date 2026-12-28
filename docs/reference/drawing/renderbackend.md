# RenderBackend

```mojo
struct RenderBackend
```

Which renderer draws a run's frames: `run`'s and `run_headless`'s `backend`.

Fixed for the run. Both draw the same frame, apart from tiny differences
along antialiased edges. `AUTO` picks one of the two as the run starts,
and `Window.main().backend()` says which. Compare backends with `==`. The
command line can choose it, `--gpu` or `--cpu`, through
`RunSettings.from_arguments`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `CPU = RenderBackend(Int(0))`: Create's own rasteriser, on the CPU.
- `GPU = RenderBackend(Int(1))`: The graphics card, through Vulkan on Linux and Metal on macOS. A run raises where neither is available.
- `AUTO = RenderBackend(Int(2))`: `GPU` where the machine has a graphics card that can draw the frames, and `CPU` elsewhere: where Vulkan or Metal isn't available, or its driver draws on the CPU itself, which is slower than Create's own rasteriser. Without a window it is `CPU`, so a headless run draws the same pixels on every machine. The default.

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
