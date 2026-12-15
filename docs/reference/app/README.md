# create.app

The run: the `Program` trait, `run` and `run_headless`, the run's state (`Context` and its `Window`) and its settings (`RunSettings`, `WindowMode`, `Cursor`).

## Types

| Type | Description |
|---|---|
| [`Context`](context.md) | The run's state: everything that outlives a frame, in three groups. |
| [`Window`](window.md) | The run's window and its settings: the design size and how it maps onto the window, the pixel density, the title, resizing, the window mode, the cursor and the letterbox colour, and `close()`, which ends the run. |
| [`WindowMode`](windowmode.md) | How the window presents itself: `run`'s `mode`, and read with `context.window.mode()`. |
| [`Cursor`](cursor.md) | The mouse cursor over the window: read with `context.window.cursor()`. |
| [`RunSettings`](runsettings.md) | A run's settings as a value: what `run` is given. |

## Traits

| Trait | Description |
|---|---|
| [`Program`](program.md) | What `run` and `run_headless` drive: `create`, which builds the program at the start of frame 1, then `update` once per frame, frame 1's included. |

## Functions

| Function | Description |
|---|---|
| [`run`](run.md) | Open a window and run `P` in it until it quits. |
| [`run_headless`](run_headless.md) | Run `P` without a window for `frames` frames, and return the last one as an `Image`, read back with `pixel(x, y)` in image coordinates (top-left origin, y down). |
