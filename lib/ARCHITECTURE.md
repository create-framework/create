# Architecture

This page describes how the Create library's source is organised. It covers which package owns what,
how a frame passes through the packages, which package may import which, what makes a name public,
and why much of Create's internal machinery is compiled into a shared library, `libcreate`. How to
write the code itself is in [lib/src/CONTRIBUTING.md](src/CONTRIBUTING.md). Where a package's
internals need more explaining, a README beside its code goes into the details; see [Package
internals](#package-internals).

## Module layout

| Module | Path | Responsibility |
|---|---|---|
| root | `lib/src/create/__init__.mojo` | Star-imports the fourteen subpackages below, and has no names of its own |
| `ui` | `lib/src/create/ui/` | The widgets, and `UI`, the tree that lays them out, scrolls them, moves focus between them, and draws popups over them |
| `app` | `lib/src/create/app/` | Running a program: `Program`, `run` and its `RunSettings`, `Window`, `TestRun`, and the loops that drive each frame |
| `_platform` | `lib/src/create/app/_platform/` | `app`'s internal platform layer: `CPUWindow`, `GPUWindow`, typed `Event`s, SDL3 video bindings |
| `input` | `lib/src/create/input/` | What the user did: `Input`, the keyboard, mouse, and gamepads, and the actions bound to them |
| `drawing` | `lib/src/create/drawing/` | Turning what a program draws into pixels: `Canvas`, `Style`, `Camera`, `Gradient`, `Pattern`, `Drawing` (SVG files, read with `data`'s `XML`), text layout, the command buffer, both backends (the CPU's, and the GPU's through SDL's GPU API), and the writer that turns the commands into an SVG |
| `image` | `lib/src/create/image/` | `Image` (BMP/PNG/JPEG), its filters (`blur`, `gray`, `threshold`, …), cropping, masking, and blending, and the PNG writer that saves it and the canvas's captures, `PixelBuffer`; the `Shader` trait and the `Pixel` it shades; the Gaussian blur passes the shadows share |
| `text` | `lib/src/create/text/` | `Font`, `FontWeight`, and the packaged Noto faces |
| `audio` | `lib/src/create/audio/` | `Sound` (WAV/OGG/FLAC/MP3), `Audio` (the device, its audio clock, and what it plays measured), `Playback`, `Microphone`, and synthesis: `Synth`, `Oscillator`, `Envelope`, `Filter` |
| `animation` | `lib/src/create/animation/` | The playheads: `Tween`, and `Animation` (a sprite's frames) with its `Animator` |
| `data` | `lib/src/create/data/` | `Table`/`TableRow` (CSV/TSV), `JSON`, `JSONKind`, `XML` |
| `files` | `lib/src/create/files/` | A program's own files: reading and saving text, folders, `save_path`, and `source_path` |
| `math` | `lib/src/create/math/` | `Point`, `Vector`, `Transform`, `Number`, `Random`, `Noise`, easing, and the maths functions, which take a `Number`; and `Point32`, `Vector32`, and `Number32`, their `Float32` forms, for a `Shader` |
| `color` | `lib/src/create/color/` | `Color`, `BlendMode`, and the colour schemes and roles a style can name |
| `time` | `lib/src/create/time/` | `Time` (the frame clock, which playheads read too), `Clock`, and `DateTime` (the wall clock) |
| `geometry` | `lib/src/create/geometry/` | Shapes and curves as values, and the tests between them (`overlaps`, `contains`, `intersects`). How a shape is drawn is `drawing`'s |
| `_bytes` | `lib/src/create/_bytes.mojo` | Internal leaf: little-endian integers, C strings, base64 |
| `_library` | `lib/src/create/_library.mojo` | Internal leaf: how an FFI binding opens a shared library (see [Shared libraries](src/CONTRIBUTING.md#shared-libraries)) |
| `_path` | `lib/src/create/_path.mojo` | Internal leaf: how a public function taking a file path resolves it against the caller's source file (see [File paths](src/CONTRIBUTING.md#file-paths)) |
| `_native` | `lib/src/create/_native.mojo` | Internal leaf: opens the compiled library, `libcreate`, and passes values to it by address (see [The compiled library](#the-compiled-library)) |
| `_running` | `lib/src/create/_running.mojo` | Internal leaf: whether a program is running, and how a call that changes the run stops outside one |
| `_stop` | `lib/src/create/_stop.mojo` | Internal leaf: how a public function stops the program over a mistake in it, naming the program's line (see [Stopping the program](src/CONTRIBUTING.md#stopping-the-program)) |

## How a frame runs

A program's frame passes through three packages: `app` runs the loop, `input` holds what the user
did, and `drawing` turns what the program draws into pixels.

1. **`run[P]` starts the run** (`app`). It starts the run's state afresh and seeds it from its
   arguments, and branches once on `backend` into the CPU loop or the GPU one, trying the GPU one
   first for `RenderBackend.AUTO`; `run_headless`, and `run` with `headless` set, run a loop of each
   kind too.
2. **Frame 1 starts with `__init__`.** The loop derives the viewport (the design size mapped onto
   the window), then `first_step` builds the program with its `__init__` and runs frame 1's `update`
   on the same canvas, presents what they drew, and starts the clock.
3. **Every later frame**, the loop pumps the window's events (from `_platform`) and folds them into
   `Input` with `apply_events`, ticks `Time`, then calls `step`. `step` reads every player's actions
   from the devices, builds a fresh `Canvas`, and calls `update`. Once `update` returns, it acts on
   the built-in actions the run handles itself: full screen and quit.
4. **A render call records, never paints** (`drawing`). Each `Canvas` call appends a command to the
   frame's `Backend`, carrying the style and transform as they were when the call was made.
5. **Presenting replays the frame**: on the CPU, the commands are rasterised onto the window's
   pixels; on the GPU, they are planned as triangles and draws, and carried out through SDL's GPU
   API: Vulkan on Linux and Metal on macOS. Pixel reads and captures replay on the CPU either way,
   so both backends read the same pixels.

```mermaid
flowchart LR
    run["run[P]: seed the run's state, pick the backend"] --> viewport["Derive the viewport"]
    viewport --> first["first_step: __init__, then frame 1's update"]
    first --> record["Render calls record commands<br/>into the frame's Backend"]
    record --> present{"Present"}
    present -->|CPU| raster["Rasterise onto the window's pixels"]
    present -->|GPU| gpu["Plan triangles and draws,<br/>carry them out through SDL's GPU API"]
    raster --> pump["Pump the window's events"]
    gpu --> pump
    pump --> apply["apply_events: fold them<br/>into Input"]
    apply --> tick["Tick Time"]
    tick --> step["step: read the actions, fresh Canvas,<br/>call update, act on the built-ins"]
    step --> record
```

Every loop runs frame 1 through `first_step` and every later one through `step`, so the loops can
differ only in how a frame starts and where its pixels go. The details are in the
[`app`](src/create/app/README.md) and [`drawing`](src/create/drawing/README.md) READMEs.

## Layering

The packages form six layers, named after what they hold; the innermost holds the leaves, which
every layer uses. **A package imports only from its own layer and the layers further in, and the
imports form no cycle**: within a layer, `color` may import `math`, but then `math` may not import
`color`. One import the order allows is ruled out: **Core imports neither `_library` nor
`_native`**. `_platform`, `app`'s platform layer, has a rule of its own. The rules below say why.

| Layer | Packages |
|---|---|
| UI | `ui` |
| Application | `app`, `input` |
| Drawing | `drawing` |
| Media and data | `image`, `text`, `audio`, `animation`, `data`, `files` |
| Core | `math`, `color`, `time`, `geometry` |
| Leaves | `_bytes`, `_library`, `_path`, `_native`, `_running`, `_stop` |

`scripts/lint/layering.py` holds the layers and the rule Core keeps as data, and `pixi run lint`
checks every import against them. Its `layering-doc` rule fails when the table disagrees with it, so
change the two together.

Core is a layer's name, not a package: its four packages sit at the top level like the others. Each
layer encloses the layers it may import from. The leaves are the innermost layer, but the diagram
draws them outside, since every layer may use them:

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

    subgraph leaves["Layer 0: Leaves"]
        direction LR
        bytes["_bytes.mojo"] ~~~ library["_library.mojo"] ~~~ pathLeaf["_path.mojo"] ~~~ native["_native.mojo"] ~~~ running["_running.mojo"] ~~~ stop["_stop.mojo"]
    end

    uiRing ~~~ leaves
    style assetRow fill:transparent,stroke:transparent
    style appRow fill:transparent,stroke:transparent
```

Each package's imports, as a graph of what the source imports today; every arrow points inwards or
stays within a layer. The leaves `_bytes`, `_library`, `_path`, `_native`, `_running`, and `_stop`
are left out, and so is `files`, which imports only those leaves and which no package here imports.
The `layering-doc` rule fails when the graph and the source's imports disagree:

```mermaid
flowchart TD
    ui --> app
    ui --> input
    ui --> time
    ui --> drawing
    ui --> image
    ui --> text
    ui --> geometry
    ui --> color
    ui --> math
    app --> input
    app --> drawing
    app --> image
    app --> time
    app --> color
    app --> math
    input --> math
    drawing --> animation
    drawing --> data
    drawing --> image
    drawing --> text
    drawing --> geometry
    drawing --> time
    drawing --> color
    drawing --> math
    animation --> image
    animation --> time
    animation --> math
    image --> color
    image --> math
    text --> math
    audio --> math
    time --> math
    geometry --> math
    color --> math
```

The rules behind it, and what each one buys:

- **`_platform`** is `app`'s platform layer, inside it as `app/_platform`. It imports nothing from
  `create` but `_library`, nothing outside `app` uses it, and nothing re-exports it.
- **`input`** sits in the application layer beside `app`, the code that fills it, so nothing in
  drawing, media and data or Core can depend on what the user did. The state behind `Input`,
  `_InputState`, is plain: `app`'s `apply_events` folds each window event in through one
  `_`-prefixed method per kind, so `input` never sees an `Event` and `_platform` stays `app`'s
  alone.
- **`drawing` never imports `app`** (it would be a cycle), so it works without a run loop. The
  settings that map the design onto the window reach `drawing` as plain values, which `app` passes
  in when it builds the frame's canvas.
- **`drawing` takes pixels as a pointer.** A `drawing` function that needs pixels takes a pointer
  plus a width and height, not an image type, so `image`, `animation`, and `text` appear in
  `drawing` only where a public call takes one of their types, such as `canvas.image`.
- **`animation`** and `drawing`'s shaken camera are all that read the run's time below `app`, so
  `math` and `image` stay free of time. Each playhead sits beside the asset it plays, as `audio`'s
  `Playback` sits beside `Sound`.
- **`files`** is the public home for a program's own files. The file helpers it builds on stay in
  the `_path` leaf, so a package with a loader, such as `image`, reads and writes files without
  importing `files`. It holds platform code, the folder `save_path` picks on each system, which is
  why it sits here rather than in Core.
- **Core** is what every other layer builds on. It loads no libraries (`time`'s `DateTime` calls
  libc directly), holds no platform code, and knows nothing about drawing, which is why it imports
  neither `_library` nor `_native`.
  - **`geometry`** holds values and their tests, so collision code (`overlaps`, `contains`) never
    sees `drawing`: `drawing` decides how each shape and curve is drawn.
  - **`color`** sits below `image` so that `Image.pixel` can return a `Color` without a
    `drawing`↔`image` cycle. It holds `ColorScheme` and `ColorRole` too, so a `Style` in `drawing`
    can name a colour by role and the canvas can resolve it, with `ui` drawing in the same schemes.
    `Gradient` is `drawing`'s, not `color`'s: it has points, and a transform that fits it to a
    shape, so it is drawing paint, like `StrokeDash`, rather than a colour value.
  - **`time`** holds the layer's only shared state, the run's time (`_time()`), which `app` ticks
    once a frame. It is process-wide, so `Time` reads it from anywhere, and a playhead can read the
    time without the clock being passed to it as an argument. The run's input (`_input()`, in
    `input`) and its window's settings (`_window()`, in `app`) are kept the same way. `app`'s
    `_RunScope` gives each run fresh ones and puts back what was there when it ends. A setting made
    outside a run would be lost, so the calls that change the run stop there (`_check_running`, in
    `_running`).
- **The leaves** are re-exported by nothing.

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

## The compiled library

Create's machinery, the parts of the library a program reaches through `run` but never names, is
compiled once into a shared library, `libcreate` (`lib/src/native/libcreate.mojo`, built by `pixi
run native`), and a program calls into it. That machinery is:

- the loops, the window, both replays, text layout, and the capture encoders, with the checks
  `snapshot`, `save_image`, `save_svg`, and `start_recording` make and the building of an offscreen
  `Canvas`;
- a `UI`'s tree: its widgets, which the library builds, keeps, and drops (`ui.add`, `ui[handle]`,
  `ui.remove`), and its update and drawing (`UI.update` and `UI.draw_to`);
- a widget's own update, drawing, and look, for a widget used outside a `UI` (`widget.update`,
  `canvas.draw(widget)`, and its constructor);
- every loader and save: reading and decoding an `Image`, an `Animation`'s frames, a `Font`, a
  `Sound`, parsing and saving `JSON`, `XML`, and a `Table`, and `load_text` and `save_text`. The
  program resolves the path, where the calling line is known, and the library reads the file.

The reason is build time. A program is compiled from source, along with every function in Create it
reaches. If this machinery were compiled into each program, it would make even small programs
compile very slowly. The compiler's cache wouldn't help, since its entries are per program and any
edit to the program misses them. What a program does name, such as the value types and `Canvas`'s
recording calls, is compiled into the program itself and inlined there.

- **Both halves, the program and the library, come from the same source,** so a struct has the same
  layout in each, and a value crosses as its address: `_native.address(canvas)` on the program's
  side, `_native.at[Canvas](…)` on the library's. Both allocate through the Mojo runtime's shared
  allocator, and `_Global`s are process-wide, so a value allocated on one side may be dropped on the
  other. A value whose size differs is the sign of another version, so the library refuses a program
  whose sizes don't match its own. It checks the run's state (`_TimeState`, `_InputState`, and
  `Window`), `Canvas`, and `Backend`, the `UI` tree's types (`_UI_LAYOUT`), and every widget,
  `Image`, `Font`, or other value it is handed or fills (`layout_of`). A size can stay the same
  across a change of layout, so the check catches most mismatches rather than every one; in a
  checkout, the stale-source check below catches the rest.
- **A call site reaches the machinery through an entry point, even in the library's own build.** It
  calls the library's entry point through `_native.entry`, which inside the library finds the
  library itself. A branch that called the machinery directly in the library alone would still cost
  every program that reaches the call site: the compiler checks both branches of a `comptime if`, so
  the program would work through everything the direct call reaches. An entry point takes addresses,
  and one that can fail writes the error's message into a `String` and returns `False`, which the
  program's side raises again: an error can't unwind through C. A check whose stop message formats
  values, such as a `Rectangle`, crosses too when its call already does: the program's line crosses
  with it in a `Slot[SourceLocation]`, and the stop still names it.
- **A value the other side writes lives in a `_native.Slot`,** a heap cell, never in a plain local:
  an error message, a result, the program `run` keeps. The compiler sees an address only as an
  `Int`, so it can keep using a local's initial value after the call and miss what was written. A
  value passed only by address is kept alive past the call by hand (`_ = settings^`), since a local
  is dropped after its last use. For the same reason, `BackendHandle[]` returns a reference tied to
  the handle's origin, never an untracked one, or the handle could be dropped while the reference is
  in use.
- **What crosses:** `run` and `run_headless` hand the library a `_Driver` (`app/_driver.mojo`), the
  program's `__init__` and `update` as two C callbacks, and the loops call it wherever they need the
  program. A `TestRun` hands over the same `_Driver`, and calls the library once for each step: it
  holds the library's half of the run by address, and the library calls back into the program, which
  stays on the program's side from one step to the next. `Canvas` keeps its `Backend` behind a
  `BackendHandle`, which the library builds and drops, and calls into it for the reads, captures,
  text measurement, and image interning; the recording calls write the command buffer through
  `handle[]`.
- **The CPU replay's threads are the library's.** The CPU replay draws a large frame in tiles of
  rows on a pool of threads (`drawing/_pool.mojo`), which the library starts once and keeps for the
  run. Its workers run the replay's drawing, and of a program's code only a `Shader`'s `color`:
  `__init__` and `update` run on the thread that called `run`, and a frame's commands are recorded
  before any worker draws them. A shader reaches the replay as C functions compiled into the program
  (`drawing/_shader_paint.mojo`), and its `color` takes `self` read only, so the workers can call it
  at once. `CREATE_THREADS` sets how many threads the pool has (see the [`drawing`
  README](src/create/drawing/README.md#tiles-and-threads)).
- **Where it is found:** at `CREATE_LIBRARY`, which the pixi activation and the test scripts set;
  then in `$CONDA_PREFIX/lib`, where the conda package installs it; then, on macOS, as
  `@rpath/libcreate.dylib`; then by its bare name.
- **A stale library is refused.** Where the source a program was compiled from is still on disk (a
  checkout), a library older than any `.mojo` file in it would run the code from before the edit, so
  `_native` refuses it and names the file. `lib/scripts/build.sh` copies a library from its cache
  when one was built from the same source and compiler, and the copy is newer than the source, so a
  checkout that only changes the files' times is cleared by `pixi run native`.

`pixi run check-program-size`, run in CI, checks that a call doesn't reach the machinery directly:
it counts the functions the IR of three programs defines (`mojo build --emit llvm`, then its
`define`s): hello, a program with a `UI` (`lib/scripts/program_size/ui.mojo`) and one calling every
loader (`lib/scripts/program_size/loaders.mojo`). A call reaching the machinery directly multiplies
the count. The count doesn't follow build time in general, since a few functions can cost the
compiler seconds. To measure the build time itself, `pixi run benchmark-compile` builds a program
for each package and one using them all, and compares them with another commit's library. [Compile
time](CONTRIBUTING.md#compile-time) describes it, and what makes a program slow to compile.

## Reloading a program

A program can be replaced by a newer build of itself while it runs, in the same process and the same
window. Three parts work together:

- **The wrapper** (`lib/reload/create_wrapper.mojo`) turns a project into a shared library: it
  imports the project's `main` and exports a function that calls it. It is built with `-D
  CREATE_RELOAD`, which makes `run` pass the layout of the program's state to the library.
- **The launcher** (`lib/reload/create_launcher.mojo`) is a small program that calls `libcreate`'s
  `create_launch`. That opens the library named in the file at `CREATE_RELOAD`, removes the file,
  and calls the library's `main`, then does the same for each newer library, until a program ends by
  itself.
- **The run loops** look for that file about every 100 ms. When it is there again, naming a newer
  library, the run either goes on in that library's code or ends. When it ends, `run` keeps the
  window open for the next build and returns, so the program's `main` returns too.

**A run goes on only when the program's state is known to fit the new code.** The loop calls the new
library's `main`, whose `run` notes the program's two callbacks, the layout of its state, and its
settings, and returns. When the layouts match, type by type, and no setting but the title changed,
the loop calls the new `update` from then on, with the state as it is. Otherwise the program starts
again, and the loop prints why. A type that can't be compared, such as a function, counts as
changed. A new `main` that fails before it calls `run` is reported, and the running program goes on.

**Only `run` makes way for a newer build.** `run_headless` never looks for one, since a program's
`main` can call it before `run`, and the loop calls that `main` while it runs. A `run` that must not
run anything, because the program is ending or because a second one was noted, raises, which ends
`main` even when it calls `run` in a loop. The launcher doesn't print that error.

The file is removed as soon as the run sees it, before the new `main` is called, which can take
long. Its removal says that the build was taken. A program that is stuck in a loop never looks for
it, so whoever announced the build can tell, and start the program again.

`create watch` says how a build is going in a second file, named as the first with `.progress` after
it: `building`, then `failed` or, once the build succeeds, no file. The loops read it as they look
for a newer library, an idle one too, and end the window's title in `(building...)` or `(build
failed)`. A build that is announced but can't take over counts as failed. After the first frame in
new code, the loop prints how long the update took since the build was first seen.

Each build has a file of its own, and none is closed, since a value that is still alive can point
into it. A library that can't be opened is reported, and the running program goes on. The [`app`
README](src/create/app/README.md) describes how a run goes on or ends, and what the next one takes
over.

The package installs both files to `share/create/reload`, so they always match the library beside
them. A module beside the wrapper is found before a module of the project with the same name, so the
files there are named `create_…`. `pixi run check-reload`, run in CI, reloads a small program with
them.

## Package internals

Where a package's internals need explaining, its README does so:

- [`lib/src/create/drawing/README.md`](src/create/drawing/README.md): the command buffer, both
  backends, and how each feature (gradients, curves, clips, shadows, text, …) reaches them.
- [`lib/src/create/app/README.md`](src/create/app/README.md): the run loops, their order at startup,
  and how events, the window's settings, and the clipboard flow.
- [`lib/src/create/audio/README.md`](src/create/audio/README.md): how every playback is fed on SDL's
  audio thread and the rules that code keeps, the synthesis kernel, the audio clock, and how sound
  is measured.
- [`lib/src/create/ui/README.md`](src/create/ui/README.md): a widget's update and look, how a `UI`
  lays out, hit-tests and draws its widgets, focus and the device claims, and how styles and state
  colours are resolved.

How tests are written and run, and how the GPU is covered, is in
[lib/tests/README.md](tests/README.md).
