# Number32

```mojo
comptime Number32
```

A number given to one of Create's `Float32` types, such as the `x` and `y` of a `Vector32`: a `Float32`, an `Int`, a `UInt8`, or a number written out, such as `1.5`. It doesn't take a `Float64` variable: write `Float32(x)`, so that where digits are dropped stays visible.

Implements `Copyable`, `Deinitable`, `Floatable`, `ImplicitlyCopyable`, `Movable`, `RegisterPassable`, `TrivialRegisterPassable`, `Writable`.
