# create.time

Time: the run's frame clock and pacing (`Time`, `FrameMode`), the `Clock` a playhead keeps time by, and the wall clock (`DateTime`).

## Types

| Type | Description |
|---|---|
| [`Time`](time.md) | The run's time: the frame clock, ticked once per frame by the run loop, its scale and pause, the frame count and rate, and when the loop runs a frame. |
| [`FrameMode`](framemode.md) | When the loop runs a frame: every frame, or only when something happens. Set with `context.time.set_frame_mode(mode)` and read with `context.time.frame_mode()`. |
| [`Clock`](clock.md) | The run's scaled time or its real time, for a playhead to keep time by. |
| [`DateTime`](datetime.md) | A calendar date and local time of day, read all at once. |
