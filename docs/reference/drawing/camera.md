# Camera

```mojo
struct Camera
```

What part of world space maps onto the screen.

`position` is the world point centred on screen; `zoom` scales around it
(1.0 = no scaling). A field the program owns and moves on its own
schedule (like `Image` or `Tween`), not something the run loop writes.
`canvas.set_camera(camera)` applies it to every render call from that point on;
the default identity camera behaves exactly like no camera at all.

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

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

A screen-space point (`context.input.mouse.position`, say) into world space.

The inverse of `transform()`, done in arithmetic rather than through a
general matrix inverse.

### `to_screen`

```mojo
def to_screen(self, world: Point) -> Point
```

A world-space point into screen space.
