# MouseEvent

```mojo
struct MouseEvent
```

One thing the mouse did this frame: the pointer moving, a button going down or coming up, or the wheel turning. `app.input.mouse_events()` lists them in the order they came.

The mouse's readings say where the frame ended, and the events keep
what they lose: every point the pointer passed through, and where each
of two clicks in one frame happened.

```mojo
# In `update`, with `drawing` and `last` fields: draw the pointer's
# whole path while the left button is held.
for event in app.input.mouse_events():
    if event.is_press(Mouse.LEFT):
        self.drawing = True
    elif event.is_release(Mouse.LEFT):
        self.drawing = False
    elif event.is_move() and self.drawing:
        canvas.line(self.last, event.position)
    self.last = event.position
```

The `is_` methods say what happened. A field the event doesn't use holds
its empty value: `button` is `Mouse.NONE` but for a press or a release,
`clicks` is 0 but for them too, `movement` is zero but for a move, and
`wheel` is zero but for a turn of the wheel.

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `position: Point`: Where the pointer was, in screen space, as `app.input.mouse_position` is.
- `button: Mouse`: The button that went down or came up, for a press or a release.
- `clicks: Int`: Which click in a row it is, for a press or a release: 1 for a single click, 2 for the second of a double click, and so on. The system decides how soon after the last click, and how near to it, one has to come to count.
- `movement: Vector`: How far the pointer moved, in screen units, y up, for a move. It keeps counting where `position` stops, as `app.input.mouse_movement` does.
- `wheel: Vector`: How far the wheel turned: in notches, y up, fractional from a trackpad.
- `ctrl: Bool`: Whether either Ctrl key was held at the time.
- `shift: Bool`: Whether either Shift key was held at the time.
- `alt: Bool`: Whether either Alt key was held at the time.
- `super_key: Bool`: Whether either Super key (Command on a Mac, the Windows key on a PC) was held at the time.
- `time: Float64`: When it happened, in seconds on the `app.time.real_elapsed` clock: the moment the system saw it, not the moment the frame read it, so it is never later than the frame's `real_elapsed`. It is unaffected by the time scale or pause. One that came while `__init__` was running comes before the clock started, and is negative.

## Methods

### `is_press`

```mojo
def is_press(self) -> Bool
```

Whether this is a button going down, whichever it is.

```mojo
def is_press(self, button: Mouse) -> Bool
```

Whether this is `button` going down. Whether a button is held now is `Input.is_pressed`.

### `is_release`

```mojo
def is_release(self) -> Bool
```

Whether this is a button coming up, whichever it is, or let go because the window lost focus.

```mojo
def is_release(self, button: Mouse) -> Bool
```

Whether this is `button` coming up.

### `is_move`

```mojo
def is_move(self) -> Bool
```

Whether this is the pointer moving, by `movement`.

### `is_wheel`

```mojo
def is_wheel(self) -> Bool
```

Whether this is the wheel turning, or a trackpad scrolling, by `wheel`.
