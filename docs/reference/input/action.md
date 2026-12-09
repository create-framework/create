# Action

```mojo
struct Action
```

A name for something the player does, such as "jump", which keys and buttons are bound to with `context.actions().bind`.

A string literal converts to an `Action`, so `bind("jump", Key.SPACE)`
and `just_pressed("jump")` need no constructor. A name kept in a
constant is checked when the program is compiled, where a mistyped
string is only caught when it is read:

```mojo
comptime JUMP = Action("jump")
```

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `name: String`: The action's name, as it was given.

## Constructors

```mojo
@staticmethod
def __init__(out self, name: StringLiteral)
```

The action named `name`.

```mojo
@staticmethod
def __init__(out self, name: String)
```

The action named `name`, such as one read from a settings file.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
