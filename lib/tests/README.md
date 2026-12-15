# Tests

How Create's tests are written and run, and how the GPU backend is covered. Run them with `pixi run
test` (see [CONTRIBUTING.md](../CONTRIBUTING.md#building-and-testing)). `pixi run lint` checks that
every test file is named as below, and that every stop in the library has an `assert_stops` case
(see [Lint](../../CONTRIBUTING.md#lint)).

Tests use `std.testing.TestSuite`; each `lib/tests/**/test_*.mojo` is a program:

```mojo
from std.testing import TestSuite, assert_equal

def test_thing_does_what_it_says() raises -> None:
    assert_equal(actual, expected)

def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
```

`pixi run test` runs files concurrently. It prints a failing file's full output, and one `PASS` line
for each passing file, with any `SKIP` lines that file printed indented beneath it. Each file is its
own process; namespace any scratch path under `/tmp` per file.

The runner sets `CREATE_THREADS=2`, so a CPU replay that draws in tiles uses at most two threads
(see [Tiles and threads](../src/create/drawing/README.md#tiles-and-threads)): it runs up to 8 files
at once, and a pool of every core in each would crowd the machine. Only a large or busy frame draws
in tiles, so most tests, with their small canvases, still replay on one thread; the tiled replay is
tested directly by `drawing/test_tiled_replay.mojo` and `drawing/test_pool.mojo`. A tiled replay
must give exactly the pixels one thread gives. `drawing/test_tiled_replay.mojo` checks that for each
drawing feature, drawn in windows of rows and on pools of 1, 2 and 8 threads, and checks that every
kind of command writes only the rows it is binned to. A new kind of command, or a new feature of
one, adds its case there.

The runner builds the test files and the compiled library with `-D ASSERT=all`, so every
`debug_assert`, Create's own included, is checked; a normal build leaves them out. Run a test by
hand with the same flag to check them there too.

Fixtures are named relative to the test file, since Create resolves every path it is given that way
(`Image.load("../fixtures/test_2x2.png")` from `lib/tests/image/`). A fixture read through the
stdlib's `open()` goes through `source_path`, which resolves the same way.

**A call that stops the program** (see [Failures and error
messages](../src/CONTRIBUTING.md#failures-and-error-messages)) ends the process, so no test can
catch it. Write the calls that should stop as cases of a program of their own, a cases file named
`stops_<package>.mojo` beside the package's tests: its `main` reads the case's name from `argv()[1]`
and makes that one call. A test then checks each case with `assert_stops` from
`lib/tests/_stops.mojo`, which builds the cases file, runs it with the case's name and checks that
it stopped with the message given, naming the line of the cases file that made the call:

```mojo
from _stops import assert_stops

def test_a_negative_grow_stops() raises:
    assert_stops("stops_ui.mojo", "negative-grow", "UI.add: grow, width and height must be")
```

A cases file has no `test_` prefix, so the runner doesn't run it as a test. `pixi run test` builds
each cases file once and reuses it; run by hand (`mojo run -I lib/src -I lib/tests …`), a test
builds it each time it is asked for, against the source. The runner passes `-I lib/tests`, which is
how a test in any package imports `_stops`.

**Rendering is tested for real.** `run_headless` returns the last frame as an `Image`, and
`image.pixel(x, y)` reads it back: assert on pixels rather than judging by eye. It antialiases at
`MEDIUM` like `run`: a test pinning an edge pixel's exact colour passes
`antialiasing=Antialiasing.OFF`. `app/test_step.mojo` scripts the mouse through `context.input` and
calls `step` directly for input-driven behaviour.

**GPU coverage, three tiers:**
- `drawing/test_gl_parity.mojo` renders one shape kind per frame through both backends, with
  antialiasing off and again at `MEDIUM`, and compares structurally (bounding box, centroid, ink
  coverage within tolerance, interior colour), not pixel by pixel. The rasterisers may legitimately
  differ at edges, and demanding exactness would rule out GPU antialiasing.
- `run_headless(..., backend=RenderBackend.GPU)` for what parity can't see across several commands
  in one frame: batch breaks, buffer growth and per-frame texture cleanup
  (`drawing/test_gl_batching.mojo`), and the GPU capture paths (`drawing/test_gl_capture.mojo`).
- Per pixel, where both backends are meant to compute the same colour:
  `drawing/test_gradient_fill.mojo` renders each gradient scene through both and compares every
  pixel at least two pixels from an edge, within one level per channel.

GL tests skip without a context. Their windows are `GLWindow(..., offscreen=True)` (as is
`run_headless`'s GPU path). They use SDL's offscreen driver, which is never shown and needs no
display, and get their context from EGL: the host's GPU driver where there is one, and Mesa's
software GL elsewhere. Mesa is enough to catch bugs in the library's own logic, but blind to
driver-specific ones. macOS has no EGL, so there the window is a hidden Cocoa one instead: still
never shown, but it needs a logged-in desktop session (a Mac reached only over SSH may skip). If GL
tests skip on a machine with a working driver, suspect the environment's libraries shadowing the
host driver's: `lib/scripts/activate.sh` preloads the system libdrm for that reason. Window tests
that open a window pin `SDL_VIDEODRIVER=dummy` in their own `main`.

`app/test_smoke.mojo` is built on every commit and run by the suite. Its uncalled
`_windowed_entry_point` still gets type-checked, which gates the windowed path. Keep it minimal.
