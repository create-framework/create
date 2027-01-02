# ColumnAlign

```mojo
struct ColumnAlign
```

Where a widget sits across the `Column`, `Panel`, or `ScrollArea` it is in, which stacks its widgets from the top down.

| Alignment | Widget |
|---|---|
| `LEFT` | Against the left side, as wide as it prefers |
| `CENTER` | In the middle, as wide as it prefers |
| `RIGHT` | Against the right side, as wide as it prefers |
| `STRETCH` | Across the whole width (the default) |

Set it for every widget with the container's `align`, or for one with
`ui.add`'s:

```mojo
# In `__init__`, building the `ui` field: centred, but for the last.
var menu = ui.add(Column(align=ColumnAlign.CENTER))
var title = ui.add(Label("Paused"), menu)
var resume = ui.add(Button("Resume"), menu, align=ColumnAlign.STRETCH)
```

A widget added with a `width` keeps it, so `STRETCH` centres it. A `Row`
sets its widgets at its top or bottom instead, with a `RowAlign`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `LEFT = ColumnAlign(Int(0))`
- `CENTER = ColumnAlign(Int(1))`
- `RIGHT = ColumnAlign(Int(2))`
- `STRETCH = ColumnAlign(Int(3))`

## Fields

- `value: Int`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
