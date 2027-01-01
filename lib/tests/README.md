# Tests

How Create's tests are laid out, written, and run, and how the GPU backend is covered. Run them with
`pixi run test` (see [Building and testing](../CONTRIBUTING.md#building-and-testing)). `pixi run
lint` checks that every test file is named as [Layout and naming](#layout-and-naming) says, and that
every stop in the library has an `assert_stops` case (see [Lint](../../CONTRIBUTING.md#lint)).

## Layout and naming

`lib/tests/` has a folder for each package, holding that package's tests: `lib/tests/drawing/` tests
`drawing`. `platform/` holds the tests of `app`'s platform layer, `_platform`, and the tests of the
leaves sit at the top level (`test_bytes.mojo`, `test_path.mojo`). `fixtures/` and `assets/` hold
the files the tests load.

**Every Mojo file under `lib/tests/` has one of three kinds of name,** since the runner runs only
the first kind, and a file with any other name would never run:

- **`test_<name>.mojo`** is a test file, which the runner runs.
- **`stops_<package>.mojo`** is a cases file for the calls that stop the program (see [Tests that
  stop](#tests-that-stop)).
- **`_<name>.mojo`** is a helper the tests import, such as `_stops.mojo`.

The files in `fixtures/` and `assets/` are data, and are named as they need to be.

## Writing a test

Tests use `std.testing.TestSuite`; each test file is a program:

```mojo
from std.testing import TestSuite, assert_equal

def test_thing_does_what_it_says() raises -> None:
    assert_equal(actual, expected)

def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
```

Fixtures are named relative to the test file, since Create resolves every path it is given that way
(`Image.load("../fixtures/test_2x2.png")` from `lib/tests/image/`). A fixture read through the
stdlib's `open()` goes through `source_path`, which resolves the same way.

## Running tests

`pixi run test` runs files concurrently. It prints a failing file's full output, and one `PASS` line
for each passing file, with any `SKIP` lines that file printed indented beneath it. Each file is its
own process, and several run at the same time, so give a file's scratch files paths no other file
uses, such as a folder under `/tmp` named after the test.

The runner builds the test files and the compiled library with `-D ASSERT=all`, so every
`debug_assert`, Create's own included, is checked; a normal build leaves them out. Run a test by
hand with the same flag to check them there too.

**The runner sets `CREATE_THREADS=2`,** so a CPU replay that draws in tiles uses at most two threads
(see [Tiles and threads](../src/create/drawing/README.md#tiles-and-threads)). The runner runs up to
8 files at once, and a pool of every core in each would crowd the machine. Only a large or busy
frame draws in tiles, so most tests, with their small canvases, still replay on one thread.

**A new kind of command, or a new feature of one, adds a case to `drawing/test_tiled_replay.mojo`.**
A tiled replay must give exactly the pixels one thread gives. That file checks so for each drawing
feature, drawn in windows of rows and on pools of 1, 2, and 8 threads, and checks that every kind of
command writes only the rows it is binned to. `drawing/test_pool.mojo` tests the pool itself.

## Tests that stop

**A call that stops the program** (see [Stopping the
program](../src/CONTRIBUTING.md#stopping-the-program)) ends the process, so no test can catch it.
Write the calls that should stop as cases of a program of their own, a cases file named
`stops_<package>.mojo` beside the package's tests: its `main` reads the case's name from `argv()[1]`
and makes that one call. A test then checks each case with `assert_stops` from
`lib/tests/_stops.mojo`, which builds the cases file, runs it with the case's name, and checks that
it stopped with the message given, naming the line of the cases file that made the call:

```mojo
from _stops import assert_stops

def test_a_negative_grow_stops() raises:
    assert_stops("stops_ui.mojo", "negative-grow", "UI.add: grow, width and height must be")
```

`pixi run test` builds each cases file once and reuses it; run by hand (`mojo run -I lib/src -I
lib/tests …`), a test builds it each time it is asked for, against the source. The runner passes `-I
lib/tests`, which is how a test in any package imports `_stops`.

## Rendering

**Rendering is tested for real.** `run_headless` returns the last frame as an `Image`, and
`image.pixel(x, y)` reads it back: assert on pixels rather than judging by eye. It antialiases at
`MEDIUM` like `run`: a test pinning an edge pixel's exact colour passes
`antialiasing=Antialiasing.OFF`. A `HeadlessRun` steps a program a frame at a time, for a test that
gives it input or reads its fields. `app/test_step.mojo` calls the loops' own `step` directly.

## GPU coverage

The GPU backend is covered by four kinds of check:

- **The plan, with no graphics card:** `drawing/test_frame_plan.mojo` checks what `FramePlanner`
  makes of a frame's commands: which share a draw, what starts a new segment, and which textures are
  uploaded and released.
- **Structural parity:** `drawing/test_gpu_parity.mojo` renders one shape kind per frame through
  both backends, with antialiasing off and again at `MEDIUM`, and compares them structurally
  (bounding box, centroid, ink coverage within tolerance, interior colour), not pixel by pixel. The
  rasterisers may legitimately differ at edges, and demanding exactness would rule out GPU
  antialiasing.
- **What only the GPU does:** `run_headless(..., backend=RenderBackend.GPU)` for what parity can't
  see across several commands in one frame: batch breaks, buffer growth, and per-frame texture
  cleanup (`drawing/test_gpu_batching.mojo`), and the GPU capture paths
  (`drawing/test_gpu_capture.mojo`).
- **Per pixel,** where both backends are meant to compute the same colour:
  `drawing/test_gradient_fill.mojo` renders each gradient scene through both and compares every
  pixel at least two pixels from an edge, within one level per channel.

**GPU tests run without a display.** They draw through a `GPURenderer` with no window, as
`run_headless`'s GPU path does. The renderer needs SDL's video running, which a `HeadlessVideo`
starts: create it first, and keep it until the renderer is gone. On Linux it uses SDL's offscreen
driver, which needs no display. On macOS it uses the usual one, which needs a logged-in desktop
session. Window tests that open a window pin `SDL_VIDEODRIVER=dummy` in their own `main`.

**CI draws with Mesa's Vulkan driver for the CPU**, lavapipe. It is enough to catch bugs in the
library's own logic, but blind to those of a graphics card's own driver. To use it on a machine with
a graphics card, set `VK_DRIVER_FILES` to its file, such as
`/usr/share/vulkan/icd.d/lvp_icd.x86_64.json`. It compiles each pipeline in about a second, and
every sample count needs pipelines of its own, so compare frames at `OFF` and `MEDIUM` rather than
at every level.

**Nothing in CI runs a shader on a graphics card.** Lavapipe draws the frames, but `max` needs a
real card that runs Mojo. So a test that shades on one checks the fallback when `has_device()`
(`drawing/_gpu_shading.mojo`) is `False`, and doesn't skip, since CI fails on a skip. CI does
compile every example's shaders as GPU code, in `run-examples` with `CREATE_TARGET_ACCELERATOR` set.
After a change to what shades on the card, run `pixi run test gpu_shading shade_on_gpu
shader_backend gpu_shader_fill gpu_shader_filter` on a machine with one, and again with
`CUDA_VISIBLE_DEVICES=` set, which hides an NVIDIA card from `max` but not from Vulkan.

**A GPU test skips without a graphics device**, and CI fails when one does. A Mac reached only over
SSH may skip them. If they skip on a machine with a working driver, suspect the environment's
libraries shadowing the host driver's: `lib/scripts/activate.sh` preloads the system's libdrm for
that reason. Three checks skip on an NVIDIA card, whose driver can't show frames in an offscreen
window: the one that shows a frame in a window, the one that shows a frame the window refused, and
the one that `AUTO` picks the GPU.

**A renderer that draws several programs forgets each one first**, with `forget_program`
(`drawing/_gpu_programs.mojo`). Every program counts its images and glyphs from the same start, so
one would otherwise draw another's.

## The smoke test

`app/test_smoke.mojo` is built by the pre-commit hook whenever a staged path reaches the library,
and run by the suite. Its uncalled `_windowed_entry_point` still gets type-checked, which gates the
windowed path. Keep it minimal.
