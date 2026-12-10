# create.app

The run: the `Program` trait, `run` and `run_headless`, the run's state (`Context`) and its settings (`RunSettings`, `WindowMode`, `FrameMode`, `Cursor`).

## Types

| Type | Description |
|---|---|
| [`Context`](context.md) | The run's state: everything that outlives a frame. |
| [`WindowMode`](windowmode.md) | How the window presents itself: `run`'s `mode`, and read with `context.window_mode()`. |
| [`FrameMode`](framemode.md) | When the loop runs a frame: every frame, or only when something happens. Set with `context.set_frame_mode(mode)` and read with `context.frame_mode()`. |
| [`Cursor`](cursor.md) | The mouse cursor over the window: read with `context.cursor()`. |
| [`RunSettings`](runsettings.md) | A run's settings as a value: what `run` is given. |

## Traits

| Trait | Description |
|---|---|
| [`Program`](program.md) | What `run` and `run_headless` drive: `create`, which draws the first frame, then `update` once per frame after it. |

## Functions

| Function | Description |
|---|---|
| [`run`](run.md) | Open a window and run `P` in it until it quits. |
| [`run_headless`](run_headless.md) | Run `P` without a window (`create`'s frame, then `frames` calls to `update`), and return the last frame as an `Image`, read back with `pixel(x, y)` in image coordinates (top-left origin, y down). |
