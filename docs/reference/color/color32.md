# Color32

```mojo
comptime Color32
```

A `Color` that calculates in `Float32`, the precision graphics cards calculate in, for a `Shader`. It does everything a `Color` does, and holds the same bytes, so `Color32(color)` makes one from a `Color`, and `Color(color)` turns it back, with nothing lost.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.
