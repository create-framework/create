# run

```mojo
def run[P: Program](
    title: Optional[String] = None,
    mode: WindowMode = WindowMode.WINDOWED,
    width: Int = Int(1280),
    height: Int = Int(720),
    backend: RenderBackend = RenderBackend.AUTO,
    resizable: Bool = True,
    antialiasing: Antialiasing = Antialiasing.MEDIUM,
    autoscale: Autoscale = Autoscale.FIT,
    color_scheme: ColorScheme = ColorScheme.light(primary=Optional(None), on_primary=Optional(None), secondary=Optional(None), on_secondary=Optional(None), tertiary=Optional(None), on_tertiary=Optional(None), error=Optional(None), on_error=Optional(None), surface=Optional(None), on_surface=Optional(None)),
    *,
    command_line: Bool = True,
) raises
```

Open a window and run `P` in it until it quits.

`title` is the text in the window's title bar. Left out, it is the name
of the program's struct, split into words where a capital letter or a
number starts one, so `run[SpaceGame]()` opens a window titled
"Space Game".

`width`/`height` are the design size: the space the program is
**authored** in, and the one `canvas.width()`/`height()`, the canvas edges, and
`Input.mouse_position()` are reported in. They are not a window size that happens to double as one: a
`WINDOWED` or `BORDERLESS` launch opens a window of that size because the
two coincide there, while `FULLSCREEN` and `MAXIMIZED` take the display or
its work area and the design is scaled onto it. `mode=FULLSCREEN` with a
size therefore means *author at that size, present fullscreen*.

The scaling is `autoscale`, `Autoscale.FIT` by default, so a program keeps
its layout on any display:

| call                                          | FIT / EXTEND             | OFF            |
|-----------------------------------------------|--------------------------|----------------|
| `run("T", width=1000, height=1000)`           | design 1000x1000, scaled | world = window |
| `run("T", FULLSCREEN, width=1000, height=1000)`| design 1000x1000, scaled | world = monitor|
| `run("T", WindowMode.FULLSCREEN)`             | design 1280x720, scaled  | world = monitor|

`Autoscale.OFF` is the opt-out, and the only way the size here stops
meaning anything: the design size goes unused and coordinates become
the window's logical pixels, which is how a program authors against the
window rather than against a fixed space, at the size the system's
display settings ask for. `Window.main().set_autoscale(mode)`
switches it later in the run.

`Window.main().set_design_size(w, h)` pins the same space from inside `__init__`, which
is where a program with an opinion of its own states it. The size here is
the shorthand for the common case where the window and the design agree.

`backend` is what draws the frames. `RenderBackend.AUTO`, the default,
draws them on the graphics card, through Vulkan on Linux and Metal on
macOS, and falls back to the CPU on a machine that has none that can.
`RenderBackend.GPU` raises on such a machine instead, and
`RenderBackend.CPU` always draws on the CPU. The frame is the same either
way, apart from tiny differences along antialiased edges, and
`Window.main().backend()` says which one draws it.

`antialiasing` smooths the edges of shapes on either backend
(`Antialiasing.MEDIUM` by default, `OFF` for hard pixels). See
`Antialiasing`.

`color_scheme` is the colours the canvas starts in: the background each
frame is cleared to, the stroke, text, and fill of the style it starts
with, and the widgets (`ColorScheme.light()` by default). The person
running the program can pick `--light` or `--dark`; a program that sets
its own with `canvas.set_color_scheme` overrides both.

The settings can be kept as a value instead, a `RunSettings`, and given
to `run`'s other form, which can also run without a window or for a set
number of frames.

The command line can change every setting: `./game --fullscreen --gpu`.
Its flags are `RunSettings.from_arguments`'s, applied over the settings
given here, and a flag's bad value raises. `command_line=False` ignores
them, for a program that reads such flags itself or keeps its settings
as they are.

A `width` or `height` that isn't more than 0 stops the program.

```mojo
def run[P: Program](
    title: String,
    settings: RunSettings,
    *,
    command_line: Bool = True,
) raises
```

Run `P` with `settings` until it quits: in a window, or without one when `settings.headless` is set.

The settings mean what `run`'s keywords mean. A `frames` limit quits
after that many frames, frame 1 (`__init__` and the first `update`)
included, with a window or without one. A headless run draws as `run_headless` does, 16 ms a frame with no
input, and lasts until `Window.main().close()` or the frame limit; its title and
window settings are ignored.

```mojo
var development = RunSettings(width=800, height=600, backend=RenderBackend.GPU)
run[Game]("Game", development)
```

The command line changes the settings as it does for `run`'s other form,
unless `command_line` is `False`. To let it change all but some, read it
with `RunSettings.from_arguments`, set those again with `with`, and pass
`command_line=False`:

```mojo
run[Game](
    "Game",
    RunSettings.from_arguments(development).with(backend=RenderBackend.CPU),
    command_line=False,
)
```

A `width`, `height`, or `frames` that isn't more than 0 stops the
program.

```mojo
def run[P: Program](settings: RunSettings, *, command_line: Bool = True) raises
```

Run `P` with `settings` until it quits, in a window titled with the name of the program's struct in words, as `run`'s `title` is when left out: `run[SpaceGame](settings)` is `run[SpaceGame]("Space Game", settings)`.

A `width` or `height` that isn't more than 0, or a negative `frames`,
stops the program.
