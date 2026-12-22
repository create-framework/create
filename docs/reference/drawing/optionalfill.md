# OptionalFill

```mojo
struct OptionalFill
```

A fill that may be left out: a `Color`, a `ColorRole` that the colour scheme turns into a colour, a `Gradient`, a `Pattern`, an `Image`, a `Shader`, or `None`.

It is the type of the `fill=` keyword of `Style` and `canvas.style`, so
each of `fill=Color.RED`, `fill=ColorRole.PRIMARY`, `fill=gradient`,
`fill=pattern`, `fill=image`, `fill=shader`, and `fill=None` works, as
`canvas.fill` takes each of them. A program passes one of them and never
names the type. An image covers each shape's bounding box, as
`canvas.fill(image)` does, and a shader is copied when it is given, as
`canvas.fill` copies it.

`OptionalColor` can't take a gradient, and a gradient wouldn't become an
`Optional` of anything wider in one step, since Mojo makes only one
conversion.

It is true when a colour, a role, a gradient, a pattern, an image, or a
shader was given.

Implements `Boolable`, `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, color: Color)
@staticmethod
def __init__(out self, role: ColorRole)
@staticmethod
def __init__(out self, color: OptionalColor)
@staticmethod
def __init__(out self, color: Optional[Color])
@staticmethod
def __init__(out self, gradient: Gradient)
@staticmethod
def __init__(out self, pattern: Pattern)
@staticmethod
def __init__(out self, image: Image)
@staticmethod
def __init__[S: Shader](out self, shader: S)
@staticmethod
def __init__(out self, none: None)
```

## Special methods

### `__bool__`

```mojo
def __bool__(self) -> Bool
```

Whether a colour, a role, a gradient, a pattern, an image, or a shader was given.

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
