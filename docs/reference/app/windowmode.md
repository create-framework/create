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

## Fields

- `value: Int`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

## Methods

### `from_name`

```mojo
@staticmethod
def from_name(name: String) -> Optional[Self]
```

The mode whose constant is `name`, in upper or lower case: `"fullscreen"`, `"borderless"`. `None` for an unknown name: for a setting read from a file, where a misspelled constant would have failed to compile.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
