# Mouse

`context.input` tells a program where the pointer is, how it moved, which buttons are held and how
far the wheel turned. This page explains each of those, how to find what is under the pointer and
how to change the pointer's look. What every device has in common (`is_pressed`, `just_pressed` and
`just_released`) is in [Input](input.md#held-pressed-and-released).

## Buttons

`context.input.is_pressed(button)`, `just_pressed(button)` and `just_released(button)` ask about a
mouse button: `MouseButton.LEFT`, `RIGHT`, `MIDDLE` (pressing the wheel in), or `BACK` and
`FORWARD`, the side buttons some mice have.

```mojo
# In `update`:
if context.input.just_pressed(MouseButton.LEFT):  # the left button went down this frame
    self.selected = self.hovered
if context.input.is_pressed(MouseButton.RIGHT):  # the right button is held
    # Drag the world: `mouse_movement` is in screen units, so undo the zoom.
    self.camera.position = self.camera.position - context.input.mouse_movement / self.camera.zoom()
```

`context.input.mouse_button` is the most recently pressed button, or `MouseButton.NONE` before any.

## Position and movement

`context.input` holds the mouse's readings:

- `mouse_position`: where the pointer is, as a `Point`.
- `mouse_press_position`: where the most recent press happened, also a `Point`. It is handy for
  dragging, where what matters is how far the pointer has moved since the button went down.
- `mouse_movement`: how far the pointer moved this frame, as a `Vector`, with y increasing upwards
  like everything else.
- `mouse_wheel`: how far the wheel scrolled this frame, as a `Vector`. Most wheels only scroll up
  and down, in `mouse_wheel.y`; touchpads and tilting wheels also scroll sideways, in
  `mouse_wheel.x`.

The positions are in screen space, in the same units as everything else, measured from the centre of
the screen with y increasing upwards (see [Coordinates](../basics/coordinates.md)), and they don't
move with the camera.

## The pointer's whole path

`mouse_position` is where the pointer is at the end of the frame. A quick flick of the mouse passes
through many points on its way there, and `context.input.mouse_events()` keeps every one: it lists
everything the mouse did this frame, in the order it came (see [Every event, in
order](input.md#every-event-in-order)). Each item is a `MouseEvent`, whose `kind` is one of:

| Kind | What happened | Fields that are set |
|---|---|---|
| `MouseEventKind.MOVE` | The pointer moved | `movement` |
| `MouseEventKind.PRESS` | A button went down | `button` |
| `MouseEventKind.RELEASE` | A button came up | `button` |
| `MouseEventKind.WHEEL` | The wheel turned | `wheel` |

Every event also has `position`, where the pointer was at the time, in screen space like
`context.input.mouse_position`, and its `time`. `event.is_press()` and `event.is_release()` ask
about the left button, or the one you name.

A drawing program that joins the pointer's positions once a frame draws a quick curve as a few
straight lines. Joining the position of every `MOVE` event follows the curve as the pointer made it.
Following the presses and releases among the events, rather than asking `is_pressed` once a frame,
starts and ends each line exactly where the button went down and came up:

```mojo
from create import *


@fieldwise_init
struct Sketchbook(Program):
    var last: Point  # where the pointer was at the last event
    var drawing: Bool  # whether the left button is down, event by event

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Sketchbook:
        canvas.disable_autoclear()  # keep what is drawn from frame to frame
        canvas.background(Color.WHITE)
        return Sketchbook(context.input.mouse_position, False)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.stroke(Color.BLACK, thickness=3)
        for event in context.input.mouse_events():
            if event.is_press():
                self.drawing = True
            elif event.is_release():
                self.drawing = False
            elif event.kind == MouseEventKind.MOVE and self.drawing:
                canvas.line(self.last, event.position)
            self.last = event.position


def main() raises:
    run[Sketchbook]("Sketchbook")
```

Two clicks within one frame are two `PRESS` events, each with its own `position`, while
`mouse_press_position` holds only the second.

## What is under the pointer

`context.input.mouse_position` is in screen space, but what you draw may be moved by a camera or a
transform. To find what is under the pointer, turn its position into the space the thing was drawn
in:

- `camera.to_world(context.input.mouse_position)` is the point in the world under the pointer, when
  a `Camera` is set.
- `canvas.to_local(context.input.mouse_position)`, called inside a `canvas.transform` block, is the
  point in that block's own coordinates, with the camera and the transform both taken into account.

Then ask the shape whether it holds the point, with `contains`:

```mojo
# In `update`, with a `camera: Camera` field and a `button: Rectangle` in the world:
var pointer = self.camera.to_world(context.input.mouse_position)
if self.button.contains(pointer) and context.input.just_pressed(MouseButton.LEFT):
    self.start_game()
```

How the spaces relate is explained in
[Coordinates](../basics/coordinates.md#screen-world-and-local-space).

## Locking the mouse

At the edge of the screen, `mouse_position` has to stop, but `mouse_movement` keeps counting.
`context.input.lock_mouse()` puts this to use for a first-person camera: it hides the pointer and
holds it inside the window, so the player can keep turning in one direction for as long as they
like, with `mouse_movement` saying how far. Unlock it with `context.input.unlock_mouse()` when a
menu needs the pointer back.

## The cursor

`context.set_cursor(...)` sets how the pointer looks, like Processing's `cursor()`. Each `Cursor` is
the system's own cursor for that purpose, so it looks right on every platform:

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
context.set_cursor(Cursor.HAND if self.button.contains(pointer) else Cursor.ARROW)
```

A `UI` shows the hand over its buttons and the I-beam over its text fields by itself, over the
program's own cursor, which comes back as the pointer leaves them (see [The
cursor](../ui/widgets.md#the-cursor)).

Cursors made from an image are not supported.
