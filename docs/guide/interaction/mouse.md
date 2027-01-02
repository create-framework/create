# Mouse

`app.input` tells a program where the pointer is, how it moved, which buttons are held, and how far
the wheel turned. This page explains each of those, how to find what is under the pointer, and how
to change the pointer's look. What every device has in common (`is_pressed`, `just_pressed`, and
`just_released`) is in [Input](input.md#held-pressed-and-released).

## Buttons

`app.input.is_pressed(button)`, `just_pressed(button)`, and `just_released(button)` ask about a
mouse button: `Mouse.LEFT`, `RIGHT`, `MIDDLE` (pressing the wheel in), or `BACK` and `FORWARD`, the
side buttons some mice have.

```mojo
# In `update`:
if app.input.just_pressed(Mouse.LEFT):  # the left button went down this frame
    self.selected = self.hovered
if app.input.is_pressed(Mouse.RIGHT):  # the right button is held
    # Drag the world: `mouse_movement` is in screen units, so undo the zoom.
    canvas.camera.position -= app.input.mouse_movement / canvas.camera.zoom()
```

`app.input.mouse_button()` is the most recently pressed button, or `Mouse.NONE` before any.

## Position and movement

`app.input` holds the mouse's readings:

- `mouse_position`: where the pointer is, as a `Point`.
- `mouse_press_position()`: where the left button was last pressed, also a `Point`, or another
  button, as in `mouse_press_position(Mouse.RIGHT)`. Each button keeps its own, so a drag with the
  left button is `mouse_position - mouse_press_position()` even if the right one is pressed during
  it.
- `mouse_movement`: how far the pointer moved this frame, as a `Vector`, with y increasing upwards
  like everything else.
- `mouse_wheel`: how far the wheel scrolled this frame, as a `Vector`. Most wheels only scroll up
  and down, in `mouse_wheel.y`; touchpads and tilting wheels also scroll sideways, in
  `mouse_wheel.x`.

The wheel is also four buttons, `Mouse.WHEEL_UP`, `WHEEL_DOWN`, `WHEEL_LEFT`, and `WHEEL_RIGHT`, for
when a notch should do one thing, such as choosing the next item.
`app.input.just_pressed(Mouse.WHEEL_UP)` is true in a frame the wheel turned a whole notch, and the
small scrolls of a touchpad add up to one. A notch is over as soon as it happens, so `is_pressed` is
never true of the wheel. It is an `is_wheel()` event, not a press, and `mouse_button()` leaves it
out.

The positions are in screen space, in the same units as everything else, measured from the centre of
the screen with y increasing upwards (see [Coordinates](../basics/coordinates.md)), and they don't
move with the camera.

## The pointer's whole path

`mouse_position` is where the pointer is at the end of the frame. A quick flick of the mouse passes
through many points on its way there, and `app.input.mouse_events()` keeps every one: it lists
everything the mouse did this frame, in the order it came (see [Every event, in
order](input.md#every-event-in-order)). Each item is a `MouseEvent`, and its methods ask what
happened:

| Method | What happened | Fields that are set |
|---|---|---|
| `event.is_move()` | The pointer moved | `movement` |
| `event.is_press()` | A button went down | `button`, `clicks` |
| `event.is_release()` | A button came up | `button`, `clicks` |
| `event.is_wheel()` | The wheel turned | `wheel` |

Every event also has `position`, where the pointer was at the time, in screen space like
`app.input.mouse_position`, and its `time`. It also has `ctrl`, `shift`, `alt`, and `super_key`,
which say whether each modifier key was held at the time. `is_press` and `is_release` ask about any
button, or about one when you name it: `event.is_press(Mouse.LEFT)`.

`clicks` tells a double click from a single one: it is 1 for the first press, and 2 for a second
that comes soon after it in the same place. The system decides how soon is soon enough, so a double
click feels as it does in every other program:

```mojo
# In `update`: a double click opens, and a click with Shift held adds to the selection.
for event in app.input.mouse_events():
    if event.is_press(Mouse.LEFT) and event.clicks == 2:
        self.open_at(event.position)
    elif event.is_press(Mouse.LEFT) and event.shift:
        self.add_to_selection(event.position)
```

A drawing program that joins the pointer's positions once a frame draws a quick curve as a few
straight lines. Joining the positions of the moves follows the curve as the pointer made it.
Following the presses and releases among the events, rather than asking `is_pressed` once a frame,
starts and ends each line exactly where the button went down and came up:

```mojo
from create import *


struct Sketchbook(Program):
    var last: Point  # where the pointer was at the last event
    var drawing: Bool  # whether the left button is down, event by event

    def __init__(out self, mut app: App, mut canvas: Canvas):
        canvas.disable_autoclear()  # keep what is drawn from frame to frame
        canvas.background(Color.WHITE)
        self.last = app.input.mouse_position
        self.drawing = False

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.stroke(Color.BLACK, thickness=3)
        for event in app.input.mouse_events():
            if event.is_press(Mouse.LEFT):
                self.drawing = True
            elif event.is_release(Mouse.LEFT):
                self.drawing = False
            elif event.is_move() and self.drawing:
                canvas.line(self.last, event.position)
            self.last = event.position


def main() raises:
    run[Sketchbook]("Sketchbook")
```

Two clicks within one frame are two presses, each with its own `position`, while
`mouse_press_position()` holds only the second.

## What is under the pointer

`app.input.mouse_position` is in screen space, but what you draw may be moved by a camera or a
transform. To find what is under the pointer, turn its position into the space the thing was drawn
in:

- `canvas.camera.to_world(app.input.mouse_position)` is the point in the world under the pointer,
  through the canvas's camera.
- `canvas.to_local(app.input.mouse_position)`, called inside a `canvas.transform` block, is the
  point in that block's own coordinates, with the camera and the transform both taken into account.

Then ask the shape whether it holds the point, with `contains`:

```mojo
# In `update`, with a `button: Rectangle` field in the world:
var pointer = canvas.camera.to_world(app.input.mouse_position)
if self.button.contains(pointer) and app.input.just_pressed(Mouse.LEFT):
    self.start_game()
```

How the spaces relate is explained in
[Coordinates](../basics/coordinates.md#screen-world-and-local-space).

## Locking the mouse

At the edge of the screen, `mouse_position` has to stop, but `mouse_movement` keeps counting.
`app.input.lock_mouse()` puts this to use for a first-person camera: it hides the pointer and holds
it inside the window, so the player can keep turning in one direction for as long as they like, with
`mouse_movement` saying how far. Unlock it with `app.input.unlock_mouse()` when a menu needs the
pointer back.

## The cursor

`app.window.set_cursor(...)` sets how the pointer looks, like Processing's `cursor()`. Each `Cursor`
is the system's own cursor for that purpose, so it looks right on every platform:

| Cursor | Use |
|---|---|
| `ARROW` | The usual pointer (the default) |
| `CROSSHAIR` | Precise picking, such as a colour picker or a drawing tool |
| `HAND` | Something that can be clicked, such as a link or a button |
| `TEXT` | Text that can be selected or typed into |
| `WAIT`, `PROGRESS` | Busy, or busy but still usable |
| `MOVE` | Something that can be dragged in any direction |
| `NOT_ALLOWED` | Something that can't be used right now |
| `RESIZE_HORIZONTAL`, `RESIZE_VERTICAL` | Resizing sideways, or up and down |
| `RESIZE_DIAGONAL_RISING`, `RESIZE_DIAGONAL_FALLING` | Resizing diagonally: rising like `/`, falling like `\` |
| `HIDDEN` | No pointer at all, like Processing's `noCursor()` |

Setting any cursor other than `HIDDEN` shows the pointer again. The cursor is only sent to the
window when it changes, so it costs nothing to set it every frame from a hover test:

```mojo
# In `update`:
app.window.set_cursor(Cursor.HAND if self.button.contains(pointer) else Cursor.ARROW)
```

A `UI` shows the hand over its buttons and the I-beam over its text fields by itself, over the
program's own cursor, which comes back as the pointer leaves them (see [The
cursor](../ui/widgets.md#the-cursor)).

Cursors made from an image are not supported.
