# Actions

An **action** is a name for something the player does, such as "jump" or "fire", with any number of
keys and buttons bound to it, from any device. A program reads the action rather than the keys, so a
game that jumps on Space, W and a gamepad's south button checks one thing, and the player can change
the keys without the program's `update` changing. This page explains how to bind keys and buttons to
an action, how to read it, and how each player has actions of their own.

## Binding and reading

`context.input.actions()` holds the actions. Bind keys and buttons to an action once, in `create`,
with `bind`, and read the action in `update` with the same three questions every device answers (see
[Input](input.md#held-pressed-and-released)): `is_pressed`, `just_pressed` and `just_released`.

```mojo
from create import *


@fieldwise_init
struct Jumper(Program):
    var position: Point
    var velocity: Vector

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Jumper:
        context.input.actions().bind("jump", Key.SPACE, Key.W, GamepadButton.SOUTH)
        context.input.actions().bind("left", Key.A, Key.LEFT, GamepadButton.DPAD_LEFT)
        context.input.actions().bind("right", Key.D, Key.RIGHT, GamepadButton.DPAD_RIGHT)
        return Jumper((0, canvas.bottom() + 20), Vector.ZERO)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        var on_ground = self.position.y <= canvas.bottom() + 20
        if on_ground and context.input.actions().just_pressed("jump"):
            self.velocity.y = 500
        self.velocity.x = 0
        if context.input.actions().is_pressed("left"):
            self.velocity.x -= 300
        if context.input.actions().is_pressed("right"):
            self.velocity.x += 300
        self.velocity.y -= 1200 * context.time.delta  # gravity
        self.position = self.position + self.velocity * context.time.delta
        if self.position.y < canvas.bottom() + 20:
            self.position.y = canvas.bottom() + 20
            self.velocity.y = 0
        canvas.fill(Color.PURPLE)
        canvas.circle(self.position, 20)


def main() raises:
    run[Jumper]("Jumper")
```

- **A binding is a key, a mouse button or a gamepad button,** and a key can need modifiers held with
  it (see [Shortcuts with modifiers](#shortcuts-with-modifiers)). A trigger is bound as its button,
  `GamepadButton.RIGHT_TRIGGER`, which is held while the trigger is pulled more than halfway (see
  [Gamepads](gamepads.md)).
- **The bindings of an action merge.** `is_pressed` is true while any of them is held,
  `just_pressed` when the first goes down and `just_released` when the last comes up. So pressing
  Space while W already holds "jump" is not a second jump.
- **Actions are read once a frame, before `update`.** An action bound or unbound in `update` reads
  its new bindings from the next frame.
- **Reading needs no `mut`.** A function that takes the context without `mut`, such as a `draw(self,
  context: Context, mut canvas: Canvas)` method, can read `context.input.actions()`; binding and
  unbinding need `mut`.
- **A `UI` doesn't keep the keys from an action.** Typing a name with W in it into a text field
  still holds an action bound to W, as `context.input.keyboard.is_pressed(Key.W)` would read. Check
  `ui.wants_keyboard(context)` or `ui.wants_mouse(context)` before acting on one (see [Keeping the
  game's input apart](../ui/focus.md#keeping-the-games-input-apart)).
- `bind` adds to the bindings an action already has, and adds none twice. `bindings(action)` lists
  them, in the order they were bound, such as to show the controls on a settings screen.

## Axes and vectors

Movement is seldom a yes or a no. A stick can be pushed a little or all the way, and a player on the
keyboard moves with four keys. An action bound with `bind_vector` merges both into one `Vector`,
read with `vector`, so a program moves by it the same way whichever the player uses:

```mojo
# In `create`: WASD, the arrows or the left stick move.
context.input.actions().bind_vector(
    "move", left=Key.A, right=Key.D, down=Key.S, up=Key.W, stick=Stick.LEFT
)
context.input.actions().bind_vector(
    "move", left=Key.LEFT, right=Key.RIGHT, down=Key.DOWN, up=Key.UP
)

# In `update`: move at up to 300 units a second.
self.position = self.position + context.input.actions().vector("move") * 300 * context.time.delta
```

- **Each key held pulls the vector its way, by 1,** and the stick adds where it points. Opposite
  keys held together cancel out.
- **The vector is never longer than 1** (see [Magnitude and
  direction](../math/points-and-vectors.md#magnitude-and-direction)). Two keys held on a diagonal
  pull it 1 right and 1 up, which is longer than 1, so it is shortened to 1, and the player moves no
  faster on a diagonal than straight ahead.
- **Every keyword is optional,** and a second call adds to what the action has, as `bind` does. So
  the arrows above are bound beside WASD. A direction can be any binding, such as the d-pad's
  `GamepadButton.DPAD_LEFT`, or a key with modifiers.

**An axis is the same in one dimension.** `bind_axis` binds a `negative` and a `positive` key and a
`gamepad_axis`, and `axis` reads them as a number from -1 to 1. A gamepad axis is one direction of a
stick, such as `GamepadAxis.LEFT_X`, its sideways push, or a trigger, which reads from 0 to 1:

```mojo
# In `create`: Q and E, or the right stick pushed sideways, turn the ship.
context.input.actions().bind_axis(
    "turn", negative=Key.Q, positive=Key.E, gamepad_axis=GamepadAxis.RIGHT_X
)
# The right trigger, or W, accelerates.
context.input.actions().bind_axis("throttle", positive=Key.W, gamepad_axis=GamepadAxis.RIGHT_TRIGGER)

# In `update`:
self.heading -= context.input.actions().axis("turn") * 3 * context.time.delta
```

**An action is one kind,** buttons, an axis or a vector, set by the first call that binds it.
Reading it the wrong way, such as `is_pressed("move")`, stops the program and names the read to use.
So does binding it another way while it has bindings: unbind it first.

## Shortcuts with modifiers

A key binding can need modifier keys held with it, as a shortcut such as Ctrl+S does. Give the key
to `Binding` with the modifiers it needs: `ctrl`, `shift`, `alt` and `super` (the Windows key on a
PC, Command on a Mac). Each matches the key on either side of the keyboard, as `Key.CTRL` does (see
[Keyboard](keyboard.md#modifier-keys)).

```mojo
# In `create`: Ctrl+S saves, S on its own walks down.
context.input.actions().bind("save", Binding(Key.S, ctrl=True))
context.input.actions().bind("down", Key.S, Key.DOWN)
context.input.actions().bind("redo", Binding(Key.Z, ctrl=True, shift=True))
```

**The binding that needs the most modifiers wins.** When the player holds Ctrl and presses S, both
bindings above match, so only Ctrl+S counts: the program saves, and the player doesn't also walk
down. S held on its own reads as "down", and so does S held with a modifier that nothing binds with
it, such as Alt+S.

Which binding wins is decided every frame, from the keys held in it. So a player who holds Ctrl+S
and lets go of Ctrl ends "save" and starts "down" in that frame, while S is still held.

## A mistyped name stops the program

**Reading an action that was never bound stops the program**, naming the action, so a typo is caught
the first time the line runs, rather than reading as a key that is never pressed:

```text
ActionMap.just_pressed: no action is named "jupm"; bind it first with ActionMap.bind
  at /home/me/game/main.mojo:31:42
```

An action's name is an `Action`, and a string converts to one, which is why `bind("jump", ...)`
needs no constructor. To have the compiler check the names instead, keep each in a constant and use
the constant everywhere:

```mojo
# At the top of the program's file:
comptime JUMP = Action("jump")

# In `create`:
context.input.actions().bind(JUMP, Key.SPACE, GamepadButton.SOUTH)

# In `update`:
if context.input.actions().just_pressed(JUMP):
    self.jump()
```

## Changing the controls

`unbind(action)` removes every binding from an action, which then reads as never down. Binding it
again sets its new keys. Together with `Key.from_name` (see [Keyboard](keyboard.md#key-bindings)),
this reads the controls from a settings file the player can edit:

```mojo
# In `create`: the jump key, read from a settings file, Space if it isn't a key.
var settings = JSON.load("settings.json")
context.input.actions().unbind("jump")
context.input.actions().bind("jump", Key.from_name(settings["jump"].string()).or_else(Key.SPACE))
```

## Players

**Each player has actions of their own.** `context.input.actions(player)` is player `player`'s, and
`context.input.actions()` is player 0's, as with [gamepads](gamepads.md#players-and-connecting). A
gamepad binding reads that player's pad, so two players can bind "jump" to the same button and each
jumps with their own pad:

```mojo
# In `create`: two players, each on their own pad, the first also on the keyboard.
context.input.actions(0).bind("jump", Key.SPACE, GamepadButton.SOUTH)
context.input.actions(1).bind("jump", GamepadButton.SOUTH)
```

A key or mouse button binding reads the keyboard or the mouse, whichever player's actions hold it,
so two players sharing a keyboard bind different keys. Every player starts with only the [built-in
actions](#built-in-actions), and a negative `player` stops the program. A `mut` context makes a
player's actions the first time they are asked for, but one without `mut` can't, so reading through
it the actions of a player that nothing has bound yet stops the program too.

## Built-in actions

Some actions are built in. The run acts on two of them itself, once `update` returns, and a `UI`
moves its focus by the others. They are ordinary actions, so a program reads, rebinds and unbinds
them with the same calls as its own. Their keys are in player 0's `context.input.actions()`, and
their gamepad buttons in every player's:

| Action | What it does | Bound to |
|---|---|---|
| `Action.FULLSCREEN` | Switches the window to `FULLSCREEN`, and back to the mode it was in (see [The window](../basics/programs.md#the-window)) | F11 and Alt+Enter |
| `Action.QUIT` | Quits the run, as `context.quit()` does | Nothing, until the program binds it |
| `Action.UI_UP`, `UI_DOWN`, `UI_LEFT`, `UI_RIGHT` | Move a `UI`'s focus, or step the focused widget (see [Focus and navigation](../ui/focus.md#the-keys-and-buttons)) | The arrows; the d-pad |
| `Action.UI_ACCEPT` | Presses a `UI`'s focused widget | Enter and Space; south |
| `Action.UI_BACK` | Takes a `UI`'s focus away, or closes an open dropdown | Escape; east |
| `Action.UI_NEXT`, `UI_PREVIOUS` | Move a `UI`'s focus to the next or previous widget | Tab, Shift+Tab |

```mojo
# In `create`: Escape quits, and F12 switches full screen instead of F11 and Alt+Enter.
context.input.actions().bind(Action.QUIT, Key.ESCAPE)
context.input.actions().unbind(Action.FULLSCREEN)
context.input.actions().bind(Action.FULLSCREEN, Key.F12)
```

**`FULLSCREEN` and `QUIT` are quiet while the player types,** and for a key a `UI` acts on. While
text input is on, such as for a focused `TextField`, the run doesn't act on them, and nor does it in
a frame a `UI` used the key, such as Escape closing an open `Dropdown`. So Escape bound to quit
cancels an edit rather than ending the program, and typing never switches full screen. A key the
`UI` leaves alone still acts while it has focus, so F11 switches full screen with a button focused.
The program still reads them as it reads any action.

**The run acts on them from every player's map,** so binding `Action.QUIT` to player 2's Start
button lets player 2 quit too: `context.input.actions(1).bind(Action.QUIT, GamepadButton.START)`.
Every built-in action is bound as buttons, so binding one with `bind_axis` or `bind_vector` stops
the program.
