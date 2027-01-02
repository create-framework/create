# App

```mojo
struct App
```

The run's state: everything that outlives a frame, in three groups.

`window` holds the window's settings, such as the design size, the
title, and the cursor, and `close()`, which ends the run. `time` holds
the frame clock, which the loop ticks before each `update`, and the
time's settings. `input` holds every device and action, which the loop
folds the frame's events into before each `update`, and the input
settings. So `app.window.set_title("Level 2")`,
`app.time.pause()`, and `app.input.just_pressed(Key.SPACE)`.

Handed alongside the `Canvas` to the program's `__init__`, at the
start of frame 1, and to every `Program.update`, frame 1's included. The
drawing's own settings that outlive a frame, such as the autoclear and
the colour scheme, are on the `Canvas`.

Implements `Copyable`, `Deinitable`, `Movable`.

## Fields

- `window: Window`: The run's window: its settings, such as `app.window.set_autoscale(Autoscale.EXTEND)`, and `close()`.
- `time: Time`: The run's time: the frame clock, which the run loop ticks before each `update`, its scale and pause, the frame count and rate, and the frame pacing. Read `delta()` and `elapsed()` here, and set the time's settings through it, such as `app.time.pause()`.
- `input: Input`: The run's input: the keyboard, the mouse, every player's gamepad and actions, and the input settings, such as `app.input.lock_mouse()`. The run loop folds each frame's events into it before `update`.

## Constructors

```mojo
@staticmethod
def __init__(out self)
```
