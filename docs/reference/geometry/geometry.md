# Geometry

```mojo
trait Geometry
```

A piece of geometry: a `Shape` or a `Curve`. What every one of them answers, whichever it is, and a plain value generic code can keep, copy and drop. `contains` and `intersects` between two of them are methods overloaded per type they take, not part of this; `overlaps` is `Shape`'s.

Implements `Copyable`, `Deinitable`, `Movable`.

## Methods

### `bounds`

```mojo
def bounds(self) -> Rectangle
```

The tightest axis-aligned rectangle around it.

### `closest_point`

```mojo
def closest_point(self, p: Point) -> Point
```

Its point nearest `p`: `p` itself inside a `Shape`.

### `center`

```mojo
def center(self) -> Point
```

Its anchor: the point `move_to` places, `position` for a value that has one. It turns and scales with the value, so the value turns in place about it. Each type says which point it is.

### `move_by`

```mojo
def move_by(self, delta: Vector) -> Self
```

It moved by `delta`; this one is unchanged.

### `move_to`

```mojo
def move_to(self, position: Point) -> Self
```

It moved so its `center()` is at `position`; this one is unchanged.
