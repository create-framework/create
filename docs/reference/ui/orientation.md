# Orientation

```mojo
struct Orientation
```

Which way a `Panel` lays out the widgets a `UI` places in it.

- `VERTICAL` stacks them one under the other, from the top down, as a
  `Column` does. A panel is vertical unless told otherwise.
- `HORIZONTAL` sets them side by side, from the left, as a `Row` does.

```mojo
# In `__init__`, building the `ui` field: a toolbar.
var toolbar = ui.add(Panel(orientation=Orientation.HORIZONTAL))
var open = ui.add(Button("Open"), toolbar)
var save = ui.add(Button("Save"), toolbar)
```

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `VERTICAL = Orientation(Int(0))`
- `HORIZONTAL = Orientation(Int(1))`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

The orientation numbered `value`, from 0 to 1 in the order of the constants, such as to step through them all. Any other number stops the program.

## Methods

### `value`

```mojo
def value(self) -> Int
```

The orientation's number, which `Orientation(value)` turns back into it.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
