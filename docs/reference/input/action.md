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

Some actions are built in, and the run acts on them itself:
`FULLSCREEN` and `QUIT`. They are ordinary actions in player 0's
`ActionMap`, so a program rebinds or unbinds them with the same calls,
and reads them as it reads its own.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `FULLSCREEN = Action("fullscreen")`: Switches between a window and the full screen: from `WINDOWED`, `MAXIMIZED` or `BORDERLESS` to `FULLSCREEN`, and back to the mode it was in. Bound to F11 and Alt+Enter in player 0's actions. The run acts on it from any player's actions after `update` returns, unless text is being typed or a `UI` used the key.
- `QUIT = Action("quit")`: Quits the run, as `context.quit()` does. Bound to nothing until the program binds it, such as to Escape: `context.actions().bind(Action.QUIT, Key.ESCAPE)`. The run acts on it from any player's actions after `update` returns, unless text is being typed or a `UI` used the key.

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
