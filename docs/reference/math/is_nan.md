# is_nan

```mojo
def is_nan(x: Number) -> Bool
```

Whether `x` is NaN, "not a number": what a calculation with no answer gives, such as zero divided by zero or `sqrt(-1)`. NaN is not equal even to itself, so comparing with `==` can't find it.

```mojo
def is_nan(x: Number32) -> Bool
```

`is_nan` for a `Float32`.
