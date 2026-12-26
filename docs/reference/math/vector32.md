# Vector32

```mojo
comptime Vector32
```

A `Vector` held in `Float32`, the precision graphics cards calculate in. It does everything a `Vector` does, with `Point32` in the place of `Point`. `Vector32(v)` makes one from a `Vector`, and `Vector(v)` turns it back.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.
