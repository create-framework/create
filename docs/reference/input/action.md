# Action

```mojo
struct Action
```

A name for something the player does, such as "jump", which keys and buttons are bound to with `app.input.bind`.

A string literal converts to an `Action`, so `bind("jump", Key.SPACE)`
and `just_pressed("jump")` need no constructor. A name kept in a
constant is checked when the program is compiled, where a mistyped
string is only caught when it is read:

```mojo
comptime JUMP = Action("jump")
```

Some actions are built in. The run acts on `FULLSCREEN` and `QUIT`
itself, and a `UI` moves its focus and works its widgets by the `UI_`
actions, such as `UI_NEXT` and `UI_ACCEPT`. They are ordinary actions,
with their keys in player 0's actions and their gamepad buttons in
every player's, so a program rebinds or unbinds them with the same
calls, and reads them as it reads its own.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `FULLSCREEN = Action("fullscreen")`: Switches between a window and the full screen: from `WINDOWED`, `MAXIMIZED` or `BORDERLESS` to `FULLSCREEN`, and back to the mode it was in. Bound to F11 and Alt+Enter in player 0's actions. The run acts on it from any player's actions after `update` returns, unless text is being typed or a `UI` used the key.
- `QUIT = Action("quit")`: Quits the run, as closing the window does. Bound to nothing until the program binds it, such as to Escape: `app.input.bind(Action.QUIT, Key.ESCAPE)`. The run acts on it from any player's actions after `update` returns, unless text is being typed or a `UI` used the key. One more frame then runs, the last, in which `app.window.is_closing()` is `True`.
- `UI_UP = Action("ui_up")`: Moves a `UI`'s focus up, or steps the focused widget up, as a number field's value: the Up arrow, and the d-pad's up on every player's pad.
- `UI_DOWN = Action("ui_down")`: Moves a `UI`'s focus down, or steps the focused widget down: the Down arrow, and the d-pad's down.
- `UI_LEFT = Action("ui_left")`: Moves a `UI`'s focus left, or steps the focused widget left, as a slider's value: the Left arrow, and the d-pad's left.
- `UI_RIGHT = Action("ui_right")`: Moves a `UI`'s focus right, or steps the focused widget right: the Right arrow, and the d-pad's right.
- `UI_ACCEPT = Action("ui_accept")`: Presses the focused widget of a `UI`, as a click does: Enter, the keypad's Enter, and Space, and a pad's south button.
- `UI_BACK = Action("ui_back")`: Takes a `UI`'s focus away, or closes what the focused widget has open, such as a dropdown's list: Escape, and a pad's east button.
- `UI_NEXT = Action("ui_next")`: Moves a `UI`'s focus on to the next widget: Tab.
- `UI_PREVIOUS = Action("ui_previous")`: Moves a `UI`'s focus back to the widget before: Shift+Tab.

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
