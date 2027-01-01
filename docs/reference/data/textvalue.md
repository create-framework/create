# TextValue

```mojo
struct TextValue
```

A value for a table's cell or an XML attribute: a string, a number, or `True` or `False`.

Tables and XML keep every value as text. Their methods take a `TextValue`
so that each of a `String`, an `Int`, a `UInt8`, a `Float64`, a `Float32`,
and a `Bool` can be passed as it is, and be mixed in one call. A program
passes the value and never names the type:

```mojo
scores.add_row("Ada", 120, True)
row.set("speed", 2.5)
var index = scores.find_row_index("score", 120)
```

Prints as the text that is kept: a number as Mojo prints it, and a bool as
`true` or `false`.

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, var value: String)
```

A string, kept as it is.

```mojo
@staticmethod
def __init__(out self, value: StringLiteral)
```

A string written out, such as `"Ada"`.

```mojo
@staticmethod
def __init__(out self, value: Int)
```

A whole number.

```mojo
@staticmethod
def __init__(out self, value: IntLiteral)
```

A whole number written out, such as `12`.

```mojo
@staticmethod
def __init__(out self, value: UInt8)
```

A whole number from 0 to 255, such as a colour's channel.

```mojo
@staticmethod
def __init__(out self, value: Float64)
```

A number.

```mojo
@staticmethod
def __init__(out self, value: FloatLiteral)
```

A number written out, such as `1.5`.

```mojo
@staticmethod
def __init__(out self, value: Float32)
```

A number, kept with the digits a `Float32` prints: `0.1` rather than `0.10000000149011612`.

```mojo
@staticmethod
def __init__(out self, value: Bool)
```

A bool, kept as `true` or `false`.
