# RowAlign

```mojo
struct RowAlign
```

Where a widget sits across the `Row` it is in, which sets its widgets side by side.

| Alignment | Widget |
|---|---|
| `TOP` | Against the top, as tall as it prefers |
| `CENTER` | In the middle, as tall as it prefers |
| `BOTTOM` | Against the bottom, as tall as it prefers |
| `STRETCH` | Across the whole height (the default) |

Set it for every widget with the row's `align`, or for one with
`ui.add`'s:

```mojo
# In `__init__`, building the `ui` field: a name level with the middle
# of a tall picture.
var line = ui.add(Row(align=RowAlign.CENTER))
var portrait = ui.add(Picture(image), line, height=120)
var name = ui.add(Label("Ada"), line)
```

A widget added with a `height` keeps it, so `STRETCH` centres it. A
`Column`, `Panel`, or `ScrollArea` sets its widgets at its left or right
instead, with a `ColumnAlign`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `TOP = RowAlign(Int(0))`
- `CENTER = RowAlign(Int(1))`
- `BOTTOM = RowAlign(Int(2))`
- `STRETCH = RowAlign(Int(3))`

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
