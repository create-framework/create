# Camera

```mojo
struct Camera
```

What part of world space maps onto the screen.

`position` is the world point centred on screen; `zoom` scales around it
(1.0 = no scaling). Every canvas has one, `canvas.camera`, which it draws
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
)
```

Centre the camera on `position`. A zoom that is not more than 0 stops the program.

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

### `transform`

```mojo
def transform(self) -> Transform
```

The camera as a `Transform` from world space to screen space: it moves `position` to the origin, then zooms about it by `zoom`.

### `to_world`

```mojo
def to_world(self, screen: Point) -> Point
```

A screen-space point (`app.input.mouse_position`, say) into world space.

The inverse of `transform()`, done in arithmetic rather than through a
general matrix inverse.

### `to_screen`

```mojo
def to_screen(self, world: Point) -> Point
```

A world-space point into screen space.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
