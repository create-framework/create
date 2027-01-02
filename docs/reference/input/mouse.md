# Mouse

```mojo
struct Mouse
```

A mouse button, for `Input.is_pressed`/`just_pressed`/`just_released`.

Matches SDL's own button numbering, not named after it: `BACK`/`FORWARD`
are the side thumb buttons (SDL's X1/X2), named for what a mouse driver
or browser calls them, not SDL's internal label, since nobody looks at
their mouse and thinks "that's my X1 button."

A wrapped button number rather than a bare `Int`, like `Key`, so a stray
number cannot be passed where a button is expected: the numbering is not
what anyone guesses (`RIGHT` is 3, not 2). `Mouse(n)` names a
button past `FORWARD` on a mouse that has one.

The wheel is a button too, one for each way it turns: `WHEEL_UP`,
`WHEEL_DOWN`, `WHEEL_LEFT`, and `WHEEL_RIGHT`. Each goes down and comes up
again in the frame the wheel turns a whole notch, so it is pressed but
never held. Bound to an axis or a vector, it pulls by how far the wheel
turned.

`NONE` is no button, what `Input.mouse_button()` reads before any press;
it is never down.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `NONE = Mouse(Int(0))`
- `LEFT = Mouse(Int(1))`
- `MIDDLE = Mouse(Int(2))`
- `RIGHT = Mouse(Int(3))`
- `BACK = Mouse(Int(4))`
- `FORWARD = Mouse(Int(5))`
- `WHEEL_UP = Mouse(Int(-1))`: The wheel turned away from the user: `mouse_wheel.y` above 0.
- `WHEEL_DOWN = Mouse(Int(-2))`
- `WHEEL_LEFT = Mouse(Int(-3))`: The wheel tilted left, or a trackpad scrolled left.
- `WHEEL_RIGHT = Mouse(Int(-4))`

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

The button whose constant is `name`, case folded: `"left"`, `"right"`, `"back"`. A button without a constant is its number, as `name` gives it: `"button_8"`. `None` for an unknown name: for a binding read from a file, where a misspelled constant would have failed to compile.

### `name`

```mojo
def name(self) -> String
```

The button's name, for saving: its constant's in lower case, or its number for a button without one, such as `"button_8"`. `from_name` reads it back.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
