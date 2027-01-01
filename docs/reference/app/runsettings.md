# RunSettings

```mojo
struct RunSettings
```

A run's settings as a value: what `run` is given.

Its fields are `run`'s keywords, with the same defaults, plus `headless`
and `frames`, so `RunSettings()` holds the defaults and
`run[P](settings)` runs `P` with them. A set that differs from
another in a few settings is made with `with`:

```mojo
var development = RunSettings(width=800, height=600, backend=RenderBackend.GPU)
var release = development.with(mode=WindowMode.FULLSCREEN)
```

`run` applies the command line's flags over the settings it is given,
unless it is passed `command_line=False`, so the person running a program
can change them without editing it. `RunSettings.from_arguments(base)`
reads the same flags into a value.

`run` checks the settings when it is called: a `width` or `height` that
isn't more than 0, or a `frames` that isn't, stops the program there.

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `title: Optional[String]`: The text in the window's title bar, or `None` for the name of the program's struct in words. `None` by default.
- `mode: WindowMode`: How the window presents itself. `WindowMode.WINDOWED` by default.
- `width: Int`: The design's width, in units. 1280 by default.
- `height: Int`: The design's height, in units. 720 by default.
- `backend: RenderBackend`: Which renderer draws the frames. `RenderBackend.AUTO` by default.
- `resizable: Bool`: Whether the user can resize the window. `True` by default.
- `antialiasing: Antialiasing`: How much edges are smoothed. `Antialiasing.MEDIUM` by default.
- `autoscale: Autoscale`: How the design size maps onto the window. `Autoscale.FIT` by default.
- `color_scheme: ColorScheme`: The colours the canvas starts in: the frame's background, the starting style's stroke, text, and fill, and every widget, as `canvas.set_color_scheme` sets them. `ColorScheme.light()` by default.
- `headless: Bool`: Whether to run without a window, as `run_headless` does: time advances 16 ms a frame, the input is empty, and the window settings are ignored. The run lasts until `app.window.close()`, or until `frames` is reached. `False` by default.
- `frames: Optional[Int]`: How many frames to run before quitting, with a window or without one, frame 1 (`__init__` and the first `update`) included, or `None` to run until the program quits or the window is closed. `None` by default.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    *,
    title: Optional[String] = None,
    mode: WindowMode = WindowMode.WINDOWED,
    width: Int = Int(1280),
    height: Int = Int(720),
    backend: RenderBackend = RenderBackend.AUTO,
    resizable: Bool = True,
    antialiasing: Antialiasing = Antialiasing.MEDIUM,
    autoscale: Autoscale = Autoscale.FIT,
    color_scheme: ColorScheme = ColorScheme.light(primary=Optional(None), on_primary=Optional(None), secondary=Optional(None), on_secondary=Optional(None), tertiary=Optional(None), on_tertiary=Optional(None), error=Optional(None), on_error=Optional(None), surface=Optional(None), on_surface=Optional(None)),
    headless: Bool = False,
    frames: Optional[Int] = None,
)
```

### `from_arguments`

```mojo
@staticmethod
def from_arguments(
    base = RunSettings(title=Optional(None), mode=WindowMode.WINDOWED, width=Int(1280), height=Int(720), backend=RenderBackend.AUTO, resizable=True, antialiasing=Antialiasing.MEDIUM, autoscale=Autoscale.FIT, color_scheme=ColorScheme.light(primary=Optional(None), on_primary=Optional(None), secondary=Optional(None), on_secondary=Optional(None), tertiary=Optional(None), on_tertiary=Optional(None), error=Optional(None), on_error=Optional(None), surface=Optional(None), on_surface=Optional(None)), headless=False, frames=Optional(None)),
) raises -> Self
```

`base` with each setting the command line names changed.

Each setting has a flag named after its keyword: `--title
"Level 1"`, `--mode fullscreen`, `--width 800`, `--height 600`, `--backend gpu`,
`--resizable false`, `--antialiasing off`, `--autoscale extend`,
`--color-scheme light`, `--headless`, and `--frames 60`; a flag's
value can also follow an `=`, as in `--width=800`. `--headless` alone
means `--headless=true`, and `--headless=false` runs in a window. A few
shortcuts name a value directly: `--gpu`, `--cpu`, `--windowed`,
`--maximized`, `--fullscreen`, `--borderless`, `--light`, and
`--dark`. When a setting is
named twice, the last one wins. Arguments it doesn't know
are left for the program.

`--light` and `--dark` keep the colours of a program's own. A `base`
whose scheme is already light, or dark, as asked keeps it. Otherwise
the scheme becomes `ColorScheme.light()` or `ColorScheme.dark()` with
`base`'s own accent colours, such as its `primary`, made darker or
lighter where they would not stand out.

`run` reads these flags on its own. Call this to read them yourself.
To keep one setting from the command line, set it again with `with`
and pass the result to `run` with `command_line=False`:
`RunSettings.from_arguments(base).with(backend=RenderBackend.CPU)`.

Raises when a flag's value is missing or isn't one the setting
takes, such as `--width abc`, and when a shortcut is given a value,
such as `--gpu=false`.

## Methods

### `with`

```mojo
def with(
    self,
    *,
    title: Optional[String] = None,
    mode: Optional[WindowMode] = None,
    width: Optional[Int] = None,
    height: Optional[Int] = None,
    backend: Optional[RenderBackend] = None,
    resizable: Optional[Bool] = None,
    antialiasing: Optional[Antialiasing] = None,
    autoscale: Optional[Autoscale] = None,
    color_scheme: Optional[ColorScheme] = None,
    headless: Optional[Bool] = None,
    frames: Optional[Int] = None,
) -> Self
```

These settings with the ones named changed, and the rest kept.

`settings.with(mode=WindowMode.FULLSCREEN)` is `settings` in full
screen. A setting left out keeps its value, so `with` can't take
away a title or a frame limit: assign `settings.frames = None` for
that.
