# create.app

The run: the `Program` trait, `run`, `run_headless`, and `HeadlessRun`, the run's state (`App` and its `Window`) and its settings (`RunSettings`, `WindowMode`, `Cursor`).

## Types

| Type | Description |
|---|---|
| [`App`](app.md) | The run's state: everything that outlives a frame, in three groups. |
| [`Window`](window.md) | The run's window and its settings: the design size and how it maps onto the window, the pixel density, the title, the size, resizing, the window mode, the cursor, and the letterbox colour; what the user did to it, such as `is_focused()`; and `close()`, which ends the run. |
| [`WindowMode`](windowmode.md) | How the window presents itself: `run`'s `mode`, and read with `app.window.mode()`. |
| [`Cursor`](cursor.md) | The mouse cursor over the window: read with `app.window.cursor()`. |
| [`RunSettings`](runsettings.md) | A run's settings as a value: what `run` is given. |
| [`HeadlessRun`](headlessrun.md) | A run of `P` without a window, a frame at a time, to give it input and look at it between frames: what a test of a program uses. |

## Traits

| Trait | Description |
|---|---|
| [`Program`](program.md) | What `run` and `run_headless` drive: `__init__`, which builds the program at the start of frame 1, then `update` once per frame, frame 1's included. A program that only draws a still picture leaves `update` out. |

## Functions

| Function | Description |
|---|---|
| [`run`](run.md) | Open a window and run `P` in it until it quits. |
| [`run_headless`](run_headless.md) | Run `P` without a window for `frames` frames, and return the last one as an `Image`, read back with `pixel(x, y)` in image coordinates (top-left origin, y down). |
