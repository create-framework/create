# create.app

The run: the `Program` trait, `run`, and `run_headless`, the run's `Window`, and its settings (`RunSettings`, `WindowMode`, `Cursor`).

## Types

| Type | Description |
|---|---|
| [`Window`](window.md) | The window a program runs in, and its settings: the design size and how it maps onto the window, the pixel density, the title, resizing, the window mode, the cursor, and the letterbox colour. `save_screenshot` saves what it shows, and `close()` ends the run. |
| [`WindowMode`](windowmode.md) | How the window presents itself: `run`'s `mode`, and read with `Window.main().mode()`. |
| [`Cursor`](cursor.md) | The mouse cursor over the window: read with `Window.main().cursor()`. |
| [`RunSettings`](runsettings.md) | A run's settings as a value: what `run` is given. |
| [`TestRun`](testrun.md) | A run of the program `P` for a test: without a window, and one step at a time, so the test can look at the program between two frames. |

## Traits

| Trait | Description |
|---|---|
| [`Program`](program.md) | What `run` and `run_headless` drive: `__init__`, which builds the program at the start of frame 1, then `update` once per frame, frame 1's included. A program that only draws a still picture leaves `update` out. |

## Functions

| Function | Description |
|---|---|
| [`run`](run.md) | Open a window and run `P` in it until it quits. |
| [`run_headless`](run_headless.md) | Run `P` without a window for `frames` frames, and return the last one as an `Image`, read back with `pixel(x, y)` in image coordinates (top-left origin, y down). |
