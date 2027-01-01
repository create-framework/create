# Autoscale

```mojo
struct Autoscale
```

How the program's design size maps onto the window.

The design size is the coordinate space a program is authored in:
the size passed to `run`, or pinned by `app.window.set_design_size`. It is a property of
the program, not of the display, and a resize or a fullscreen toggle never
changes it. What changes is how it lands on the window:

- `FIT` scales uniformly by `min(w, h)`, centres the design, and paints the
  leftover with `app.window.set_letterbox_color` after the frame is rendered,
  which also clips anything rendered past the design bounds.
  `canvas.width()`/`height()` never move, so a layout written against them
  survives any window size.
- `EXTEND` uses the same scale factor but anchors at the origin and paints
  no bars, so the leftover becomes extra world: `canvas.width()`/`height()` grow
  with the window. Layout must anchor to the origin or to
  `canvas.left()`/`right()`/`bottom()`/`top()`, since design coordinates no
  longer describe the edges.
- `OFF` does not scale the design: `canvas.width()`/`height()` are the
  window's logical pixels, so everything appears at the size the
  system's display settings ask for, on every platform. They are the
  same at any `pixel_density`, and the design size goes unused, so layout has to survive any window size on its own.

`run` starts programs in `FIT`, because `OFF` punishes the obvious way to
write a program: coordinates laid out against the size the author had,
silently rearranged on any other display. `__init__` can pass either other
mode to `app.window.set_autoscale`.

`FIT` pins `canvas.width()`/`height()` to the design size, so a rectangle at a
fixed x is always inside the world by the same margin. `EXTEND` and `OFF`
let a resize move `right()`/`left()`/`top()`/`bottom()` themselves, which
can carry them past an entity between frames: code that reacts to a
boundary under either mode must set an entity's state (position, sign of
velocity) from the boundary, not toggle it, or a window shrunk past the
entity toggles it every frame forever instead of correcting it.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `OFF = Autoscale(Int(0))`
- `FIT = Autoscale(Int(1))`
- `EXTEND = Autoscale(Int(2))`

## Fields

- `value: Int`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

## Methods

### `from_name`

```mojo
@staticmethod
def from_name(name: String) -> Optional[Self]
```

The mode whose constant is `name`, in upper or lower case: `"fit"`, `"extend"`. `None` for an unknown name: for a setting read from a file, where a misspelled constant would have failed to compile.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
