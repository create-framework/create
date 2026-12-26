# Point32

```mojo
comptime Point32
```

A `Point` held in `Float32`, the precision graphics cards calculate in. It does everything a `Point` does, with `Vector32` in the place of `Vector`. `Point32(p)` makes one from a `Point`, and `Point(p)` turns it back.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.
