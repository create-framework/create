# move_towards

```mojo
def move_towards(value: Number, target: Number, amount: Number) -> Float64
```

`value` moved up to `amount` closer to `target`, and `target` itself once that reaches it, so it never goes past: a speed, a volume, or a health bar changing at a steady rate. An `amount` below 0 stops the program.

```mojo
def move_towards(value: Number32, target: Number32, amount: Number32) -> Float32
```

`move_towards`, calculated in `Float32`.
