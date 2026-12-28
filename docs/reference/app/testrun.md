# TestRun

```mojo
struct TestRun[P: Program]
```

A run of the program `P` for a test: without a window, and one step at a time, so the test can look at the program between two frames.

```mojo
def test_the_ball_falls() raises:
    var game = TestRun[Game]()
    var start = game.program().ball.y
    game.step(frames=10)
    assert_true(game.program().ball.y < start)
```

Making one runs frame 1: the program's `__init__` and its first
`update`. Each `step` runs one more frame, or as many as it is asked for,
exactly as `run_headless` runs them, on the CPU.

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
