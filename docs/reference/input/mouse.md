# Mouse

```mojo
struct Mouse
```

The mouse's state for one frame, read as `context.input.mouse`.

`is_pressed` is true every frame a button is held. `just_pressed` and
`just_released` report the button going down or coming up in this
frame. Each takes `MouseButton.LEFT` unless told otherwise.

`position` is in screen coordinates (origin at the centre, y up, so
negative left of and below it), and camera-independent, since the loop
reads a frame's events before the `Canvas` (and any `Camera` it sets)
exists. Convert with `camera.to_world`, or `canvas.to_local` for the
frame a shape is drawn in. `position` and `press_position` are
`Point`s because they are locations; `wheel` is a `Vector` because
a scroll is a displacement.

`events()` lists the frame's moves, presses, releases and scrolls in
the order they came, each with its position and time, for what the
fields lose: the pointer's whole path, and where each of two clicks in
one frame happened.

It is the loop's own `Mouse`, not a copy: held buttons persist in it
from frame to frame, and only the edges, the wheel and the events
clear. So read it and don't write it.

Implements `Copyable`, `Deinitable`, `Movable`, `Writable`.

## Fields

- `position: Point`: Where the pointer is, in screen space.
- `button: MouseButton`: The most recent button pressed (`MouseButton.NONE` before any). Kept until the next press.
- `movement: Vector`: How far the pointer moved this frame, in screen units, y up: zero on a frame it stayed still. It keeps counting where `position` stops (at the screen's edge, and while the pointer is locked with `context.input.lock_mouse()`), so it is what a first-person camera or an endless drag turns by.
- `wheel: Vector`: This frame's scroll, zero on a frame without any.
- `press_position: Point`: Where the most recent press happened, in screen space. Captured from the press itself, so a move later in the same frame doesn't overwrite where a click started, and kept until the next press, so a drag is `position - press_position` for as long as the button is down.

## Constructors

```mojo
@staticmethod
def __init__(out self)
```

## Methods

### `is_pressed`

```mojo
def is_pressed(self, button: MouseButton = MouseButton.LEFT) -> Bool
```

Whether `button` is held right now.

### `just_pressed`

```mojo
def just_pressed(self, button: MouseButton = MouseButton.LEFT) -> Bool
```

Whether `button` went down this frame: true once per click. `press_position` is where it happened.

### `just_released`

```mojo
def just_released(self, button: MouseButton = MouseButton.LEFT) -> Bool
```

Whether `button` came up this frame: true once.

### `events`

```mojo
def events(self) -> ref[self._events] List[MouseEvent]
```

This frame's events, in the order they came: every move, press, release and scroll, each with the pointer's position and its time. Empty on a frame nothing happened.

The fields say where the frame ended; the events keep what they
lose. Three moves in a frame are three `MOVE`s, though `position`
holds only the last, and two clicks in one frame are two `PRESS`es,
each where it happened.
