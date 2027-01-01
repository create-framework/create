# ColorRole

```mojo
struct ColorRole
```

A colour named by what it is for, such as `ColorRole.PRIMARY`, rather than by its channels: the colour scheme in use decides which colour it is.

A `Style` takes a role wherever it takes a colour, so a look can be
written once and follow the scheme:

```mojo
# In `__init__`, building the `banner` field: a strip in the scheme's
# primary colour, whichever scheme is in use.
var banner = Style(
    fill=ColorRole.PRIMARY, text_color=ColorRole.ON_PRIMARY
)
```

The role takes its colour from the colour scheme in use: on the canvas,
from `canvas.color_scheme()`, again whenever `canvas.set_color_scheme`
changes it, so what is drawn after a change is in the new scheme's
colour; on a widget styled with it, from the `UI`'s scheme. There is a role for each of
`ColorScheme`'s colours, named as its field is, in capitals:
`ColorRole.SURFACE_CONTAINER` is `scheme.surface_container`.

A role can be translucent, whichever colour the scheme gives it:
`ColorRole.PRIMARY.with(alpha=128)`, or `with_opacity(0.5)`, as for a
`Color`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `PRIMARY = ColorRole(Int(0))`
- `ON_PRIMARY = ColorRole(Int(1))`
- `PRIMARY_CONTAINER = ColorRole(Int(2))`
- `ON_PRIMARY_CONTAINER = ColorRole(Int(3))`
- `SECONDARY = ColorRole(Int(4))`
- `ON_SECONDARY = ColorRole(Int(5))`
- `SECONDARY_CONTAINER = ColorRole(Int(6))`
- `ON_SECONDARY_CONTAINER = ColorRole(Int(7))`
- `TERTIARY = ColorRole(Int(8))`
- `ON_TERTIARY = ColorRole(Int(9))`
- `TERTIARY_CONTAINER = ColorRole(Int(10))`
- `ON_TERTIARY_CONTAINER = ColorRole(Int(11))`
- `ERROR = ColorRole(Int(12))`
- `ON_ERROR = ColorRole(Int(13))`
- `ERROR_CONTAINER = ColorRole(Int(14))`
- `ON_ERROR_CONTAINER = ColorRole(Int(15))`
- `SURFACE = ColorRole(Int(16))`
- `SURFACE_DIM = ColorRole(Int(17))`
- `SURFACE_BRIGHT = ColorRole(Int(18))`
- `ON_SURFACE = ColorRole(Int(19))`
- `ON_SURFACE_VARIANT = ColorRole(Int(20))`
- `SURFACE_CONTAINER_LOWEST = ColorRole(Int(21))`
- `SURFACE_CONTAINER_LOW = ColorRole(Int(22))`
- `SURFACE_CONTAINER = ColorRole(Int(23))`
- `SURFACE_CONTAINER_HIGH = ColorRole(Int(24))`
- `SURFACE_CONTAINER_HIGHEST = ColorRole(Int(25))`
- `OUTLINE = ColorRole(Int(26))`
- `OUTLINE_VARIANT = ColorRole(Int(27))`
- `BACKGROUND = ColorRole(Int(28))`
- `ON_BACKGROUND = ColorRole(Int(29))`
- `SURFACE_RAISED = ColorRole(Int(30))`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

The role numbered `value`, from 0 to 30 in the order of the constants, such as to show them all. Any other number stops the program.

## Methods

### `value`

```mojo
def value(self) -> Int
```

The role's number, which `ColorRole(value)` turns back into it, without the alpha it was given.

### `with`

```mojo
def with(self, *, alpha: OptionalNumber = None) -> Self
```

This role with its colour's alpha changed, from 0 (invisible) to 255 (opaque): `ColorRole.PRIMARY.with(alpha=128)` is the scheme's primary colour, half transparent.

The alpha is rounded to a whole number and kept from 0 to 255. It is
not a fraction: `with_opacity(0.5)` takes one from 0 to 1, and
`with(alpha=0.5)` doesn't compile.

```mojo
def with(self, *, alpha: FloatLiteral) -> Self
```

This role with the alpha written out, such as `with(alpha=128.0)`. One between 0 and 1 doesn't compile, since it would be invisible: use `with_opacity(0.5)`.

### `with_opacity`

```mojo
def with_opacity(self, opacity: Number) -> Self
```

This role with its colour's alpha set from a fraction: 0 is invisible, 1 opaque. An `opacity` outside them gives the nearer of the two, and NaN gives 0.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
