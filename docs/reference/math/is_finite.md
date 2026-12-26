# is_finite

```mojo
def is_finite(x: Number) -> Bool
```

Whether `x` is an ordinary number: neither NaN nor infinite. The check to make before using a result that may have divided by zero.

```mojo
def is_finite(x: Number32) -> Bool
```

`is_finite` for a `Float32`.
