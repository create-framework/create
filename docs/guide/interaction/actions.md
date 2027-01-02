# Actions

An **action** is a name for something the player does, such as "jump" or "fire", with any number of
keys and buttons bound to it, from any device. A program reads the action rather than the keys, so a
game that jumps on Space, W, and a gamepad's south button checks one thing, and the player can
change the keys without the program's `update` changing. This page explains how to bind keys and
buttons to an action, how to read it, and how each player has actions of their own.

## Binding and reading

`app.input` holds the actions. Bind keys and buttons to an action once, in `__init__`, with `bind`,
and read the action in `update` with the same three questions asked of a key or a button (see
[Input](input.md#held-pressed-and-released)): `is_pressed`, `just_pressed`, and `just_released`.

```mojo
from create import *


struct Jumper(Program):
    var position: Point
    var velocity: Vector

    def __init__(out self, mut app: App, mut canvas: Canvas):
        app.input.bind("jump", Key.SPACE, Key.W, Gamepad.SOUTH)
        app.input.bind("left", Key.A, Key.LEFT, Gamepad.DPAD_LEFT)
        app.input.bind("right", Key.D, Key.RIGHT, Gamepad.DPAD_RIGHT)
        self.position = (0, canvas.bottom() + 20)
        self.velocity = Vector.ZERO

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.background(Color.WHITE)
        var on_ground = self.position.y <= canvas.bottom() + 20
        if on_ground and app.input.just_pressed("jump"):
            self.velocity.y = 500
        self.velocity.x = 0
        if app.input.is_pressed("left"):
            self.velocity.x -= 300
        if app.input.is_pressed("right"):
            self.velocity.x += 300
        self.velocity.y -= 1200 * app.time.delta  # gravity
        self.position = self.position + self.velocity * app.time.delta
        if self.position.y < canvas.bottom() + 20:
            self.position.y = canvas.bottom() + 20
            self.velocity.y = 0
        canvas.fill(Color.PURPLE)
        canvas.circle(self.position, 20)


def main() raises:
    run[Jumper]("Jumper")
```

- **A binding is a key, a mouse button, or a gamepad button,** and a key can need modifiers held
  with it (see [Shortcuts with modifiers](#shortcuts-with-modifiers)). A trigger is bound as its
  button, `Gamepad.RIGHT_TRIGGER`, which is held while the trigger is pulled more than halfway (see
  [Gamepads](gamepads.md)).
- **The bindings of an action merge.** `is_pressed` is true while any of them is held,
  `just_pressed` when the first goes down, and `just_released` when the last comes up. So pressing
  Space while W already holds "jump" is not a second jump.
- **`just_typed` repeats while the action is held,** as a key does in a text editor, such as to move
  through a long list. It is true as the action starts, then a key repeats at the system's rate, and
  a mouse or a gamepad button 10 times a second after 0.4 seconds.
- **Actions are read once a frame, before `update`.** An action bound or unbound in `update` reads
  its new bindings from the next frame.
- **Reading needs no `mut`.** A function that takes `app` without `mut`, such as a `draw(self, app:
  App, mut canvas: Canvas)` method, can read an action; binding and unbinding need `mut`.
- **A `UI` doesn't keep the keys from an action.** Typing a name with W in it into a text field
  still holds an action bound to W, as `app.input.is_pressed(Key.W)` would read. Check
  `ui.wants_keyboard(app)` or `ui.wants_mouse(app)` before acting on one (see [Keeping the game's
  input apart](../ui/focus.md#keeping-the-games-input-apart)).
- `bind` adds to the bindings an action already has, and adds none twice. `bindings(action)` lists
  them, in the order they were bound, such as to show the controls on a settings screen.

## Axes and vectors

Movement is seldom a yes or a no. A stick can be pushed a little or all the way, and a player on the
keyboard moves with four keys. An action bound with `bind_vector` merges both into one `Vector`,
read with `vector`, so a program moves by it the same way whichever the player uses:

```mojo
# In `__init__`: WASD, the arrows or the left stick move.
app.input.bind_vector(
    "move", left=Key.A, right=Key.D, down=Key.S, up=Key.W, stick=Stick.LEFT
)
app.input.bind_vector(
    "move", left=Key.LEFT, right=Key.RIGHT, down=Key.DOWN, up=Key.UP
)

# In `update`: move at up to 300 units a second.
self.position = self.position + app.input.vector("move") * 300 * app.time.delta
```

- **Each key held pulls the vector its way, by 1,** and the stick adds where it points. Opposite
  keys held together cancel out.
- **The vector is never longer than 1** (see [Magnitude and
  direction](../math/points-and-vectors.md#magnitude-and-direction)). Two keys held on a diagonal
  pull it 1 right and 1 up, which is longer than 1, so it is shortened to 1, and the player moves no
  faster on a diagonal than straight ahead.
- **Every keyword is optional,** and a second call adds to what the action has, as `bind` does. So
  the arrows above are bound beside WASD. A direction can be any binding, such as the d-pad's
  `Gamepad.DPAD_LEFT`, or a key with modifiers.

**An axis is the same in one dimension.** `bind_axis` binds a `negative` and a `positive` key and a
`gamepad_axis`, and `axis` reads them as a number from -1 to 1. A gamepad axis is one direction of a
stick, such as `GamepadAxis.LEFT_X`, its sideways push. A trigger bound as `negative` or `positive`
counts by how far it is pulled, so the two triggers can be opposites:

```mojo
# In `__init__`: Q and E, or the right stick pushed sideways, turn the ship.
app.input.bind_axis(
    "turn", negative=Key.Q, positive=Key.E, gamepad_axis=GamepadAxis.RIGHT_X
)
# The right trigger accelerates, and the left one brakes, each by how far it is pulled.
app.input.bind_axis(
    "drive", negative=Gamepad.LEFT_TRIGGER, positive=Gamepad.RIGHT_TRIGGER
)
# W and S do the same, all the way or not at all.
app.input.bind_axis("drive", negative=Key.S, positive=Key.W)

# In `update`:
self.heading -= app.input.axis("turn") * 3 * app.time.delta
```

**The mouse's wheel binds too,** as `Mouse.WHEEL_UP`, `WHEEL_DOWN`, `WHEEL_LEFT`, and `WHEEL_RIGHT`.
To an axis, it adds how many notches it turned this frame, so `bind_axis("zoom",
negative=Mouse.WHEEL_DOWN, positive=Mouse.WHEEL_UP)` zooms smoothly on a trackpad as well. The axis
still stops at 1, so a faster turn than one notch a frame reads as one notch; read `mouse_wheel` for
the whole turn. With `bind`, each whole notch is one press, such as to switch to the next weapon.

**An action is one kind,** buttons, an axis, or a vector, set by the first call that binds it.
Reading it the wrong way, such as `is_pressed("move")`, stops the program and names the read to use.
So does binding it another way while it has bindings: unbind it first.

## Shortcuts with modifiers

A key binding can need modifier keys held with it, as a shortcut such as Ctrl+S does. Give the key
to `Binding` with the modifiers it needs: `ctrl`, `shift`, `alt`, and `super` (the Windows key on a
PC, Command on a Mac). Each matches the key on either side of the keyboard, as `Key.CTRL` does (see
[Keyboard](keyboard.md#modifier-keys)).

```mojo
# In `__init__`: Ctrl+S saves, S on its own walks down.
app.input.bind("save", Binding(Key.S, ctrl=True, by_label=True))
app.input.bind("down", Key.S, Key.DOWN)
app.input.bind("redo", Binding(Key.Z, ctrl=True, shift=True, by_label=True))
```

**Give a letter shortcut `by_label=True`,** so it is on the key with that letter on the player's
keyboard. Without it, a `Key` is a place on the keyboard, and on a French keyboard Ctrl+Z would be
on the key labelled W (see [Keys by label](keyboard.md#keys-by-label)).

**The binding that needs the most modifiers wins.** When the player holds Ctrl and presses S, both
bindings above match, so only Ctrl+S counts: the program saves, and the player doesn't also walk
down. S held on its own reads as "down", and so does S held with a modifier that nothing binds with
it, such as Alt+S. Bindings are on the same key when the player's keyboard has them on one key,
whether they name it by position or by label.

Which binding wins is decided every frame, from the keys held in it. So a player who holds Ctrl+S
and lets go of Ctrl ends "save" and starts "down" in that frame, while S is still held.

**A shortcut read in one place needs no action.** `is_pressed`, `just_pressed`, and `just_typed`
take a `Binding` too:

```mojo
# In `update`: Ctrl+S saves, on the key labelled S.
if app.input.just_pressed(Binding(Key.S, ctrl=True, by_label=True)):
    self.save()
```

With no other bindings to compare it with, it needs exactly its own modifiers: Ctrl+Shift+S isn't
Ctrl+S. Bind an action for a shortcut the player can change, for one on several keys, or to know
when it comes up.

In the frame a key goes down, the modifiers held at that moment count too, even if the player lets
go of them before the frame ends. So Ctrl+S tapped within one frame still saves, and doesn't read as
"down".

## A mistyped name stops the program

**Reading an action that was never bound stops the program**, naming the action, so a typo is caught
the first time the line runs, rather than reading as a key that is never pressed:

```text
Input.just_pressed: no action is named "jupm"; bind it first with Input.bind
  at /home/me/game/main.mojo:31:42
```

An action's name is an `Action`, and a string converts to one, which is why `bind("jump", ...)`
needs no constructor. To have the compiler check the names instead, keep each in a constant and use
the constant everywhere:

```mojo
# At the top of the program's file:
comptime JUMP = Action("jump")

# In `__init__`:
app.input.bind(JUMP, Key.SPACE, Gamepad.SOUTH)

# In `update`:
if app.input.just_pressed(JUMP):
    self.jump()
```

## Changing the controls

`unbind(action)` removes every binding from an action, which then reads as never down. Binding it
again sets its new keys.

**A binding has a name, for a settings file.** `binding.name()` gives it, and
`Binding.from_name(name)` reads it back, or gives `None` for a name that isn't one, so a mistyped
setting can fall back to a default:

```mojo
# In `__init__`: the jump key, read from a settings file, Space if it isn't a key.
var settings = JSON.load("settings.json")
app.input.unbind("jump")
app.input.bind("jump", Binding.from_name(settings["jump"].string()).or_else(Key.SPACE))
```

| Binding | Its name |
|---|---|
| `Key.SPACE`, `Key.PAGE_UP` | `"space"`, `"page_up"` |
| `Binding(Key.S, ctrl=True, shift=True)` | `"ctrl+shift+s"` |
| `Binding(Key.Z, ctrl=True, by_label=True)` | `"ctrl+label_z"` |
| `Mouse.LEFT` | `"mouse_left"` |
| `Gamepad.SOUTH` | `"gamepad_south"` |

**`app.input.label(binding)` is what to call it on the screen.** A key is called what the player's
own keyboard prints on it, so `label(Key.W)` is `"W"` on a US keyboard and `"Z"` on a French one. It
is for showing only: save the name, which is the same on every keyboard.

`bindings(action)` lists an action's keys and buttons, and with `direction=` only those that pull an
axis or a vector that way:

```mojo
# In `update`, on a settings screen: list the keys that jump, and those that move left.
var y = 100.0
for binding in app.input.bindings("jump"):
    canvas.text("Jump: " + app.input.label(binding), (0, y))
    y -= 30
for binding in app.input.bindings("move", direction=Vector.LEFT):
    canvas.text("Left: " + app.input.label(binding), (0, y))
    y -= 30
```

An axis's `negative` bindings pull `Vector.LEFT`, and its `positive` ones `Vector.RIGHT`. Sticks and
gamepad axes aren't bindings, so `bindings` leaves them out: save a stick's own `name()`, which
`Stick.from_name` reads back, and likewise a `GamepadAxis`'s. A gamepad button is labelled by where
it sits, such as `"Gamepad South"`, since pads print different letters on the same button.

## Players

**Each player has actions of their own.** Every call that binds or reads an action takes the player
as `player=`, and without it acts on player 0's, as with
[gamepads](gamepads.md#players-and-connecting). A gamepad binding reads that player's pad, so two
players can bind "jump" to the same button and each jumps with their own pad:

```mojo
# In `__init__`: two players, each on their own pad, the first also on the keyboard.
app.input.bind("jump", Key.SPACE, Gamepad.SOUTH)
app.input.bind("jump", Gamepad.SOUTH, player=1)
```

**`player=None` reads everyone's.** `app.input.just_pressed("pause", player=None)` is true when any
player's "pause" starts, and `axis` and `vector` give the reading furthest from zero. Players who
don't have the action bound are left out.

A key or mouse button binding reads the keyboard or the mouse, whichever player's actions hold it,
so two players sharing a keyboard bind different keys. Every player starts with only the [built-in
actions](#built-in-actions), so an action bound for player 0 alone is unknown to player 1, and
reading it with `player=1` stops the program, as a mistyped name does. A negative `player` stops the
program too.

## Built-in actions

Some actions are built in. The run acts on two of them itself, once `update` returns, and a `UI`
moves its focus by the others. They are ordinary actions, so a program reads, rebinds, and unbinds
them with the same calls as its own. Their keys are in player 0's actions, and their gamepad buttons
in every player's:

| Action | What it does | Bound to |
|---|---|---|
| `Action.FULLSCREEN` | Switches the window to `FULLSCREEN`, and back to the mode it was in (see [The window](../basics/programs.md#the-window)) | F11 and Alt+Enter |
| `Action.QUIT` | Quits the run, as `app.window.close()` does | Nothing, until the program binds it |
| `Action.UI_UP`, `UI_DOWN`, `UI_LEFT`, `UI_RIGHT` | Move a `UI`'s focus, or step the focused widget (see [Focus and navigation](../ui/focus.md#the-keys-and-buttons)) | The arrows; the d-pad |
| `Action.UI_ACCEPT` | Presses a `UI`'s focused widget | Enter, the keypad's Enter, and Space; south |
| `Action.UI_BACK` | Takes a `UI`'s focus away, or closes an open dropdown | Escape; east |
| `Action.UI_NEXT`, `UI_PREVIOUS` | Move a `UI`'s focus to the next or previous widget | Tab, Shift+Tab |

```mojo
# In `__init__`: Escape quits, and F12 switches full screen instead of F11 and Alt+Enter.
app.input.bind(Action.QUIT, Key.ESCAPE)
app.input.unbind(Action.FULLSCREEN)
app.input.bind(Action.FULLSCREEN, Key.F12)
```

**`FULLSCREEN` and `QUIT` are quiet while the player types,** and for a key a `UI` acts on. While
text input is on, such as for a focused `TextField`, the run doesn't act on them, and nor does it in
a frame a `UI` used the key, such as Escape closing an open `Dropdown`. So Escape bound to quit
cancels an edit rather than ending the program, and typing never switches full screen. A key the
`UI` leaves alone still acts while it has focus, so F11 switches full screen with a button focused.
The program still reads them as it reads any action.

**The run acts on them from every player's map,** so binding `Action.QUIT` to player 2's Start
button lets player 2 quit too: `app.input.bind(Action.QUIT, Gamepad.START, player=1)`. Every
built-in action is bound as buttons, so binding one with `bind_axis` or `bind_vector` stops the
program.
