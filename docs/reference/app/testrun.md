# TestRun

```mojo
struct TestRun[P: Program]
```

A run of the program `P` for a test: without a window, and one step at a time, so the test can look at the program between two frames.

```mojo
def test_space_jumps() raises:
    var game = TestRun[Game]()
    var ground = game.program().player.y
    game.press(Key.SPACE)
    game.step(frames=10)
    assert_true(game.program().player.y > ground)
```

Making one runs frame 1: the program's `__init__` and its first
`update`. Each `step` runs one more frame, or as many as it is asked for,
exactly as `run_headless` runs them, on the CPU.

**Input made between two steps reaches the next frame,** as a key pressed
between two frames of a window does: `Input.just_pressed` is true for that
one frame, and `Input.is_pressed` until `release`. It goes the way of a
window's input, so it reaches actions, the event lists, and a `UI`'s
widgets too.

**Each run has its own time, input, and window.** `Time`, `Input`, and
`Window.main()` mean the run's own while it steps. So one test never
affects the next, and a test can step two runs in turn. Between steps, a
test asks the run instead: `game.window().title()` rather than
`Window.main().title()`.

A run ends when the program closes its window, when its `__init__` or
`update` raises, or when the test has no more use for it.

Implements `Deinitable`, `Movable`.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    width: Int = Int(1280),
    height: Int = Int(720),
    window_size: Optional[Tuple[Int, Int]] = None,
    antialiasing: Antialiasing = Antialiasing.MEDIUM,
    autoscale: Autoscale = Autoscale.FIT,
    color_scheme: ColorScheme = ColorScheme.light(primary=Optional(None), on_primary=Optional(None), secondary=Optional(None), on_secondary=Optional(None), tertiary=Optional(None), on_tertiary=Optional(None), error=Optional(None), on_error=Optional(None), surface=Optional(None), on_surface=Optional(None)),
) raises
```

Start `P` and run its first frame. The settings are `run_headless`'s: `width` and `height` are the design size, and `window_size` is the size in pixels of the window the run stands in for, the design size when `None`.

Raises what the program's `__init__` or first `update` raises. A
`width`, `height`, or `window_size` that isn't more than 0 stops the
program.

```mojo
@staticmethod
def __init__(
    out self,
    settings: RunSettings,
    window_size: Optional[Tuple[Int, Int]] = None,
) raises
```

Start `P` with the settings its `main` passes to `run`, and run its first frame.

The design size, the antialiasing, the autoscale, and the colour
scheme are the settings'. The others are ignored: a test run has no
window, draws on the CPU, and lasts as long as the test steps it.

Raises what the program's `__init__` or first `update` raises. A
`width`, `height`, or `window_size` that isn't more than 0 stops the
program.

## Methods

### `step`

```mojo
def step(mut self, frames: Int = Int(1), *, delta: Number = 0.016) raises
```

Run the program's next frame, or its next `frames` frames.

`delta` is how long each frame takes, in seconds: 16 ms unless said
otherwise, so a run gives the same result on every machine. As in a
window, `Time.delta()` counts a frame longer than 0.1 s as 0.1 s.

A program that closes its window ends the run there, with no
further frames: `is_running` says whether it did. Raises what
`update` raises, which also ends the run. Stepping a run that has
ended stops the program, as does a `frames` that isn't more than 0 or
a negative `delta`.

### `press`

```mojo
def press(mut self, key: Key)
```

Press `key` and hold it, until `release`. Pressing a key that is already down repeats it, as holding one down does.

`Key.CTRL` and the like stand for either side of a modifier, which no
keyboard sends, so press `Key.LEFT_CTRL`. One of those, or
`Key.NONE`, stops the program.

```mojo
def press(mut self, button: Mouse)
```

Press the mouse's `button` where the pointer is, and hold it, until `release`. `Mouse.NONE` stops the program.

```mojo
def press(mut self, button: Gamepad, *, player: Int = Int(0))
```

Press `button` on player `player`'s gamepad and hold it, until `release`. Pressing a trigger pulls it all the way.

`Gamepad.NONE`, or a player without a gamepad, stops the program:
connect one first with `connect_gamepad`.

### `release`

```mojo
def release(mut self, key: Key)
```

Let go of `key`. One that isn't down stays up. `Key.NONE`, or a key that stands for either side of a modifier, stops the program.

```mojo
def release(mut self, button: Mouse)
```

Let go of the mouse's `button`, where the pointer is. `Mouse.NONE` stops the program.

```mojo
def release(mut self, button: Gamepad, *, player: Int = Int(0))
```

Let go of `button` on player `player`'s gamepad. Releasing a trigger lets it all the way out. `Gamepad.NONE`, or a player without a gamepad, stops the program.

### `type_text`

```mojo
def type_text(mut self, text: String)
```

Type `text`, as `Input.typed_text()` and a text field read it.

As in a window, text arrives only while the program takes it: after
`Input.enable_text_input()`, or once a text field had the focus in
the last frame. Otherwise nothing happens. No key is pressed: use
`press` for keys such as `Key.ENTER`.

### `move_mouse`

```mojo
def move_mouse(mut self, var position: Point)
```

Move the pointer to `position`, in screen space, as `Input.mouse_position()` reads it: from the centre, y up. So `game.move_mouse(game.program().button.rect.position)` points at a button.

### `move_mouse_by`

```mojo
def move_mouse_by(mut self, var movement: Vector)
```

Move the mouse by `movement`, which `Input.mouse_movement()` reads. While the program locks the mouse (`Input.lock_mouse`), only the movement counts and the pointer stays where it is.

### `scroll`

```mojo
def scroll(mut self, var amount: Vector)
```

Turn the mouse's wheel by `amount`, which `Input.mouse_wheel()` reads: `Vector(0, 1)` is one notch up.

### `connect_gamepad`

```mojo
def connect_gamepad(mut self, name: String = "Gamepad") -> Int
```

Connect a gamepad called `name`, and return its player: 0 for the first, or the first player whose gamepad has been disconnected.

### `disconnect_gamepad`

```mojo
def disconnect_gamepad(mut self, *, player: Int = Int(0))
```

Unplug player `player`'s gamepad, which lets go of all it held. A player without one stops the program.

### `move_stick`

```mojo
def move_stick(mut self, stick: Stick, var position: Vector, *, player: Int = Int(0))
```

Hold `stick` on player `player`'s gamepad at `position`, until it is moved again: `Vector(1, 0)` is all the way to the right, `Vector(0, 1)` all the way up, and `Vector.ZERO` lets go.

The program reads it with the dead zone applied, as it reads a real
stick. An `x` or `y` outside -1 to 1, or a player without a gamepad,
stops the program.

### `pull_trigger`

```mojo
def pull_trigger(mut self, trigger: Gamepad, amount: Number, *, player: Int = Int(0))
```

Hold `trigger`, `Gamepad.LEFT_TRIGGER` or `Gamepad.RIGHT_TRIGGER`, on player `player`'s gamepad at `amount`, from 0 (let go) to 1 (all the way). About halfway it counts as pressed, as a real one does.

Another button, an `amount` outside 0 to 1, or a player without a
gamepad stops the program.

### `program`

```mojo
def program(ref self) -> ref[self_is_mut] P
```

The program, with the values its fields have after the last frame. A test can read them, and change them before the next step.

### `image`

```mojo
def image(self) raises -> Image
```

The last frame, as `run_headless` returns it: read it back with `pixel(x, y)`, from the top left corner.

### `window`

```mojo
def window(ref self) -> ref[self_is_mut] Window
```

The run's window: what `Window.main()` is to the program. It holds the settings the program made, such as the title, though nothing is on screen.

### `is_running`

```mojo
def is_running(self) -> Bool
```

Whether the run goes on: `False` once the program has closed its window or raised an error.

### `elapsed`

```mojo
def elapsed(self) -> Float64
```

The run's `Time.elapsed()`, in seconds: 0 after frame 1, and 0.016 more for each step of the usual length.

### `frame_count`

```mojo
def frame_count(self) -> Int
```

How many frames have run, the first included: the run's `Time.frame_count()`.
