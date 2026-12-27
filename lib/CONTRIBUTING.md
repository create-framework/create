# Contributing to the library

How to work on Create's library, which lives in this folder: making a first change, and building,
testing, and measuring it. What applies to the whole repository is in the [main contributing
guide](../CONTRIBUTING.md): what the project values, how a change lands, the checks every change
passes, commit messages, and the prose style. How the library's code is organised is in
[ARCHITECTURE.md](ARCHITECTURE.md), and each part of the library has a guide of its own, listed
under [Read next](#read-next).

## Your first change

Everything Create needs, Mojo included, comes from [pixi](https://pixi.sh); `pixi run` sets up the
environment the first time it is used. The workspace is the repository's, so run every task from the
repository's root, not from this folder.

1. **Clone and set up**, once per clone. `pixi run setup` installs the git hooks (see
   [Checks](../CONTRIBUTING.md#checks)). It also tells `git blame` to skip the commits listed in
   `.git-blame-ignore-revs`, which are bulk reformats and renames:

   ```bash
   git clone https://github.com/create-framework/create.git
   cd create
   pixi run setup
   ```

2. **Run something.** `pixi run example` lists the examples; `pixi run example hello` runs one.

3. **Make the change on a branch**, from an up-to-date `main`: `git switch -c some-change`. Read
   [ARCHITECTURE.md](ARCHITECTURE.md) first for where it belongs and what the package may import,
   the package's README if it has one, and the guide for the part you are changing (see [Read
   next](#read-next)).

4. **Test what the change can reach:**
   - `pixi run test drawing` runs one subpackage's tests (see [Building and
     testing](#building-and-testing)). New behaviour gets a test; how tests are written is in
     [tests/README.md](tests/README.md).
   - `pixi run run-examples` builds every example and runs it headless for a few frames, which
     catches a change of the public API and a failure at startup.
   - `pixi run lint` checks the conventions (see [Lint](../CONTRIBUTING.md#lint)).

5. **Commit** with a [Conventional Commits](../CONTRIBUTING.md#commit-messages) message. The
   pre-commit hook wraps staged Markdown, lints the staged files, checks the formatting of staged
   Mojo (`pixi run format` fixes it) and builds a smoke test.

6. **Push and open a pull request.** CI runs the whole suite on it, and it merges once CI passes
   (see [Workflow](../CONTRIBUTING.md#workflow)).

## Building and testing

```bash
mojo run -I lib/src lib/examples/hello/main.mojo       # -I lib/src is required, see below
pixi run example hello                    # by name; no argument lists them
pixi run benchmark frame                  # lib/benchmarks/, same form; frame --cpu for the CPU backend
pixi run benchmark-compile                # how long each program in lib/benchmarks/compile takes to compile; --against main compares
pixi run test                             # whole suite, concurrent; a warning in a test fails it
pixi run test drawing                     # subpackage, file name sans test_, or path; several allowed
pixi run test -j 4 canvas tween           # pin worker count (default nproc, max 8)
pixi run test --shard 2/4                 # every 4th file from the 2nd; CI runs 4 shards
pixi run precompile                       # type-check the library into build/lib/create.mojoc; a warning fails it
pixi run native                           # build the compiled library, build/lib/libcreate.so; a warning fails it
pixi run build                            # both of the above, at once
pixi run run-examples                     # build every example, benchmark and the template, and run each headless; a warning fails it
pixi run run-examples --shard 2/3         # every 3rd from the 2nd, as for test
pixi run check-standalone                 # a `mojo build` program, run outside the environment
pixi run check-reload                     # several builds of a program, run by the launcher in lib/reload/
pixi run check-program-size               # three programs compile none of the machinery (ARCHITECTURE.md)
pixi run check-package                    # the conda package from lib/recipe/, built and tested as installed
pixi run embed-fonts                      # regenerate text/_noto.mojo after changing a face in text/fonts/
pixi run embed-shaders                    # regenerate drawing/_shaders.mojo after changing a shader in drawing/shaders/
```

**`-I lib/src` is required for every `mojo run`**, or `from create import *` fails. Pixi tasks add
it.

**So is a current `build/lib/libcreate.so`**, which a program calls into for the loops, the window,
and both replays (see [The compiled library](ARCHITECTURE.md#the-compiled-library)). After changing
anything under `lib/src/`, run `pixi run native` before a plain `mojo run`. A program refuses a
library older than the source it was compiled from, since that library would run the code from
before the change. `example`, `benchmark`, and `test` rebuild it themselves.

`example` and `benchmark` run against the precompiled library, `build/lib/create.mojoc` (`-I
build/lib`), rather than the source, with the compiled library beside it. They depend on the `build`
task, which builds both into `build/lib/` at once, as `precompile` and `native` do one at a time.
The compiler works mostly on one core, so the pair takes about as long as the slower of them.

`test`, `run-examples`, `check-standalone`, and `check-reload` each build a package of their own
into a temporary folder, with the compiled library beside it, both at once in the same way, then
build every file against that package. So the library is parsed once rather than once for every
file. `test` also builds the compiled library with every `debug_assert` on (`-D ASSERT=all`), and
the test files too, so the tests check Create's internal invariants, which a normal build doesn't.

**Both are cached by their source.** `lib/scripts/build.sh` builds the package and the compiled
library for all of these, and keeps each result in a cache, `~/.cache/create`. A build whose result
is already there copies it instead, in under a second. So only a change to the source costs a build,
and a test run, a switch back to a branch, or an edit undone costs a copy.

- **The key** is a hash of what the result was built from: its `.mojo` files, the compiler's
  version, the checkout's path, the build's flags, and the CPU, since the compiler builds for the
  CPU it runs on. A result is only ever served for the source it was built from, so it is never
  stale.
- **What each is built from:** the package from every file under `lib/src/create`, and the compiled
  library from `lib/src/native` and the packages its imports reach, which is every package but
  `files`. So a change under `lib/src/create` builds both, unless it is confined to `files`.
- **What a build costs:** about 20 s for the package and 16 s for the compiled library, or about 50
  s for the first build, while the compiler's own cache is empty.
- **Another CPU:** set `CREATE_TARGET_CPU` to build the compiled library and the tests for another
  CPU, such as `x86-64-v3`. CI does, so that what one runner builds and caches serves runners with
  other CPUs too.
- **The cache's size:** it keeps the 20 entries used last, about 200 MB. Set `CREATE_BUILD_CACHE` to
  another folder to move it, or to nothing to build without it.
- **In CI**, the cache is kept between runs, so a push that leaves `lib/src/` alone, or a rerun,
  copies the results too.

**A warning in the library fails its build.** Both builds pass the compiler `--Werror`, so a warning
anywhere under `lib/src/` stops every task that builds the library, `precompile`, `native`, and
`test` included, as it would stop CI. The package's build covers every function under
`lib/src/create`, and the compiled library's covers `lib/src/native/libcreate.mojo`, which nothing
else compiles. A warning in a test fails it too: `pixi run test` compiles each test file, and each
stop-cases file, with `--Werror`.

### Compile time

**`pixi run benchmark-compile` measures how long a program takes to compile.** It builds a set of
programs one after another, each with an empty compiler cache, and prints each one's median build
time over three runs, the spread of the runs, and how many functions its LLVM IR defines:

- **Three baselines:** `empty` imports nothing, so its time is Mojo's own floor; `imports` only
  imports Create, so it adds the cost of the import alone; and `hello` is the smallest real program.
- **One program for each package,** `lib/benchmarks/compile/use_<package>.mojo`, which uses the
  package as programs do: its common calls and types, and its generic calls with several types,
  since instantiating generic code is where much of the cost is. A program that needs the frame's
  `Canvas`, the time, or the input runs a `Program` headless; one that would read a file or open a
  device keeps those calls behind a branch that never runs.
- **`everything.mojo`** calls every package's program, and uses types of its own with Create's
  generics, as a real program does. Its time is a representative bound on what a program compiles,
  not the most any program can.

Each row shows its difference from `imports`, which is what the program's use of Create costs. The
function count doesn't follow build time closely: much of the time is spent before any IR exists, so
a package with few functions can still be slow to compile.

**To build only some of the programs, name them:** `pixi run benchmark-compile use_ui hello` builds
those two. A program is named by its file's name in `lib/benchmarks/compile` without `.mojo`, or as
`hello`; any other program can be given by its path.

**`--breakdown PROGRAM` shows where one program's time goes.** It lists the compiler's largest
passes (from `mojo build --mlir-timing`), which say which stage is slow, such as loading the
declarations a program reaches (`Import Mojo`) or LLVM, and the program's IR functions counted by
package. A function counts for the package its name is in and for every Create package its name
mentions, so `List[Command]` counts for `drawing` as well as `std`. The pass list doesn't name the
code, so to find what is slow, compare the packages' programs, then take calls out of the slow one.

**`--against main` checks that a change helps.** It builds `main`'s package in a temporary worktree
too, builds this checkout's programs against both, alternating between them, and prints both columns
and the change. The programs are the same on both sides, so the change is the library's alone. Two
builds of the same library differ by up to about 2%, so a smaller change is noise; use `--runs 5` to
narrow it. A program that doesn't build against `main`, such as one using a name this change adds,
shows as not building there, and the compiler's error is printed above the table.

Two things to keep in mind when you change or measure what a program compiles:

- **A large value kept in a field** costs the optimiser time on every move of the program's struct,
  growing faster than its fields. So a widget keeps its look, several resolved styles, behind an
  `ArcPointer` (`lib/src/create/ui/_standalone.mojo`, `_Looked`). A `Style` keeps its 26 optional
  parts behind one too (`lib/src/create/drawing/style.mojo`, `_StyleParts`), so copying or dropping
  a style, which every widget's constructor does several times, costs a reference count rather than
  a branch for each part.
- **A value built and dropped costs nothing** once optimised, since the optimiser deletes it: to
  measure what a call costs, keep its result.

The benchmark isn't run in CI, since build times on shared runners vary too much to check against,
but `pixi run run-examples` builds its programs, so they keep compiling as the API changes. When you
add a package, add its program and call it from `everything.mojo`.

## Read next

The rest is specific to one part of the library. Read the guide for the part a change touches:

- [src/CONTRIBUTING.md](src/CONTRIBUTING.md): the library's code conventions: values and their
  verbs, points and vectors, printing, failures and error messages, and the Mojo version. With it,
  [ARCHITECTURE.md](ARCHITECTURE.md) for where code belongs, and the package's own README where it
  has one.
- [examples/CONTRIBUTING.md](examples/CONTRIBUTING.md): the examples and the project template.
- [tests/README.md](tests/README.md): how tests are written and run, and how the GPU is covered.
