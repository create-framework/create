# Region

```mojo
trait Region
```

Geometry with an inside: `Rectangle`, `Circle`, `Ellipse`, `Capsule`, `Triangle`, `Sector`, `Polygon`, and `Shape`: what `overlaps` and `contains` take, and what `canvas.clip` takes. A curve has no inside, so it is not one.

Implements `Copyable`, `Deinitable`, `Geometry`, `Movable`.

## Methods

### `area`

```mojo
def area(self) -> Float64
```

How much room it covers, in square units, its rounded corners taken into account.

### `contains`

```mojo
def contains(self, p: Point) -> Bool
```

Whether `p` is inside, its boundary included.

### `overlaps`

```mojo
def overlaps[S: Region](self, other: S) -> Bool
```

Whether this and `other`, any shape, share any point, their boundaries included.
