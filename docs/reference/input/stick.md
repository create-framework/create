# Stick

```mojo
struct Stick
```

One of a gamepad's two sticks, for `Input.bind_vector`: the stick whose position the action reads, as `Input.gamepad_left_stick` and `gamepad_right_stick` do.

`from_name` maps a stick's name (`"left"`, `"right"`) to it, for a
binding read from a file.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `LEFT = Stick(Int(0))`
- `RIGHT = Stick(Int(1))`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

The stick numbered `value`, from 0 to 1 in the order of the constants, such as to step through them all. Any other number stops the program.

## Methods

### `value`

```mojo
def value(self) -> Int
```

The stick's number, which `Stick(value)` turns back into it.

### `from_name`

```mojo
@staticmethod
def from_name(name: String) -> Optional[Self]
```

The stick whose constant is `name`, case folded: `"left"` or `"right"`. `None` for an unknown name.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
