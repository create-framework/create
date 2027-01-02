# Noise32

```mojo
comptime Noise32
```

A `Noise` that calculates in `Float32`, the precision graphics cards calculate in, for a `Shader` to hold as a field. It does everything a `Noise` does, with `Point32` in the place of `Point`, and the same seed gives the same field. `Noise32(noise)` makes one from a `Noise`.

Make it once, outside the shader's `color`: it works out a table of 256
numbers, which every pixel then reads.

Implements `Copyable`, `Deinitable`, `Movable`, `Writable`.
