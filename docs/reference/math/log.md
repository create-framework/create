# log

```mojo
def log(x: Number) -> Float64
```

The natural logarithm of `x`, in base *e*: the power *e* must be raised to to give `x`, the inverse of `exp`. NaN for a negative `x`, and minus infinity for 0.

```mojo
def log(x: Number32) -> Float32
```

`log`, calculated in `Float32`.

```mojo
def log(x: Number, *, base: Number) -> Float64
```

The logarithm of `x` in `base`: the power `base` must be raised to to give `x`, so `log(1000, base=10)` is 3 and `log(8, base=2)` is 3. Exact when `x` is a whole power of `base`, so `Int(log(243, base=3))` is 5, not 4. A base below 1, such as 0.5, works; a base of 0 or less, or of exactly 1, has no logarithm and gives NaN.

```mojo
def log(x: Number32, *, base: Number32) -> Float32
```

`log` in `base`, calculated in `Float32`.
