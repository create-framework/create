# HeadlessRun

```mojo
struct HeadlessRun[P: Program]
```

A run of `P` without a window, a frame at a time, to give it input and look at it between frames: what a test of a program uses.

Making one runs frame 1, `__init__` and the first `update`. `step` runs
the frames after it, each 16 ms long, as `run_headless` does. Input given
between two frames, such as `press(Key.SPACE)`, reaches the program in the
next one, as it does in a window.

```mojo
from std.testing import assert_equal
from create import *


struct Counter(Program):
    var count: Int

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.count = 0

    def update(mut self, mut app: App, mut canvas: Canvas):
        if app.input.just_pressed(Key.SPACE):
            self.count += 1
        canvas.text(String(self.count), (0, 0))


def main() raises:
    var game = HeadlessRun[Counter](width=320, height=240)
    game.press(Key.SPACE)
    game.step()
    assert_equal(game.program().count, 1)
    game.step(10)  # held, not pressed again
    assert_equal(game.program().count, 1)
    game.image().save("count.png")
```

`program()` is the program, `app()` its run's state, and `image()` the
last frame. The run ends when the program closes it, and `step` then does
nothing. Dropping the value drops the program.

Implements `Deinitable`, `Movable`.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    *,
    width: Int = Int(1280),
    height: Int = Int(720),
    window_size: Optional[Tuple[Int, Int]] = None,
    backend: RenderBackend = RenderBackend.CPU,
    antialiasing: Antialiasing = Antialiasing.MEDIUM,
    autoscale: Autoscale = Autoscale.FIT,
    color_scheme: ColorScheme = ColorScheme.light(primary=Optional(None), on_primary=Optional(None), secondary=Optional(None), on_secondary=Optional(None), tertiary=Optional(None), on_tertiary=Optional(None), error=Optional(None), on_error=Optional(None), surface=Optional(None), on_surface=Optional(None)),
) raises
```

Run frame 1 of `P`, with the settings `run_headless` takes. Raises what the program's `__init__` or `update` raises.

A `width`, `height`, or `window_size` that isn't more than 0 stops
the program.

```mojo
@staticmethod
def __init__(
    out self,
    settings: RunSettings,
    *,
    window_size: Optional[Tuple[Int, Int]] = None,
) raises
```

Run frame 1 of `P` with `settings`, as `run_headless` takes them; their `frames` is ignored, since `step` says how many to run.

A `width`, `height`, or `window_size` that isn't more than 0 stops
the program.

## Methods

### `step`

```mojo
def step(mut self, frames: Int = Int(1)) raises
```

Run the next `frames` frames. The input given since the last frame is the first one's: what was pressed is held until it is released, and was pressed or released only in that frame.

The run ends after the frame in which the program closes it, and
later steps do nothing. To end it as the user does, call
`app().window.close()` before a step: the program then reads
`app.window.is_closing()` in that last frame.

Raises what `update` raises, after which the run can't go on. A
`frames` that isn't more than 0 stops the program.

### `program`

```mojo
def program(ref self) -> ref[self_is_mut] P
```

The program, to read its fields, set them, or call its methods.

### `app`

```mojo
def app(ref self) -> ref[self_is_mut] App
```

The run's `App`, to read its state between frames, such as `app().time.frame_count()`, or to change a setting.

### `image`

```mojo
def image(self) raises -> Image
```

The last frame, read back with `pixel(x, y)` in image coordinates (top-left origin, y down). Its size is `window_size`, or the design size without one.

### `press`

```mojo
def press(mut self, key: Key)
```

Press `key`, and hold it until `release`. Pressing a key that is held repeats it, as the keyboard does. The key is the one a US layout labels so, and types no text: that is `type_text`'s.

```mojo
def press(mut self, button: Mouse)
```

Press a mouse button where the pointer is, and hold it until `release`.

```mojo
def press(mut self, button: Gamepad, *, player: Int = Int(0))
```

Press a button of `player`'s gamepad, and hold it until `release`. The gamepad is connected first if it isn't yet, and with it those of the players before. A negative `player` stops the program.

### `release`

```mojo
def release(mut self, key: Key)
```

Let go of `key`. Nothing happens if it isn't held.

```mojo
def release(mut self, button: Mouse)
```

Let go of a mouse button where the pointer is.

```mojo
def release(mut self, button: Gamepad, *, player: Int = Int(0))
```

Let go of a button of `player`'s gamepad. A negative `player` stops the program.

### `type_text`

```mojo
def type_text(mut self, text: String)
```

Type `text`, as `app.input.typed_text` reads it and a `TextField` with focus takes it.

### `move_mouse`

```mojo
def move_mouse(mut self, position: Point)
```

Move the pointer to `position`, in the screen space `app.input.mouse_position` is in. It starts at (0, 0).

### `scroll_mouse`

```mojo
def scroll_mouse(mut self, delta: Vector)
```

Turn the mouse wheel by `delta`, in notches, as `app.input.mouse_wheel` reads it.

### `move_gamepad_axis`

```mojo
def move_gamepad_axis(
    mut self,
    axis: GamepadAxis,
    value: Number,
    *,
    player: Int = Int(0),
)
```

Move an axis of `player`'s gamepad to `value`, where it stays: from -1 to 1 for a stick, right and up positive, and from 0 to 1 for a trigger, which also presses its button. The gamepad is connected first if it isn't yet, as by `press`. A stick near its centre reads 0 (see `Input.GAMEPAD_STICK_DEAD_ZONE`).

A `value` that isn't from -1 to 1, or a negative `player`, stops the
program.
