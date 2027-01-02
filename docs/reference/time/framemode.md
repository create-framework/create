# FrameMode

```mojo
struct FrameMode
```

When the loop runs a frame: every frame, or only when something happens. Set with `app.time.set_frame_mode(mode)` and read with `app.time.frame_mode()`.

`CONTINUOUS` is the default. Compare modes with `==`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `CONTINUOUS = FrameMode(Int(0))`: A frame every frame, at the display's pace or the frame-rate cap, whether anything changed or not: for a game, or anything that moves all the time.
- `ON_DEMAND = FrameMode(Int(1))`: A frame only when something happens: a key, the mouse, a gamepad, the window, `app.time.request_frame()`, or a change of the design size, autoscale, or pixel density. While nothing happens, the program uses no CPU or GPU. A frame whose `update` draws nothing keeps the last image on screen. For a tool, a still picture, or a visualisation that changes only when the user does something.

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

The mode numbered `value`, from 0 to 1 in the order of the constants, such as to step through them all. Any other number stops the program.

## Methods

### `value`

```mojo
def value(self) -> Int
```

The mode's number, which `FrameMode(value)` turns back into it.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
