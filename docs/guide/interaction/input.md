# Input

A program learns what the player is doing from three kinds of device: the keyboard, the mouse, and
gamepads. This page explains what they have in common, including the list of events each keeps for a
program that needs every press and move in the order it came; the [Keyboard](keyboard.md),
[Typing](typing.md), [Mouse](mouse.md) and [Gamepads](gamepads.md) pages go into each one, and
[Actions](actions.md) explains how to name what the player does and bind keys and buttons from any
device to it.

## Asking the input

Every device is read through `app.input`. Before each `update`, the loop records in it everything
that happened since the last frame, and `update` asks it what it needs to know. Unlike Processing,
Create has no event callbacks such as `keyPressed()` or `mousePressed()`: a program reads the input
when it is ready to, every frame, in the same place it uses the answers.

What belongs to one device starts with its name: `app.input.mouse_position`,
`app.input.keyboard_events()`, `app.input.gamepad_left_stick()`.

## Held, pressed, and released

The same three questions are asked of any key or button, whichever device it is on:

- **`is_pressed(button)`**: is it held right now? This is true in every frame it is held.
- **`just_pressed(button)`**: did it go down this frame? This is true only in that one frame.
- **`just_released(button)`**: did it come up this frame? This, too, is true only in that one frame.

Use `is_pressed` for what should keep happening while a key is held, such as walking, and
`just_pressed` for what should happen once each time it is pressed, such as jumping or opening a
menu:

```mojo
from create import *


struct Mover(Program):
    var position: Point
    var size: Float64

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.position = (0, 0)
        self.size = 40

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.background(Color.WHITE)
        var step = 200 * app.time.delta
        if app.input.is_pressed(Key.RIGHT):  # held: moves every frame
            self.position = self.position + Vector(step, 0)
        if app.input.is_pressed(Key.LEFT):
            self.position = self.position - Vector(step, 0)
        if app.input.just_pressed(Key.SPACE):  # once per press, however long held
            self.size = 80 if self.size == 40 else 40
        if app.input.just_pressed(Mouse.LEFT):  # a click
            self.position = app.input.mouse_position
        canvas.fill(Color.PURPLE)
        canvas.rectangle(self.position, self.size, self.size)


def main() raises:
    run[Mover]("Mover")
```

- The question takes a `Key`, a `Mouse`, or a `Gamepad`, and the type says which device to ask. A
  gamepad button is read on player one's pad unless `player=` names another (see
  [Gamepads](gamepads.md#players-and-connecting)).
- Processing's `mousePressed` variable reports a held mouse button. In Create, use
  `app.input.is_pressed(Mouse.LEFT)` for that.
- When the player switches to another window, everything held is released, and `just_released` is
  true for each of them in that frame. The window can't see a key or button let go while another
  window is in front, so this keeps nothing stuck down. A gamepad that disconnects releases its
  buttons the same way.
- `app.input.keyboard_key()`, `app.input.mouse_button()`, and `app.input.gamepad_button()` are each
  device's most recent press. Before anything has been pressed, they are `Key.NONE`, `Mouse.NONE`,
  and `Gamepad.NONE`.

## Every event, in order

`is_pressed`, `just_pressed`, and `just_released` say where things stand at the end of the frame,
which is what most programs need. But a frame is a short stretch of time, not a moment, and some of
what happens within it can't be told from where it ends:

- a key tapped twice in one frame is still one `just_pressed`;
- of two keys pressed in the same frame, nothing says which went down first;
- `mouse_position` is where the pointer ended up, not the path it took to get there;
- nothing says *when* within the frame something happened.

A drawing program that follows the pointer's real path, a rhythm game that judges each tap to the
millisecond, and a fast game where two quick taps should count twice all need this. So each device
also keeps the frame's **events**: everything that happened to it, in the order it came.
`app.input.keyboard_events()`, `app.input.mouse_events()`, and
`app.input.gamepad_events(player=player)` each give a list of them, which `update` reads in a loop:

```mojo
# In `update`, with a `taps` field: count every tap of Space, however many came this frame.
for event in app.input.keyboard_events():
    if event.is_press(Key.SPACE):
        self.taps += 1
```

Each event has methods that ask what happened, such as `event.is_press()` or `event.is_move()`, and
the fields that go with it. Each device has its own kind of event, with only the fields it needs: a
`KeyboardEvent`'s key and text, a `MouseEvent`'s position and buttons and a `GamepadEvent`'s buttons
and sticks. An event's `is_press` and `is_release` ask whether that event is a key or a button going
down or coming up: any at all, as in `event.is_press()`, or the one you name, as in
`event.is_press(Key.SPACE)`. `app.input.is_pressed` asks whether it is held now. The
[Keyboard](keyboard.md#every-key-in-order), [Mouse](mouse.md#the-pointers-whole-path) and
[Gamepads](gamepads.md#every-press-and-move-in-order) pages describe them.

**Every event has a `time`**, in seconds on the same clock as `app.time.real_elapsed` (see
[Time](../motion/time.md)). It is the moment the system saw the event, not the moment the program
read it, so it is never later than the frame's `real_elapsed`, and it keeps counting when the
program's time is slowed or paused. Compare it with a time of your own, such as when a beat was due:

```mojo
# In `update`, with a `beat` field, the `real_elapsed` time the next beat is due:
for event in app.input.keyboard_events():
    if event.is_press(Key.SPACE):
        var off_by = abs(event.time - self.beat)
        if off_by < 0.05:  # within 50 milliseconds
            self.perfect += 1
```

Each device keeps its own list, but every list uses the same clock, so a program that needs to know
which of a key and a click came first compares their times.

The events and the flags agree. Both are worked out from the same input, and both start afresh every
frame: on a frame where nothing happened, the lists are empty. When the window loses focus and
everything held is released, each device lists a release for each key or button it let go of, and a
gamepad that disconnects does the same.

The events show everything, even while a `UI` holds the keyboard or the mouse, just as
`just_pressed` does. Ask `ui.wants_keyboard(app)` or `ui.wants_mouse(app)` before acting on them, as
you would before acting on a key (see [Keeping the game's input
apart](../ui/focus.md#keeping-the-games-input-apart)).

## Keys and buttons by name

Keys, mouse buttons, and gamepad buttons each have a type of their own: `Key`, `Mouse`, and
`Gamepad`. So a call can't be given a bare number, or a key where a button was meant, by mistake.

Each type can also be looked up by name, which is how key bindings are kept in a settings file (see
[Changing the controls](actions.md#changing-the-controls)): `Key.from_name("page_up")`,
`Mouse.from_name("right")`, `Gamepad.from_name("south")`. The names are those of the constants, in
upper or lower case, and a name that matches none of them gives `None`. `name()` gives the name
back, in lower case. `Cursor` has a `from_name` too.

A name is for saving, and the same on every computer. To show a key or a button to the player, use
`app.input.label(Key.W)`, which is what their own keyboard prints on the key (see [Key
bindings](keyboard.md#key-bindings)).
