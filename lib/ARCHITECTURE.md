# Architecture

This page describes how Create's source is organised. It covers which package owns what, how a frame
passes through the packages, which package may import which, why much of Create's internal machinery
is compiled into a shared library, `libcreate`, and what makes a name public. How to write the code
itself is in [lib/src/CONTRIBUTING.md](src/CONTRIBUTING.md). Where a package's internals need more
explaining, a README beside its code goes into the details; see [Package
internals](#package-internals).

## Module layout

| Module | Path | Responsibility |
|---|---|---|
| root | `lib/src/create/__init__.mojo` | The preamble: star-imports all fourteen subpackages below |
| `app` | `lib/src/create/app/` | `Program`, `RunSettings` (`run`'s settings as a value, which `run` also reads from the command line), the run state (`Context` and its `Window`), the run loops (windowed, GPU, headless), `step`, folding events into the devices, waiting for one in `FrameMode.ON_DEMAND`, `WindowMode`, `Cursor` |
| `input` | `lib/src/create/input/` | `Input`, the run's input, which `Context` holds: every press of a key, mouse button, gamepad button or action through one overloaded call, the devices' readings and event logs, each player's actions, the input settings (mouse lock, text input, clipboard) and rumble, over private per-device state (`_KeyboardState`, `_MouseState`, `_GamepadState`, `_ActionMapState`); `Key`, `Mouse`, `Gamepad`; the events each device keeps in order (`KeyboardEvent`, `MouseEvent`, `GamepadEvent`, their kinds, `GamepadAxis`); what actions are bound with: `Action`, `Binding`, with `Stick` and `GamepadAxis` for an axis or a vector |
| `drawing` | `lib/src/create/drawing/` | `Canvas` and its `with`-block guards, `Drawable` (a program's own type drawn by `canvas.draw`), how every shape and curve is drawn, `Style` (a set of style changes, layered with `over`) and `OptionalFill` (the type of its `fill=` keyword, a colour or a gradient), `Camera`, `Antialiasing`, `Autoscale`, `Align` (text anchoring), `StrokeCap`, `StrokeJoin`, `StrokeDash`, `StrokeAlign`, `FileNaming` (how a capture's file is named), `Gradient` (with the ramp and dither both backends share) and its `GradientStop`, `RenderBackend` (`run`'s CPU/GPU choice), text layout, the command buffer, both backends (CPU rasteriser, GL 3.3) |
| `color` | `lib/src/create/color/` | `Color`, `BlendMode`, `ColorScheme` (the colours of a scheme, light, dark or from a seed), `ColorRole` (a colour named by what it is for) and `OptionalColor` (the type of a style's colour keywords, a colour or a role) |
| `math` | `lib/src/create/math/` | `Point`, `Vector`, `Transform`, `Matrix` and its functions, `Number` (the type of number parameters, an `Int` or a `Float64`), `OptionalNumber` (the type of number keywords such as `blur=12`), `Random`, `Noise`, `Easing`/`ease`, `PI`/`TAU`, `lerp`, `map` and the other scalar helpers, and the maths functions (`sin`, `sqrt`, `log`, `clamp`, …), which take a `Number` |
| `time` | `lib/src/create/time/` | `Time` (the frame clock `Context` ticks, with the time scale and pause, the frame count and rate, and the frame pacing with `FrameMode`), `Clock` and the run clock that playheads read (`_run_clock`), `DateTime` (the wall clock) |
| `files` | `lib/src/create/files/` | A program's own files: `load_text`/`save_text`, `list_folder`, `make_folder`, `path_exists`, `save_path` (a per-user folder for saves and settings), and `source_path`, which resolves a path against the calling source file as every loader does |
| `geometry` | `lib/src/create/geometry/` | The shapes (`Rectangle`, `Circle`, `Ellipse`, `Capsule`, `Triangle`, `Sector`, `Polygon`, `Shape`, `Line`, `Arc`), `FillRule`, `Bezier`, `Spline`, `Path` (an open line of pieces, which `close()` makes a `Shape`), the `Geometry`/`Region`/`Curve` traits, `overlaps`/`contains`/`intersects`, corner rounding's maths. Values and tests only: how a shape is drawn is `drawing`'s. One file per shape; `_collider.mojo` decides every test between a `Circle`, `Capsule`, `Rectangle`, `Triangle` or `Line` as a convex core grown by a radius, and `_rings.mojo` every test of a region of straight edges, a `Polygon` or a `Shape`'s outlines flattened. `_outline.mojo` holds the outline a `Path` and a `Shape` both keep, and `_chain.mojo` the maths a `Spline` and a `Path` share as chains of Béziers |
| `image` | `lib/src/create/image/` | `Image` (BMP/PNG/JPEG), `PixelBuffer` |
| `animation` | `lib/src/create/animation/` | The playheads: `Tween`, and `Animation` (a sprite's frames) with its `Animator`. Each keeps time off the run clock |
| `text` | `lib/src/create/text/` | `Font` (FreeType faces, glyph rasterisation), `FontWeight`, the packaged Noto faces (compiled in: `_noto.mojo`, generated from `fonts/`) |
| `audio` | `lib/src/create/audio/` | `Sound` (WAV/OGG/FLAC/MP3), `Audio` (the device), `Playback` |
| `data` | `lib/src/create/data/` | `Table`/`TableRow` (CSV/TSV), `JSON`, `JSONKind` |
| `ui` | `lib/src/create/ui/` | The widgets, each a value a program updates and draws with `canvas.draw` (`Button`, `Checkbox`, `Switch`, `ChoiceGroup`, `Tabs`, `Slider`, `ProgressBar`, `TextField`, `NumberField`, `Dropdown`, `Label`, `Panel`), and the traits they share (`Widget`, `Hoverable`, `Clickable`); `UI`, the tree that keeps widgets together, lays them out (`Column`, `Row`, `Space`, with `grow`, `width`, `height` and `align` given to `ui.add`; panels and scroll areas stacking as a column does; a widget placed by hand measured from what it is in, and moved with `ui.place` or by setting its `rect`) and scrolls them (`ScrollArea`), draws popups such as a dropdown's list and tooltips (`ui.set_tooltip`) over everything, moves focus between them and shares the devices with other `UI`s, reached through `WidgetHandle`s; `StateLayers` and `FocusRing`; the theme a widget's look is resolved from, and the text editing behind `TextField` (`_TextBuffer`) |
| `_bytes` | `lib/src/create/_bytes.mojo` | Internal leaf: little-endian integers, C strings, base64 |
| `_path` | `lib/src/create/_path.mojo` | Internal leaf: `_caller_relative`, how every public function taking a file path resolves it against the caller's source file |
| `_library` | `lib/src/create/_library.mojo` | Internal leaf: `load_library`, every FFI binding's way to open a shared library (by soname, `.so.N`/`.N.dylib`, the pixi environment first) |
| `_native` | `lib/src/create/_native.mojo` | Internal leaf: opens the compiled library, `libcreate`, and passes values to it by address (see [The compiled library](#the-compiled-library)) |
| `_stop` | `lib/src/create/_stop.mojo` | Internal leaf: `_stop`, how a public function stops the program over a mistake in it, naming the program's line (see [Failures and error messages](src/CONTRIBUTING.md#failures-and-error-messages)) |
| `_window` | `lib/src/create/app/_window/` | `app`'s internal platform layer: `CPUWindow`, `GLWindow`, typed `Event`s, SDL3 video bindings |

## How a frame runs

A program's frame passes through three packages: `app` runs the loop, `input` holds what the user
did, and `drawing` turns what the program draws into pixels.

1. **`run[P]` starts the run** (`app`). It seeds the `Context` from its arguments, and branches once
   on `backend` into the CPU loop or the GL one; `run_headless`, and `run` with `headless` set, run
   a loop of each kind too.
2. **Frame 1 starts with `create`.** The loop derives the viewport (the design size mapped onto the
   window), then `first_step` calls `create` and frame 1's `update` on the same canvas, presents
   what they drew, and starts the clock.
3. **Every later frame**, the loop pumps the window's events (from `_window`) and folds them into
   the `Context`'s devices with `apply_events`, ticks `context.time`, then calls `step`, which reads
   every player's actions from the devices (`context.input._read_actions`), builds a fresh `Canvas`
   (`context._new_canvas`) and calls `update`. Once `update` returns, it acts on the built-in
   actions the run handles itself, full screen and quit (`context._apply_builtin_actions`).
4. **A render call records, never paints** (`drawing`). Each `Canvas` call appends a command to the
   frame's `Backend`, carrying the style and transform as they were when the call was made.
5. **Presenting replays the frame**: on the CPU, the commands are rasterised onto the window's
   pixels; on the GPU, they are tessellated into one vertex buffer and drawn through OpenGL 3.3.
   Pixel reads and captures replay on the CPU either way, so both backends read the same pixels.

```mermaid
flowchart LR
    run["run[P]: seed the Context, pick the backend"] --> viewport["Derive the viewport"]
    viewport --> first["first_step: create, then frame 1's update"]
    first --> record["Render calls record commands<br/>into the frame's Backend"]
    record --> present{"Present"}
    present -->|CPU| raster["Rasterise onto the window's pixels"]
    present -->|GPU| gl["Tessellate, draw through OpenGL 3.3"]
    raster --> pump["Pump the window's events"]
    gl --> pump
    pump --> apply["apply_events: fold them into<br/>keyboard, mouse, gamepads"]
    apply --> tick["Tick context.time"]
    tick --> step["step: read the actions, fresh Canvas,<br/>call update, act on the built-ins"]
    step --> record
```

Every loop runs frame 1 through `first_step` and every later one through `step`, so the loops can
differ only in how a frame starts and where its pixels go. The details are in the
[`app`](src/create/app/README.md) and [`drawing`](src/create/drawing/README.md) READMEs.

## Layering

The packages form five layers, named after what they hold. A package imports only from the layers
further in and from the leaves; within a layer, `app` imports `input` and `animation` imports
`image`:

| Layer | Packages | Import from `create` |
|---|---|---|
| UI | `ui` | `app`, `drawing`, `input`, `geometry`, `color`, `text`, `math`, `_native`, `_stop` |
| Application | `app`, `input` | `app`: `input`, `drawing`, `image`, `color`, `math`, `time`, `_native`, `_stop`; `input`: `math`, `_stop` |
| Drawing | `drawing` | `geometry`, `color`, `image`, `animation`, `text`, `math`, `_bytes`, `_library`, `_path`, `_native`, `_stop` |
| Media and data | `image`, `text`, `audio`, `animation`, `data`, `files` | `animation`: `image`, `math`, `time`, `_native`, `_path`, `_stop`; `image`: `color`, `_bytes`, `_library`, `_native`, `_path`, `_stop`; `audio`: `math`, `_bytes`, `_library`, `_native`, `_path`, `_stop`; `text`: `_bytes`, `_library`, `_native`, `_path`; `data` and `files`: `_native`, `_path`, `_stop` |
| Core | `math`, `color`, `time`, `geometry` | `math`: `_stop`; `time`: `math`, `_stop`; `color`: `math`; `geometry`: `math`, `_stop` |
| Leaves | `_bytes`, `_library`, `_path`, `_native`, `_stop` | Nothing |

`scripts/lint/layering.py` holds the same table as data, and `pixi run lint` checks every import
against it. Its `layering-doc` rule fails when the table or the import graph below disagrees with
it, so change all three together.

Core is a layer's name, not a package: its five packages sit at the top level like the others. Each
layer encloses the layers it may import from; the leaves sit outside, and every layer may use them:

```mermaid
flowchart TB
    subgraph uiRing["Layer 5: UI"]
        direction TB
        ui["ui"]

        subgraph appRing["Layer 4: Application"]
            direction TB
            subgraph appRow[" "]
                direction LR
                app["app"] ~~~ input["input"]
            end

            subgraph drawingRing["Layer 3: Drawing"]
                direction TB
                drawing["drawing"]

                subgraph assetRing["Layer 2: Media and data"]
                    direction TB
                    subgraph assetRow[" "]
                        direction LR
                        image["image"] ~~~ textPkg["text"] ~~~ audio["audio"] ~~~ animation["animation"] ~~~ data["data"] ~~~ files["files"]
                    end

                    subgraph centre["Layer 1: Core"]
                        direction LR
                        math["math"] ~~~ colorPkg["color"] ~~~ timePkg["time"] ~~~ geometry["geometry"]
                    end

                    assetRow ~~~ centre
                end

                drawing ~~~ assetRing
            end

            appRow ~~~ drawingRing
        end

        ui ~~~ appRing
    end

    subgraph leaves["Shared top-level leaves"]
        direction LR
        bytes["_bytes.mojo"] ~~~ library["_library.mojo"] ~~~ pathLeaf["_path.mojo"] ~~~ native["_native.mojo"] ~~~ stop["_stop.mojo"]
    end

    uiRing ~~~ leaves
    style assetRow fill:transparent,stroke:transparent
    style appRow fill:transparent,stroke:transparent
```

Each package's imports, as a graph; every arrow points inwards. The leaves `_bytes`, `_library`,
`_path`, `_native` and `_stop` are left out, and so are `data` and `files`, which import only those
leaves and which no package here imports:

```mermaid
flowchart TD
    image --> color
    ui --> math
    drawing --> color
    app --> drawing
    ui --> color
    drawing --> geometry
    ui --> drawing
    drawing --> math
    app --> input
    animation --> time
    animation --> image
    geometry --> math
    drawing --> animation
    drawing --> image
    drawing --> text
    ui --> geometry
    app --> time
    ui --> input
    app --> math
    ui --> text
    app --> image
    app --> color
    animation --> math
    input --> math
    ui --> app
    color --> math
    audio --> math
    time --> math
```

The rules behind it, and what each one buys:

- **`ui`** is the top layer's only package, and nothing imports it. An image in a `UI` is
  `drawing`'s `Picture`, so `ui` doesn't name `image`.
- **`_window`** is `app`'s platform layer, inside it as `app/_window`. It imports nothing from
  `create` but `_library`, nothing outside `app` uses it, and nothing re-exports it.
- **`input`** sits in the application layer beside `app`, the code that fills it, and only `app` and
  `ui` import it, so nothing in drawing, media and data or Core can depend on what the user did. Its
  devices are plain state: `app`'s `apply_events` folds each window event in through one
  `_`-prefixed method per kind (`keyboard._key_down`, `mouse._button_down`, …), so `input` never
  sees an `Event` and `_window` stays `app`'s alone.
- **`drawing` never imports `app`** (it would be a cycle), so it works without a run loop. The
  settings that map the design onto the window therefore reach `drawing` as plain values: in `app`,
  `context.window._set_viewport(state, …)` passes the design size and autoscale in, and
  `context._new_canvas(state^)` builds the frame's canvas. Frame-wide drawing settings live on
  `_PersistentCanvasState` itself.
- **`drawing` uses `image`, `animation` and `text` only by name.** Only `canvas.image`'s overloads,
  `canvas.snapshot` and `Picture`, which holds the `Image` it draws, name `Image`, and
  `canvas.image(animator, …)` names `Animator`. `Style`, `canvas.font` and text layout refer to the
  `Font` type, and `_raster.blit_glyph` takes a `_GlyphInfo` by its internal path. A `drawing`
  function that needs pixels takes a pointer plus width/height, not an image type.
- **`animation`** holds the playheads: `Tween`, and `Animator` with the asset it plays, `Animation`.
  This mirrors `audio`, which holds `Playback` beside the `Sound` it plays. It is the only package
  that reads the run clock, so `math` and `image` stay free of time. It imports `math` for the
  easing curves and `image` for the frames.
- **`files`** is the public home for a program's own files. The file helpers it builds on stay in
  the `_path` leaf, so a package with a loader, such as `image`, reads and writes files without
  importing `files`. It holds platform code, the folder `save_path` picks on each system, which is
  why it sits here rather than in Core.
- **Core** is what every other layer builds on. It loads no libraries (`time`'s `DateTime` calls
  libc directly), holds no platform code and knows nothing about drawing.
  - **`geometry`** holds values and their tests, so collision code (`overlaps`, `contains`) never
    sees `drawing`: `drawing` decides how each shape and curve is drawn.
  - **`color`** sits below `image` so that `Image.pixel` can return a `Color` without a
    `drawing`↔`image` cycle. It holds `ColorScheme` and `ColorRole` too, so a `Style` in `drawing`
    can name a colour by role and the canvas can resolve it, with `ui` drawing in the same schemes.
    `Gradient` is `drawing`'s, not `color`'s: it has points, and a transform that fits it to a
    shape, so it is drawing paint, like `StrokeDash`, rather than a colour value.
  - **`time`** holds the layer's only shared state, the run clock `_run_clock`. It is process-wide,
    and `app` copies `Context.time` into it once a frame, so a playhead can read the time without
    the clock being passed to it as an argument.
- **The leaves** are re-exported by nothing.
  - **`_path`** is imported by every package that has a public function taking a file path;
    `files`'s `source_path` is its public face. How such a function uses it is in
    [lib/src/CONTRIBUTING.md](src/CONTRIBUTING.md#file-paths).
  - **`_library`** is imported by every package with FFI bindings, `_window` included. How a binding
    uses it is in [lib/src/CONTRIBUTING.md](src/CONTRIBUTING.md#shared-libraries).
  - **`_native`** is how a package reaches the compiled library, which holds its machinery:
    `drawing`, `app` and `ui`, and the loaders in `image`, `animation`, `text`, `audio`, `data` and
    `files`. See [The compiled library](#the-compiled-library).
  - **`_stop`** is imported by every package with a public function that stops the program over a
    mistake in it. How such a function uses it is in
    [lib/src/CONTRIBUTING.md](src/CONTRIBUTING.md#stopping-the-program).

## The compiled library

Create's machinery, the parts of the library a program reaches through `run` but never names, is
compiled once into a shared library, `libcreate` (`lib/src/native/libcreate.mojo`, built by `pixi
run native`), and a program calls into it. That machinery is:

- the loops, the window, both replays, text layout and the capture encoders, with the checks
  `snapshot`, `save_image` and `start_recording` make and the building of an offscreen `Canvas`;
- a `UI`'s tree: its widgets, which the library builds, keeps and drops (`ui.add`, `ui[handle]`,
  `ui.remove`), and its update and drawing (`UI.update` and `UI.draw_to`);
- a widget's own update, drawing and look, for a widget used outside a `UI` (`widget.update`,
  `canvas.draw(widget)` and its constructor);
- every loader and save: reading and decoding an `Image`, an `Animation`'s frames, a `Font`, a
  `Sound`, parsing and saving `JSON` and a `Table`, and `load_text` and `save_text`. The program
  resolves the path, where the calling line is known, and the library reads the file.

The reason is build time. A program is compiled from source, along with every function in Create it
reaches. If this machinery were compiled into each program, it would make even small programs
compile very slowly. The compiler's cache wouldn't help, since its entries are per program and any
edit to the program misses them. What a program does name, such as the value types and `Canvas`'s
recording calls, is compiled into the program itself and inlined there.

- **Both halves, the program and the library, come from the same source,** so a struct has the same
  layout in each, and a value crosses as its address: `_native.address(canvas)` on the program's
  side, `_native.at[Canvas](…)` on the library's. Both allocate through the Mojo runtime's shared
  allocator, and `_Global`s are process-wide, so a value allocated on one side may be dropped on the
  other. The library refuses a program whose `Context`, `Canvas` or `Backend` has a different size,
  or whose `UI` tree's types do (`_UI_LAYOUT`), or whose widget, `Image`, `Font` or other value it
  is handed or fills has a different size (`layout_of`), the sign of another version. A size can
  stay the same across a change of layout, so the check catches most mismatches rather than every
  one; in a checkout, the stale-source check below catches the rest.
- **A call site reaches the machinery through an entry point, even in the library's own build.** It
  calls the library's entry point through `_native.entry`, which inside the library finds the
  library itself. A branch that called the machinery directly in the library alone would still cost
  every program that reaches the call site: the compiler checks both branches of a `comptime if`, so
  the program would work through everything the direct call reaches. An entry point takes addresses,
  and one that can fail writes the error's message into a `String` and returns `False`, which the
  program's side raises again: an error can't unwind through C.
- **A value the other side writes lives in a `_native.Slot`,** a heap cell, never in a plain local:
  an error message, a result, the program `run` keeps. The compiler sees an address only as an
  `Int`, so it can keep using a local's initial value after the call and miss what was written. A
  value passed only by address is kept alive past the call by hand (`_ = settings^`), since a local
  is dropped after its last use. For the same reason, `BackendHandle[]` returns a reference tied to
  the handle's origin, never an untracked one, or the handle could be dropped while the reference is
  in use.
- **What crosses:** `run` and `run_headless` hand the library a `_Driver` (`app/_driver.mojo`), the
  program's `create` and `update` as two C callbacks, and the loops call it wherever they need the
  program. `Canvas` keeps its `Backend` behind a `BackendHandle`, which the library builds and
  drops, and calls into it for the reads, captures, text measurement and image interning; the
  recording calls write the command buffer through `handle[]`.
- **The CPU replay's threads are the library's.** The CPU replay draws a large frame in tiles of
  rows on a pool of threads (`drawing/_pool.mojo`), which the library starts once and keeps for the
  run. Its workers run only the replay's drawing, never a program's code: `create` and `update` run
  on the thread that called `run`, and a frame's commands are recorded before any worker draws them.
  `CREATE_THREADS` sets how many threads the pool has (see the [`drawing`
  README](src/create/drawing/README.md#tiles-and-threads)).
- **Where it is found:** at `CREATE_LIBRARY`, which the pixi activation and the test scripts set;
  then in `$CONDA_PREFIX/lib`, where the conda package installs it; then, on macOS, as
  `@rpath/libcreate.dylib`; then by its bare name.
- **A stale library is refused.** Where the source a program was compiled from is still on disk (a
  checkout), a library older than any `.mojo` file in it would run the code from before the edit, so
  `_native` refuses it and names the file. `lib/scripts/build.sh` copies a library from its cache
  when one was built from the same source and compiler, and the copy is newer than the source, so a
  checkout that only changes the files' times is cleared by `pixi run native`.

A new call from source into the machinery (a canvas method that replays, say) goes through an entry
point the same way, so that a program doesn't compile the machinery behind it. So does a check whose
stop message formats values, such as a `Rectangle`, when the call already crosses: the program's
line crosses with it in a `Slot[SourceLocation]`, and the stop still names it.

`pixi run check-program-size`, run in CI, checks that a call doesn't reach the machinery directly:
it counts the functions the IR of three programs defines (`mojo build --emit llvm`, then its
`define`s): hello, a program with a `UI` (`lib/scripts/program_size/ui.mojo`) and one calling every
loader (`lib/scripts/program_size/loaders.mojo`). A call reaching the machinery directly multiplies
the count. The count doesn't follow build time in general, since a few functions can cost the
compiler seconds:

- **A large value kept in a field** costs the optimiser time on every move of the program's struct,
  growing faster than its fields. So a widget keeps its look, several resolved styles, behind an
  `ArcPointer` (`ui/_standalone.mojo`, `_Looked`). A `Style` keeps its 26 optional parts behind one
  too (`drawing/style.mojo`, `_StyleParts`), so copying or dropping a style, which every widget's
  constructor does several times, costs a reference count rather than a branch for each part.
- **A value built and dropped costs nothing** once optimised, since the optimiser deletes it: to
  measure what a call costs, keep its result.

To measure the build time itself, `pixi run benchmark-compile` builds a program for each package and
one using them all, and compares them with another commit's library (see [Compile
time](CONTRIBUTING.md#compile-time)).

## Imports and public surface

A program writes `from create import *`. Code inside the library imports by name from the package
that owns the name (`from create.geometry import Circle`). Starring a single subpackage is no
substitute for the root import: a subpackage exports only the names it owns, so it leaves out the
types its own functions take.

- The root has no names of its own: it star-imports the fourteen subpackages. Never add a name
  there; add it to the owning subpackage.
- A subpackage exports only what it owns, never a lower layer's symbol or the standard library's.
  The common maths functions a sketch needs (`sqrt`, `sin`, `cos`, `atan2`, `clamp`, `floor`, …) are
  `math`'s own, taking a `Number`, so a sketch has them without a second import, as in Processing.
  Mojo builtins (`abs`, `min`, `max`, `round`, `pow`) are already in scope, and `math` doesn't
  shadow them.
- Public surface is exactly what an `__init__.mojo` lists. A new declaration is internal unless it
  is added to one in the same change: `_module.mojo` for a wholly internal file, `_name` for an
  internal declaration in a public module. Tests reach internals by explicit path.
- A public type's field whose type is internal has a `_` name. Mojo has no private initialiser, so a
  constructor meant only for the library takes only `_`-prefixed keyword-only arguments
  (`JSON(_document=…, _index=…)`). The keywords mark it as the library's own, even though its
  signature shows an internal type.

## Package internals

Where a package's internals need explaining, its README does so:

- [`lib/src/create/drawing/README.md`](src/create/drawing/README.md): the command buffer, both
  backends, and how each feature (gradients, curves, clips, shadows, text, …) reaches them.
- [`lib/src/create/app/README.md`](src/create/app/README.md): the run loops, their order at startup,
  and how events, the window's settings and the clipboard flow.
- [`lib/src/create/ui/README.md`](src/create/ui/README.md): a widget's update and look, how a `UI`
  lays out, hit-tests and draws its widgets, focus and the device claims, and how styles and state
  colours are resolved.

How tests are written and run, and how the GPU is covered, is in
[lib/tests/README.md](tests/README.md).
