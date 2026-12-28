# Contributing to the examples

The examples are small, complete programs, each showing one part of Create. They are also learning
material: the user guide links to them, so a reader meets them while learning the library. This
guide covers where an example lives and how it is run, how it is written, and the project template,
which is kept beside them.

## Layout

Every example is a folder, `lib/examples/<name>/`, run from its `main.mojo`, beside any modules and
assets of its own. `pixi run example <name>` runs it, and `pixi run example` with no name lists them
all.

**Name it in the plural** when it is named after a feature you can count, as the user guide's pages
are: `images`, `tweens`, `polygons`. A name that has no plural keeps its form: a mass noun or an
activity (`audio`, `noise`, `typing`, `clipping`), something a program has only one of (`camera`,
`window`), or the program itself (`clock`, `logo`, `platformer`).

`pixi run run-examples` builds every example and runs it without a window for 30 frames, as CI does:
a warning, a stop, or a raised error in that time fails it. It runs each with `--headless --frames
30 --cpu`, which every program takes (see [Settings from the command
line](../../docs/guide/basics/programs.md#settings-from-the-command-line)), so an example passes as
long as its `main` calls `run` and leaves the command line on.

**An example can have tests of its own**, in a `test_<name>.mojo` beside its `main.mojo`, as
`platformer` does: they play it with a `TestRun`, as [Testing a
program](../../docs/guide/basics/testing.md) describes, and `run-examples` runs them too.

## Style

**Show one thing.** An example is named after the feature or area it shows, and leaves out what
doesn't help show it. The rules below say how; `pixi run lint` checks the four marked "the lint
checks this" (see [Lint](../../CONTRIBUTING.md#lint)).

### The code

- **Use only the public API.** Import with `from create import *`, and use nothing a program can't
  reach: an example is copied by readers, so it must not lean on the library's internals. The lint
  checks this.
- **Write it the way the guide teaches.** An example is copied more often than the guide is read, so
  the code around the feature is kept small but is as idiomatic as the feature itself: move by
  `Time.delta()`, place things against the edges with `canvas.left()`, `canvas.top()` and the like,
  use `Point` for locations and `Vector` for movements, and reach for the library's helpers (`lerp`,
  `clamp`, `ease`, `contains`) rather than writing the maths out.
- **Put the program first.** In `main.mojo`, only the imports and the `comptime` constants come
  before the `Program` struct; any helper functions and structs follow it, and `main` comes last. A
  reader opens the file to see the program, so it comes before the pieces it uses.
- **Write a helper only when it earns its name.** A function called once, that only returns a list
  or wraps a few lines, reads better written out where it is used. Keep a helper when it is called
  from several places, or when its name says something its body doesn't, such as `weekday` in
  `clock`.
- **Use plain names, without a leading `_`.** In the library, `_` marks a name as internal to its
  package. A program is not a package and nothing imports it, so the `_` would add nothing, and a
  reader copying the example would pick up a habit that serves no purpose in their own program. The
  lint checks this.
- **Keep a value once.** A value used for both drawing and logic is kept in one place, such as a
  `Rectangle` field that is drawn and tested with `contains`.
- **Load assets by relative path**, from the example's own folder: Create resolves a path against
  the source file that names it. The lint checks this.
- **Pass a named style to `canvas.draw`, and write any other in a block.** A `Style` kept in a
  constant or field goes in the call, `canvas.draw(self.rocket, style=self.outline)`. A style
  written out for the occasion goes in a `with canvas.style(...):` block around the calls it is for,
  even a single one.

### Numbers and colours

- **Name the numbers.** The colours, and the speeds and sizes a reader might tune, are `comptime`
  constants at the top of the file, named by what they are for: `comptime HINT =
  ColorRole.ON_SURFACE_VARIANT`, `comptime PAN_SPEED = 300.0`. Colours taken in turn, such as a pie
  chart's slices, are a list declared where they are drawn (`var colors: List[Color] = [...]`).
- **Colour the subject, and only the subject.** Everything around it takes its colour from the
  canvas's colour scheme, so it follows `--light` and `--dark`. The background, the text, and the
  stroke need nothing, since the frame is cleared to the scheme's background and the starting style
  draws in `ON_SURFACE`. Anything else around the subject, such as a panel, a track, or a quieter
  hint, names its role, `comptime TRACK = ColorRole.OUTLINE_VARIANT`, or reads the scheme where it
  needs a `Color`, such as `canvas.color_scheme().background.with(alpha=140)`. What the example is
  about is drawn in the logo's colours: pure `Color.RED`, `GREEN`, `BLUE`, `CYAN`, `MAGENTA`, and
  `YELLOW`. `GREEN`, `CYAN`, and `YELLOW` are too pale to read as a line, a small dot, or text on
  the light scheme's background, which is the default, so fill shapes with them, and draw lines,
  dots, and text in `RED`, `BLUE`, `MAGENTA`, or `ORANGE`. Shadows stay black. (`blending` moves its
  colours a little towards white, since pure channels make `ADD` and `SCREEN` look the same.)
  `hello` keeps the scheme's own look, and `logo` its own colours.

### Docstring and comments

- **Open `main.mojo` with a docstring** saying what the example shows, and how to interact with it
  where it reacts to input: "Hover a row to play its curve." The lint checks this.
- **Give the code room to breathe.** Split a function's body into groups of lines that do one step
  together, such as a loop, an `if`/`else`, or a few related declarations, with an empty line
  between the groups. Open a group with a comment when it says something the code doesn't: what the
  step is for, or why it is done this way. Leave the comment out when a good name already says it;
  `# Loop over the levels.` above `for level in levels:` only repeats the code. Readers new to
  coding read an example a step at a time, and the gaps show them where each step ends. Comments and
  the docstring follow the [prose style](../../CONTRIBUTING.md#prose-style).

## The project template

[lib/template/](../template/) is where a new project starts: a `main.mojo` and the `assets/` it
loads, which [create-cli](../../cli/README.md)'s `create new` copies into the project. How the tool
finds and copies it is in [How it is organised](../../cli/CONTRIBUTING.md#how-it-is-organised).

- **`MyApp` in `main.mojo`** is replaced with the project's name in PascalCase, such as `MyGame` for
  `my-game`. Any other word the template uses, such as `Canvas`, is one a project's name can't take:
  `create new canvas` names its struct `CanvasApp` instead, so the template still builds.
- **`run[MyApp](title="{{name}}")`** becomes `run[MyGame]()`, so the window is titled with the
  struct's name in words, "My Game". Where the struct's name took `App`, the title is kept and
  filled with the project's name in words: `run[CanvasApp](title="Canvas")`. The title stays in the
  template for a `create-cli` older than the struct's name, which replaces only `{{name}}`, with the
  project's name as it is, and leaves `MyApp`: without it, its projects would all open windows
  titled "My App".
- **`run-examples` builds and runs the template** along with the examples, so a change to the API
  that breaks the template fails CI here, and is fixed in the same pull request.
