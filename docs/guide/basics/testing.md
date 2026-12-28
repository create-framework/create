# Testing a program

A test plays a program and checks what happens: it presses a key, lets some frames pass, and looks
at where the player is. This page explains how to do that with a `TestRun`, which runs a program
without a window: how to start one and step it, how to give it input, what a test can read, how time
passes, and where the tests go.

## A first test

This is a game with a player that jumps, in `main.mojo`:

```mojo
from create import *


struct Game(Program):
    var height: Float64
    var speed: Float64

    def __init__(out self, mut canvas: Canvas):
        self.height = 0
        self.speed = 0
        Input.bind("jump", Key.SPACE, Gamepad.SOUTH)

    def update(mut self, mut canvas: Canvas):
        if Input.just_pressed("jump") and self.height == 0:
            self.speed = 600
        self.speed -= 1500 * Time.delta()
        self.height = max(self.height + self.speed * Time.delta(), 0)
        canvas.circle((0, self.height), 20)


def main() raises:
    run[Game]()
```

And this is a test of it, in `test_game.mojo` beside it:

```mojo
from std.testing import TestSuite, assert_equal, assert_true

from create import *

from main import Game


def test_space_makes_the_player_jump() raises:
    var game = TestRun[Game]()

    game.press(Key.SPACE)
    game.step()
    assert_true(game.program().height > 0)

    game.step(frames=60)
    assert_equal(game.program().height, 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
```

Run it as you run a program. `TestSuite`, from Mojo's standard library, runs every function whose
name starts with `test_`, and prints which passed:

```sh
pixi run mojo run test_game.mojo
```

**`TestRun[Game]()` starts the game and runs its first frame**, which is `__init__` and the first
`update`, as in a window. Each `step()` then runs one more frame, and `step(frames=60)` runs 60. The
game itself doesn't change to be tested: its `Time`, `Input`, and `Window.main()` are the test run's
for as long as a step lasts.

A `TestRun` takes the settings `run_headless` takes, `TestRun[Game](width=800, height=600)`, or the
`RunSettings` your `main` passes to `run`. It always draws on the CPU, so a test gives the same
result on every machine. A program that draws `Random` numbers gives them a seed for that too (see
[Random numbers](../math/random-numbers.md)).

## Giving it input

Input given between two steps reaches the program in the next frame, and goes the same way as a
window's: through the actions a player's keys are bound to, and to the widgets of a `UI`.

| Call | What the program sees |
|---|---|
| `game.press(Key.SPACE)` | The key goes down, and stays down |
| `game.release(Key.SPACE)` | The key comes up |
| `game.press(Mouse.LEFT)`, `game.release(Mouse.LEFT)` | The same for a mouse button, where the pointer is |
| `game.move_mouse((100, 50))` | The pointer moves to a place on the screen |
| `game.move_mouse_by(Vector(10, 0))` | The mouse moves by that much, as a locked mouse is read |
| `game.scroll(Vector(0, 1))` | The wheel turns one notch up |
| `game.type_text("Ada")` | The text is typed, if the program takes text |
| `game.connect_gamepad()` | A gamepad is plugged in; the call returns its player |
| `game.press(Gamepad.SOUTH)` | Player 0's button goes down; `player=1` names another |
| `game.move_stick(Stick.LEFT, Vector(1, 0))` | The stick is held all the way to the right |
| `game.pull_trigger(Gamepad.LEFT_TRIGGER, 0.5)` | The trigger is held halfway |
| `game.disconnect_gamepad()` | The gamepad is unplugged |

**What is pressed stays pressed until it is released.** `Input.just_pressed` is true in the first
frame after the press only, even when `step` runs several, and `Input.is_pressed` in every frame
until the `release`. Press and release a key before the same step to tap it.

A click on a button is a move, a press, and a release:

```mojo
# In a test, for a program that keeps a `Button` in its `start` field:
menu.move_mouse(menu.program().start.rect.position)
menu.press(Mouse.LEFT)
menu.step()
menu.release(Mouse.LEFT)
menu.step()
```

**Text arrives only while the program takes it**, as in a window: after `Input.enable_text_input()`,
or once a text field has the focus. So click the field and step before typing into it. `type_text`
presses no keys, so press `Key.ENTER` to send what was typed.

## Reading what happened

- **`game.program()`** is the program itself, with the values its fields have after the last frame.
  You can change them too, to set up a situation without playing up to it: `game.program().lives =
  1`.
- **`game.image()`** is the last frame, as an `Image`: `game.image().pixel(x, y)` reads a pixel,
  counted from the top left corner. Pass `antialiasing=Antialiasing.OFF` to `TestRun` to check a
  shape's exact edge.
- **`game.window()`** is the run's window, with the settings the program made:
  `game.window().title()`.
- **`game.is_running()`** is `False` once the program has closed its window. `step` stops there, so
  `game.step(frames=600)` runs a game to its end, or for 600 frames.
- **`game.elapsed()`** and **`game.frame_count()`** are how long it has run, in seconds and frames.

When `update` raises an error, `step` raises it, so the test fails and says why, or expects it with
`assert_raises`.

**Ask the test run, not `Time`, `Input`, or `Window.main()`.** Those belong to a program while one
of its frames runs. In the test, between two steps, no program is running, and `Window.main()` stops
the test. That also keeps tests apart: each `TestRun` has its own time, input, and window, so
nothing one test does reaches the next, and a test can play two runs side by side.

## Time in a test

**A step takes 16 ms of the program's time**, however long the computer takes over it. So a test
gives the same result every time, and 60 frames, almost a second of the game, pass in a fraction of
one.

Pass `delta` to make the frames longer or shorter, such as to check that a slow computer doesn't let
the player fall through the floor:

```mojo
# In a test:
game.step(frames=10, delta=0.1)
```

As in a window, a frame moves the program's time by 0.1 s at most (see [Time](../motion/time.md)).

## Example

The [platformer](../../../lib/examples/platformer/main.mojo) has
[tests](../../../lib/examples/platformer/test_platformer.mojo) that play it: they check that a held
jump goes higher than a tapped one, that the player can jump twice but not three times, and that a
gamepad's stick runs as fast as the keys.

A part that takes its input as plain values, such as a `Player` with a `move(direction, delta)`
method, can also be tested on its own, without a `TestRun` (see [Structuring a larger
program](programs.md#structuring-a-larger-program)).
