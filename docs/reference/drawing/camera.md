# Camera

```mojo
struct Camera
```

What part of world space maps onto the screen.

`position` is the world point centred on screen; `zoom` scales around it
(1.0 = no scaling), and `rotation` turns the view about it. Every canvas has one, `canvas.camera`, which it draws
through: the frame's canvas keeps it from one frame to the next, so a
camera set up in `__init__` holds until the program moves it. The
default camera behaves exactly like no camera at all.

```mojo
# In `update`:
canvas.camera.position = self.player.position
canvas.image(self.player.image, self.player.position)  # world space
```

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `position: Point`

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    position: Point = Point(Number(SIMD(0)), Number(SIMD(0))),
    zoom: Number = SIMD(1),
    rotation: Number = SIMD(0),
)
```

Centre the camera on `position`, zoomed by `zoom` and turned by `rotation` radians. A zoom that is not more than 0 stops the program.

## Methods

### `zoom`

```mojo
def zoom(self) -> Float64
```

The scale around the camera's position.

### `set_zoom`

```mojo
def set_zoom(mut self, value: Number)
```

Set the scale. A value that is not more than 0 stops the program.

```mojo
def set_zoom(mut self, value: Number, *, about: Point)
```

Set the scale, keeping the world point under the screen point `about` where it is on screen: zooming towards the cursor. A value that is not more than 0 stops the program.

```mojo
# In `update`: the wheel zooms about the cursor.
var zoom = canvas.camera.zoom() * pow(1.15, app.input.mouse_wheel.y)
canvas.camera.set_zoom(
    clamp(zoom, 0.25, 4.0), about=app.input.mouse_position
)
```

### `follow`

```mojo
def follow(
    mut self,
    target: Point,
    delta: Number,
    *,
    half_life: Number = SIMD(0.14999999999999999),
)
```

Move towards `target` for `delta` seconds, smoothly: the camera closes half the gap every `half_life` seconds, so it catches up fast when far behind and gently as it closes in, at the same pace at any frame rate. Call it once a frame, with `app.time.delta`; called twice, it moves twice as far.

A `half_life` that is not more than 0, or a negative `delta`, stops
the program.

```mojo
# In `update`:
canvas.camera.follow(self.player.position, app.time.delta)
```

```mojo
def follow(
    mut self,
    target: Point,
    delta: Number,
    *,
    dead_zone: Rectangle,
    half_life: Number = SIMD(0.14999999999999999),
)
```

Follow `target` as `follow` does, but only once it leaves `dead_zone`, a rectangle in screen space: the camera holds still while the target moves inside it, and then follows just far enough to bring it back to the edge. `Rectangle((0, 0), 200, 120)` is a box about the centre of the screen.

```mojo
# In `update`:
canvas.camera.follow(
    self.player.position,
    app.time.delta,
    dead_zone=Rectangle((0, 0), 200, 120),
)
```

### `keep_inside`

```mojo
def keep_inside(mut self, world: Rectangle, screen: Rectangle)
```

Move the camera the least it takes for its view of `screen` to stay inside `world`, so the screen never shows past the world's edges. `screen` is the screen in screen space, `canvas.bounds()`: the camera doesn't know its canvas. Along a side where `world` is smaller than the view, it centres the view on `world` instead. When the view is turned, it keeps the view's upright bounding box inside. Call it after moving the camera.

A turned `world` stops the program.

```mojo
# In `update`:
canvas.camera.follow(self.player.position, app.time.delta)
canvas.camera.keep_inside(self.level, canvas.bounds())
```

### `rotation`

```mojo
def rotation(self) -> Float64
```

How far the view is turned, in radians counter-clockwise.

### `set_rotation`

```mojo
def set_rotation(mut self, radians: Number)
```

Turn the view to `radians`, counter-clockwise about the camera's position. The world appears to turn the other way, clockwise: set it to a ship's heading less a quarter turn, and the ship always points up the screen.

```mojo
# In `update`:
canvas.camera.set_rotation(self.ship.heading - PI / 2)
```

### `shake`

```mojo
def shake(mut self, strength: Number, seconds: Number)
```

Shake the view for `seconds`, starting `strength` screen units out and settling to nothing, with a slight turn. The shake is kept apart from `position`, so it doesn't fight `follow`, and it runs on the run's clock, as a `Tween` does: nothing has to update it, and it stops when the run's time is paused. The same moment always shakes the same way.

A new shake replaces one still running unless that one is still
moving the view further than `strength`. A negative `strength`, or a
`seconds` that is not more than 0, stops the program.

```mojo
# In `update`:
if self.player.landed_hard():
    canvas.camera.shake(strength=8, seconds=0.3)
```

### `transform`

```mojo
def transform(self) -> Transform
```

The camera as a `Transform` from world space to screen space: it moves `position` to the origin, turns the world back by `rotation`, zooms about it by `zoom`, then moves it by the shake, if any.

### `to_world`

```mojo
def to_world(self, screen: Point) -> Point
```

A screen-space point (`app.input.mouse_position`, say) into world space.

The inverse of `transform()`, done in arithmetic rather than through a
general matrix inverse. It includes the shake, so it says what is
under a screen point as the screen shows it.

### `to_screen`

```mojo
def to_screen(self, world: Point) -> Point
```

A world-space point into screen space, the shake included.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
