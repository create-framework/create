# WindowMode

```mojo
struct WindowMode
```

How the window presents itself: `run`'s `mode`, and read with `app.window.mode()`.

`WINDOWED` is the default. Compare modes with `==`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `WINDOWED = WindowMode(Int(0))`: An ordinary decorated window of the design size.
- `FULLSCREEN = WindowMode(Int(1))`: The whole display, with the design scaled onto it.
- `BORDERLESS = WindowMode(Int(2))`: A window of the design size with no title bar or border.
- `MAXIMIZED = WindowMode(Int(3))`: A decorated window filling the display's work area, with the design scaled onto it.

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

The mode numbered `value`, from 0 to 3 in the order of the constants, such as to step through them all. Any other number stops the program.

## Methods

### `value`

```mojo
def value(self) -> Int
```

The mode's number, which `WindowMode(value)` turns back into it.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
