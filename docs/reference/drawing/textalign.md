# TextAlign

```mojo
struct TextAlign
```

Where text sits against its position, and how its lines line up.

Nine values name a point of the text's box, as an `Anchor` names one of a
rectangle's, and three more a point of its baseline: the line its letters
stand on, which the tail of a "g" hangs below.

| Alignment | On the position |
|---|---|
| `TOP_LEFT`, `TOP`, `TOP_RIGHT` | The top of the first line |
| `LEFT`, `CENTER`, `RIGHT` | The middle of the text (`CENTER` is the default) |
| `BOTTOM_LEFT`, `BOTTOM`, `BOTTOM_RIGHT` | The bottom of the last line |
| `BASELINE_LEFT`, `BASELINE`, `BASELINE_RIGHT` | The baseline of the first line |

The `LEFT` ones start the text at the position, the `RIGHT` ones end it
there, and the rest centre it. Each line of a longer text is placed that
way on its own, so `TOP_LEFT` gives it a straight left edge.

Use the baseline to stand pieces of text in different sizes or fonts on
one line. The box leaves room below the letters for their tails, more of
it the larger the text, so `BOTTOM` doesn't line them up.

Set with `canvas.text_alignment(alignment)`, `Style(text_alignment=)`, or
`canvas.style(text_alignment=)`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `TOP = TextAlign(Int(0))`
- `CENTER = TextAlign(Int(1))`
- `BOTTOM = TextAlign(Int(2))`
- `LEFT = TextAlign(Int(3))`
- `RIGHT = TextAlign(Int(4))`
- `TOP_LEFT = TextAlign(Int(5))`
- `BOTTOM_LEFT = TextAlign(Int(6))`
- `TOP_RIGHT = TextAlign(Int(7))`
- `BOTTOM_RIGHT = TextAlign(Int(8))`
- `BASELINE = TextAlign(Int(9))`
- `BASELINE_LEFT = TextAlign(Int(10))`
- `BASELINE_RIGHT = TextAlign(Int(11))`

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
