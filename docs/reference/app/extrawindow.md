# ExtraWindow

```mojo
struct ExtraWindow
```

PROTOTYPE of #311: what `Window("Inspector", 400, 800)` would be. A handle to a window that Create owns: copies name the same window, and dropping one closes nothing.

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, title: String, width: Int, height: Int) raises
```

Open the window.

## Methods

### `canvas`

```mojo
def canvas(self) raises -> ref[MutUntrackedOrigin] Canvas
```

The window's canvas for this frame: the same one however often it is asked for. A window whose canvas isn't asked for in a frame keeps its last image. Bind it with `ref`; it is gone after the frame.

### `is_open`

```mojo
def is_open(self) raises -> Bool
```

### `is_hovered`

```mojo
def is_hovered(self) raises -> Bool
```

### `is_focused`

```mojo
def is_focused(self) raises -> Bool
```

### `close`

```mojo
def close(self) raises
```

Close it once the frame ends.
