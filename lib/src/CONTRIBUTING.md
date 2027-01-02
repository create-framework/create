# Contributing to the library

The conventions Create's code follows, for anyone changing the library itself. Where a change
belongs, and what each package may import, is in [ARCHITECTURE.md](../ARCHITECTURE.md); a package
whose internals need explaining has a README beside its code. `pixi run lint` checks the conventions
here that can be decided from the source, such as how a call stops and words its error, one public
type per file, what a package exports, numbers, verbs, and printing; `pixi run lint --list` names
each rule and the section it checks (see [Lint](../../CONTRIBUTING.md#lint)).

## One public type per file

Every public type, struct or trait, has a file of its own, named after it in snake case:
`FontWeight` is in `text/font_weight.mojo`, `Region` in `geometry/region.mojo`. So searching for a
type's name finds its file, and the source matches the API reference, which has a page for each
type. Free functions and constants that belong to a type live in its file.

Internal types are exempt. One that serves a single public type lives in that type's file, such as
`JSON`'s `_Parser` in `json.mojo`, unless it belongs to a part of that type's internals moved into a
file of its own, as described below; one shared by several lives in an `_`-prefixed file, such as
the render commands in `drawing/_command.mojo`.

**A type whose internals grow large moves whole parts of them into files beside it.** Its public
methods stay in its own file. A part that can be understood apart from the rest moves into an
`_`-prefixed file in the same package, with the internal types it uses: `UI`'s nodes, with `_Node`,
are in `ui/_node.mojo`, and how it lays them out in `ui/_tree_layout.mojo`. Mojo can't split a
struct's methods across files, so a part moves as free functions, or as a helper struct with methods
of its own. Have them take only what the part reads, such as the list of nodes rather than the whole
`UI`: the signatures then show what the part depends on, and its file doesn't import the type's. A
part that reads much of the type's own state, such as `UI`'s focus or `Canvas`'s captures, stays in
the type's file, since functions taking the whole type would move the code without separating it.

## Verbs on values

A value type's verb method returns a new value and leaves the receiver as it was: `rect =
rect.move_by(delta)`, `v.normalize()`, `line.split(t)`, `color.with(alpha=a)`. A shape, vector,
point, colour, or matrix is never changed in place by a method; assign a field to change one. The
types that change in place are those that hold state over time, and their methods act on that state
(`tween.play()`, `table.sort(...)`): `Tween`, `Animator`, `Audio`, `Microphone`, `UI` and its
widgets, `Random`, `Table` and its `TableRow`, `PixelBuffer`, `Canvas` and its `Camera`, `App` and
its `Window`, `Time`, and `Input`.

**`x.with(...)` is a copy with some of its parts changed.** A value whose parts a program often
changes one at a time has a `with` method, such as `color.with(alpha=128)`. Its keywords are the
constructor's, each left out by default, and a part left out keeps its value. It covers what the
constructor takes, so any of its keywords combine; something worked out from them, such as a
vector's magnitude, has a `with_` method of its own (`v.with_magnitude(5)`). `with` is a Mojo
keyword, so the definition puts the name in backticks, ``def `with`(self, *, …)``, and a call needs
none.

## Reading and setting

A method's name says whether it reads, writes, switches, or reports, so a program can tell them
apart without reading the docs:

- **A setting is read by its name and written with `set_`:** `camera.zoom()` and
  `camera.set_zoom(2)`, `app.window.title()` and `app.window.set_title("Level 1")`,
  `tween.duration()` and `tween.set_duration(0.5)`. The write never shares the read's name as an
  overload, whatever the value's type, and however many arguments it takes: `ui.set_tooltip(handle,
  "Save")`. Every setting is written this way but the canvas's style.
- **The canvas's style is set by calls named after their `Style` keyword, without `set_`:**
  `canvas.fill(Color.RED)`, `canvas.opacity(0.5)`, `canvas.stroke_cap(StrokeCap.ROUND)`. A call sets
  for the rest of the frame what `with canvas.style(opacity=0.5):` sets for a block and
  `Style(opacity=0.5)` holds, so one name serves all three, as in Processing. A call takes what its
  keyword takes: `canvas.fill(ColorRole.PRIMARY)` as `Style(fill=ColorRole.PRIMARY)`. A keyword for
  one detail of a part is a keyword of the part's call: `stroke_thickness` is
  `canvas.stroke(thickness=)`, `shadow_blur` is `canvas.shadow(blur=)`. These are the only writes
  named by a noun. The style is written all through a frame and never read back, so the short name
  goes to the write, and there is no getter to share it. The camera isn't part of the style: it is a
  field, `canvas.camera`, assigned and moved like any other. The lint's `style-calls` rule checks
  the names and the types against `Style`.
- **A yes-or-no state starts with `is_`:** `tween.is_playing()`, `app.window.is_resizable()`,
  `canvas.is_recording()`. So does the read of a setting that is on or off, paired with its `set_`
  method: `app.time.is_paused()` and `app.time.set_paused(paused)`. The two share the setting's
  name, so a setting named by a noun takes `_enabled` in both, which makes the read a question:
  `app.input.is_text_input_enabled()` and `app.input.set_text_input_enabled(enabled)`.
- **A switch is turned with a pair of verbs:** `canvas.disable_fill()` and `canvas.enable_fill()`,
  `app.time.pause()` and `app.time.resume()`, not a `Bool` argument. A pair is `enable_x` and
  `disable_x`, but for four natural pairs: `pause`/`resume`, `show`/`hide`,
  `lock_mouse`/`unlock_mouse` and `focus`/`clear_focus`.
  - **Every switch also takes a condition,** in a call beside the verbs that takes a `Bool`. Call
    the verbs for a fixed choice and that call for a condition or a saved value: `ui.hide(panel)`,
    but `ui.set_visible(page, i == selected)`.
  - **A switch that can be read back** has its `is_` read and its `set_` write, as above.
  - **A switch in the canvas's style** can't be read back, so its condition goes through the style
    call named after its `Style` keyword: `canvas.fill_enabled(selected)`, `canvas.italic(quoted)`.
  - **A part of the style is switched on by its own call,** whatever it is given:
    `canvas.fill(...)`, `canvas.stroke(...)`, and `canvas.shadow(...)`. A call for one detail of a
    part, such as `canvas.stroke_cap(...)`, leaves the switch as it was.
- **Something that happened starts with `just_`:** `input.just_pressed(Key.SPACE)`,
  `button.just_clicked()`, `slider.just_changed()`. It is true in the frame it happened in, or after
  the widget's `update` that saw it, and false after that. `is_pressed` is the held state beside it.
- **`has_` and `wants_` say what something holds or asks for:** `table.has_column("name")`,
  `ui.wants_keyboard(app)`. A relation between two values keeps its own verb: `contains`,
  `intersects`.
- **A command keeps its verb,** even beside a setting it changes: `tween.play()`,
  `audio.stop_all()`, `app.window.close()`. So does a conversion, such as `json.bool()`, and a
  `with` guard, such as `canvas.transform(t)`.
- **An established term beats an English paraphrase.** Where maths, graphics, or creative coding
  already has a name, use it, short as it may be: `lerp`, `atan2`, `smoothstep`. A reader who knows
  the term finds it at once, and the guide explains it to one who doesn't. Plain English is for the
  names Create makes up, and for a term that only shortens an English word, which is spelt out:
  `ceiling` rather than `ceil`, `is_infinite` rather than `isinf`.

A public field needs none of this: it is read and assigned as a field (see [Raise, stop, or
assert](#raise-stop-or-assert) for when a value becomes a getter and a setter instead).

## Locations, displacements, and extents

Use `Point` for new locations, `Vector` for displacements, and scalars for extents;
`canvas.rectangle(position: Point, width: Number, height: Number)` is the shape to copy. The reasons
are in [Points and
vectors](../../docs/guide/math/points-and-vectors.md#locations-displacements-and-extents), and three
rules keep them working:

- Don't take a location as separate `x, y` scalars, not even as a convenience overload beside the
  `Point` one: a bare tuple already fills a `Point` parameter, and `(x, y)` keeps the pairs readable
  where a run of numbers doesn't.
- Don't give any type but `Point`, and its `Float32` form `Point32`, an `@implicit` constructor from
  a tuple of two numbers. If two types could both be built from the same bare tuple, any function
  overloaded on those two types would be ambiguous when called with one. Locations are the values
  most worth writing as a tuple, so only `Point` gets the shorthand. A tuple that holds something
  else can't be confused with a point: `GradientStop` is built from a `(position, colour)` pair.
- Don't add `Point.__add__(Point)`. Adding two locations has no meaning, and refusing it is why
  `Point` is a separate type from `Vector`.

**Library code calls `Point`'s and `Vector`'s methods** rather than writing its own copy of one:
`p.distance_squared(q)`, not a private `_distance_squared(p, q)`, and `Vector.from_angle(angle,
length)`, not `Vector(cos(angle), sin(angle)) * length`. Two copies of the same sum have to be kept
in step, and a reader has to check that they really are the same. A private copy is right only when
it must work differently, and then a comment says why, as `geometry`'s `_cross` explains that it
keeps the compiler from fusing its products.

## Numbers

A public function that takes a fractional number, such as a position, a size, or an angle, takes it
as a `Number`, which accepts an `Int`, a `UInt8` (such as a colour's channel) or a `Float64` and
converts it, so a program never has to convert a variable to pass it. Read it with `Float64(n)`,
once into a local where the body uses it more than once. A number that may be left out is an
`OptionalNumber`. Return values and fields stay `Float64`, so what comes out of the library is an
ordinary number. A whole number, such as a count or an index, stays an `Int`. A value whose kind of
number matters, such as `JSON`'s and `TableRow.set`'s, keeps its `Int` and `Float64` overloads.

**What a `Shader` calls calculates in `Float32` too,** since graphics cards may not have `Float64`
at all. `Point`, `Vector`, `Color`, `Number`, and `OptionalNumber` are each the `Float64` form of a
type generic over its precision, such as `PointOf[dtype]`, and `Point32` and the others are its
`Float32` form. A program never names the generic type, so its package doesn't export it. A
`Color32` holds the same bytes as a `Color`: only its calculations are in `Float32`. Two rules go
with them:

- **A maths function has an overload for `Float32`,** with a parameter nothing uses:

  ```mojo
  def sin(angle: Number) -> Float64: ...
  def sin[_float32: Bool = True](angle: Number32) -> Float32: ...
  ```

  `sin(1)` fits both, and Mojo then prefers the one without parameters. Without `_float32`, the call
  would be ambiguous. The reference leaves the parameter out.
- **Crossing from one precision to the other is written out:** `Point32(point)`, `Color32(color)`,
  and `Float32(x)`. A `Number` doesn't take a `Float32`, nor a `Number32` a `Float64` variable, so a
  shader can't slip into `Float64` by accident.

## Printing

A public value type implements `Writable` and prints as it would be written in source:

- Positionally for the small maths types and `Color`: `Point(1.0, 2.0)`.
- By name for an `Int`-wrapping enum: `Easing.OUT_BOUNCE` (a number without a name prints as one,
  `FontWeight(450)`).
- In keyword form otherwise, labelled by the constructor's keywords where it has them
  (`Circle(position=Point(0.0, 0.0), radius=5.0)`) and by public field names where it doesn't
  (`Time`, `Tween`). Private fields are left out, but an input event opens with what happened, named
  as its `is_` method is: `KeyboardEvent(press, key=Key.A, …)`.

Resource handles (`Image`, `PixelBuffer`, `Sound`, `Audio`, `Playback`, `Microphone`) and shared
assets (`Animation`, `Drawing`) are not printable. Neither are the run's state and its drawing
(`App`, its `Window` and `Input`, `Canvas`, `Random`), nor a `UI` with its widgets and the layout
pieces that hold them (`Column`, `Row`, `ScrollArea`, `Space`). A `WidgetHandle` prints where its
widget is, `WidgetHandle(index=3, generation=0)`, since a program never writes one out. A `Font`
prints as it is loaded, `Font.load("path")` (with `, italic_path="..."` when it has one). `JSON`
prints as compact JSON text, its own source form, and `XML` as compact XML text; `Table` and
`TableRow` are containers and not printable.

## Failures and error messages

A call that can't do what it was asked fails in one of three ways, chosen by whose fault the failure
is: the world's, the program's, or Create's own. So two calls that go wrong for the same reason fail
the same way, and a reader of the code can tell from how a call fails what kind of problem it is.

### Raise, stop, or assert

| Whose fault | For example | The call |
|---|---|---|
| The world's | A file that is missing, unreadable, or corrupt; a device that isn't there; data read while the program runs that doesn't hold what the program asks for, such as a missing JSON key, a table cell that isn't a number, or `Color.hex` given a string from a file | Raises an error |
| The program's | An argument the program controls, outside the range its function documents: `Random.int(5, 2)`, an image of negative size, `Random.choice` of an empty list, an odd number of `StrokeDash` lengths. A call made at the wrong time: `start_recording` on an offscreen canvas, a `WidgetHandle` used after its widget was removed | Stops the program, naming the line that made the call |
| Create's | An internal invariant broken, which is a bug in the library | Fails a `debug_assert` |

**A type that wraps a number checks it.** An enum such as `Easing` keeps its number in a private
field, its constructor stops the program on a number outside its constants, and `value()` reads the
number back. A number a device sends is checked before it reaches the constructor, since what SDL
sends isn't the program's mistake: an unknown scancode reads as `Key.NONE`.

**To tell the world's fault from the program's, ask whether a correct program could meet the
failure.** If it could, because the failure depends on data the program reads while it runs, the
call raises, so the program can catch the error and carry on. If the only fix is to change the
program, the call stops it. Whether a JSON key exists depends on the file, so a missing one raises;
whether `low` is below `high` depends only on the code, so `Random.int(5, 2)` stops.

**A mistake in the program stops it rather than raising**, for three reasons:

- A raised error can be caught by a `try` written for something else, such as a save file that
  doesn't exist yet, and the mistake then goes unnoticed.
- A function that raises is marked `raises`, and so is every function that calls it. If `Random.int`
  or a constructor raised, every helper a program writes around them would have to be marked too.
- A raised error carries no location. A stop names the line in the program that made the bad call,
  which is where the fix goes.

**Check once, where the program calls in.** A public function checks its arguments, and internal
functions trust what they are given.

**A public field holds any value its type allows.** A program can assign a field at any time, so a
constructor's check can't keep a rule on one, and a check where the value is later used would name
the wrong line. So a value with a rule is a private field behind a getter and a setter. For example,
`app.time.scale()` reads the time scale and `app.time.set_scale(0.5)` sets it. The setter checks the
scale and stops on a negative value. An asset never changes, so it has only the getter, and a value
verb gives a copy with another value: `animation.fps()` and `animation.with(fps=24)`. A field with
no rule stays public: a shape's radius can be anything, since a size below 0 draws as 0. Widgets are
the exception: `ui[handle].value = …` is how a program changes one, so a widget's fields stay public
and its `update` checks them. `Style` is an exception the other way: its parts have no rule, but it
keeps them behind a shared pointer, read with getters (`style.corner_radius()`) and changed with
`style.with(...)`. Copying a style then costs a reference count rather than a branch for each of its
26 parts, and the widgets' constructors, which copy several styles, compile about twice as fast.

**NaN never becomes a value that looks right.** A NaN opacity drawn as 1, or a NaN speed played at
the fastest allowed, hides the calculation that went wrong. What to do with a NaN depends on where
it arrives:

- **A setting Create keeps stops the program.** A `Tween`'s duration, `Noise`'s parameters, and an
  asset's size are kept beyond the call, so a NaN there would spoil every later frame without saying
  where it came from.
- **A maths function gives NaN back,** as `clamp` does, so that the program can find it with
  `is_nan`.
- **A position, a size, or an opacity to draw with draws nothing.** Render calls don't check their
  numbers for NaN, since a test on every point would slow every frame. A `Style`'s numbers follow
  the same rule, since they describe what is drawn as a shape's radius does, and the canvas's style
  starts afresh each frame.
- **Data stored as whole numbers, and an amount used once, take it as 0:** a colour's channel, an
  audio sample, or the radius of `Image.blur`. A byte can't hold NaN, and 0 is black, silence, or no
  effect.

Mojo's `std.math.clamp` gives its upper bound for NaN, so check for NaN before calling it, or write
the comparison so that NaN fails it: `if not value >= 0:`.

### Runtime diagnostics

Failures from the SDL windowing layer and SDL's GPU API raise. Their diagnostics retain the
operation and SDL's error, used to diagnose the failure. Failures to load or match the compiled
library also raise, naming Create and giving the information needed to rebuild or select the
library. The exceptions are the calls that reach the library but can't raise: a widget's
constructor, which works out the widget's look there, `ui.add`, which returns a handle, `ui.remove`,
`Slider.update`, which is declared without `raises`, and `canvas.draw` of a widget or a `UI`, since
`Drawable.draw` is declared without `raises`. Such a call, made through a library that can't be
found or doesn't match, ends the program with the message a raising call would raise. `ui.update`,
called before drawing, raises first.

If the runtime cannot allocate a process-wide global needed to keep running, Create aborts. This
applies to the native library handle, the shared libraries' table, the run clock, the image identity
counter, and the numbered capture paths' file numbers. No call of the program caused the failure, so
there is no `Type.method` to name: the message names Create and the global, and gives the allocation
failure in parentheses:

```text
create: cannot allocate the run clock (out of memory)
```

The PNG and GIF encoders reject inconsistent internal buffer or frame dimensions before writing the
file.

### When a call may accept a bad value

A function may accept a value outside its rule, rather than stop, in only three cases. Its docstring
then says what it does with the value:

- **When its answer is true.** There is nothing outside an image, so `Image.pixel` outside it is
  `Color.TRANSPARENT`; a gamepad slot no pad holds reads as a disconnected `Gamepad()`. Asking is
  not a mistake.
- **When the value is worked out, and often overshoots.** A radius, width, height, or stroke
  thickness given to a render call is often computed, and a tween eased by `OUT_BACK` or
  `OUT_ELASTIC` overshoots below zero on its way down. Below 0, such a size draws as 0. Opacity and
  colour channels are clamped to their range in the same way.
- **When the value is degenerate but meaningful.** A circle of radius 0, a polygon with no vertices,
  and a 0 by 0 image are all valid, and draw or hold nothing.

Any other value outside a function's documented range stops the program.

### Writing the message

Every message, raised or stopped, has the same shape:

```text
Type.method: what is wrong, got value
```

- **The subject** is the public call, named as the API reference names it: `Image.resize`,
  `Canvas.start_recording`, `Time.set_scale`. A constructor is named by its type, `StrokeDash`, and
  a free function by its own name, `lerp`. The subject appears exactly once: an internal `_`
  function raises only what is wrong, and the public function that calls it adds the subject, with
  `except e: raise Error("Image.load: ", e)`. Don't add a `create:` prefix: it is only for messages
  no call caused (see [Runtime diagnostics](#runtime-diagnostics)).
- **What is wrong** is the rule the call broke, not the symptom: `width must be 0 or more`, not `bad
  width`. Write it in lower case, in plain words, and without a full stop, using the same phrases
  every time: `must be more than 0`, `must be 0 or more`, `must be at most 50`, `must not be empty`,
  `must be one of ...`. Avoid "positive" and "non-negative", which leave the reader unsure whether 0
  is allowed. A call made at the wrong time says what it needs: `needs the frame canvas: an
  offscreen canvas has no frames`.
- **The value** follows as `, got X`, with `X` written as it prints in code (see
  [Printing](#printing)): `got Point(1.0, 2.0)`, and a string in double quotes, `got "#12345"`.
  Several values are named by their parameters: `got low=5, high=2`.
- **A file's path** comes last, after a colon, as the absolute path the call resolved, followed by
  `:line:column` when the failure has a place in the file. In the same place in every message, it is
  easy to find, and terminals and editors open it with a click. A reason from a lower-level library
  (libc, FreeType, libpng) goes in parentheses, in plain words. Never name a C function.
- **A stop** adds the line that made the call, on a line of its own after the message, indented by
  two spaces: `at /home/me/game/main.mojo:23:18`.

Some examples:

| The failure | Its message |
|---|---|
| `Random.int(5, 2)` | `Random.int: high must be more than low, got low=5, high=2`, then the `at` line |
| A negative time scale | `Time.set_scale: scale must be finite and 0 or more, got -1.0`, then the `at` line |
| A recording at 60 frames a second | `Canvas.start_recording: fps must be more than 0 and at most 50, got 60.0`, then the `at` line |
| A corrupt PNG | `Image.load: cannot decode the PNG (corrupt data): /home/me/game/hero.png` |
| A missing sound | `Sound.load: cannot open the file (no such file or directory): /home/me/game/boom.wav` |
| A JSON syntax error | `JSON.load: expected "," after a value: /home/me/game/level.json:3:14` |
| A cell that isn't a number | `TableRow.float: column "hp" must hold a number, got "abc"` |

### Stopping the program

A stop calls `_stop(subject, message, at)` from `_stop.mojo`, which prints the message and the `at`
line and ends the program. `at` is the line in the program that made the call: the public function
is `@always_inline` and passes `call_location()` from its own body, as a function taking a file path
does (see [File paths](#file-paths)). Its work goes in a `_`-named twin, so only the check is
inlined into the program. Build the message inside the failing branch, so a call that passes the
check costs one comparison:

```mojo
@always_inline
def int(mut self, low: Int, high: Int) -> Int:
    if high <= low:
        _stop(
            "Random.int",
            String("high must be more than low, got low=", low, ", high=", high),
            call_location(),
        )
    return self._int(low, high)
```

A check shared by several public functions, such as `UI._index_of`, which every `WidgetHandle` goes
through, takes the subject and the location as arguments, and each public function passes its own:
the location is the program's line however deep the check sits.

A call that already crosses into the compiled library can make its checks there, when their messages
format values a program would otherwise compile, such as `snapshot`'s region. The location crosses
in a `Slot[SourceLocation]` with the call, so the stop still names the program's line.

### Asserting an invariant

An invariant a comment or a README states, and the code relies on, is checked with `debug_assert`
where the code relies on it. A normal build leaves every `debug_assert` out, and `pixi run test`
builds with them on (`-D ASSERT=all`), so the tests catch a broken invariant where it breaks rather
than where it shows. The message says what disagrees, in the same plain words as an error message,
without a subject: no program's call caused it.

```mojo
debug_assert(
    len(self.commands) > 0
    and self.commands[0].payload.isa[ClearPayload](),
    "autoclear_head is set, but the frame doesn't open with",
    " a clear",
)
```

A check that walks a list or a tree goes in a closure, which a normal build never calls, so it costs
nothing there; a plain condition is evaluated even when the assertion is off. Such a check can say
which part disagrees: a message is written only when the assert fails, so a `Writable` that works
out the details as it is written costs nothing either. `UI._check_tree` is the example, its message
a `_TreeFault` that writes what `_tree_fault` finds:

```mojo
def holds() {imm self} -> Bool:
    return not self._tree_fault()

debug_assert(
    holds,
    "the UI tree's links disagree: ",
    _TreeFault(Pointer(to=self)),
)
```

Each check gets a test of its own, which breaks the invariant by hand and checks that the check
finds it, since no test that keeps the invariant can tell a working check from one that finds
nothing. `lib/tests/ui/test_tree_fault.mojo` does this for `_tree_fault`.

## File paths

A relative path given to Create resolves against the source file that makes the call, as [File
paths](../../docs/guide/data/files.md#file-paths) describes. A public function that takes a path
does three things to make that work:

- It is `@always_inline`, and passes the path to `_caller_relative` (in `_path.mojo`) directly from
  its own body. `call_location` counts exactly those two inlined calls, so the path resolves against
  the caller's file.
- It hands the absolute path to a `_`-named twin that does the work, such as `Image._load`. A loader
  or a save calls the twin through an entry point, so the compiled library reads, decodes, or parses
  the file, and the program compiles only resolving the path and the call (see [The compiled
  library](../ARCHITECTURE.md#the-compiled-library)).
- Library code calls the twin, never the public function: called from the library, the public
  function would resolve the path against the library's own file.

## Shared libraries

A binding opens its library with `load_library("libname", version)` from `_library.mojo`, where
`version` is the soname's version, and never with `_DLHandle("libname.so")`. `load_library` decides
the platform's file name and search path. It opens the versioned name because the runtime package
installs that one, so the library is found even on a system without `-devel` packages.

## Mojo

Create is on Mojo 1.3, and some older forms are gone or deprecated:

- Don't use `alias`; it is deprecated for `comptime`.
- Don't use `UnsafePointer`; it is removed. Use `Pointer`.
- Don't use `fn`; it is removed. Use `def`.
- Don't hold a `Pointer` to `Canvas` outside the guards in `canvas.mojo`; take the canvas as a `mut`
  argument or a `ref`.

- `find` and `rfind` return an `Optional[Int]`. Never compare one with `-1`, which compiles and is
  never equal, and don't slice to one that may be `None`, which slices to the end of the string.
  Take the offset with `guard case .some(at) = text.find(":") else:`, or with `or_else`.
- A `Pointer` built from the address 0 aborts, so check an address from C before building one.

**Don't name anything `where`.** The compiler accepts it, but `mojo format` reserves it and fails on
the file, which stops the commit.

## Tests

How tests are laid out, named, written, and run is in [lib/tests/README.md](../tests/README.md).
