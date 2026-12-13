# Contributing to Create

**Create** is a creative coding library for Mojo, inspired by Processing. It combines the simplicity
and immediacy of creative coding with a structured, modular API, so it works not only for quick
sketches but also for small- to medium-sized projects such as 2D games, simulations and
visualisations.

This guide is for anyone working on Create itself: what the project values, how to make a first
change, building and testing, how changes land, and how to write. What is specific to the library's
code, the documentation or the examples has a guide of its own, listed under [Read
next](#read-next). Using Create is covered in the [user guide](docs/guide/README.md), and how its
code is organised in [ARCHITECTURE.md](ARCHITECTURE.md).

## What Create values

### Early development

Create is in early development and makes no promise of API stability yet. At this stage breaking
changes are fine. Doc churn and rewriting examples or tests are not reasons to reject an idea; judge
a change on whether it makes the library better.

### Design ethos

The API should embody the following principles:

- **Intuitive:** The API should have a quality of obviousness: a call should read clearly, and as
  plain English where it can, such as `canvas.disable_fill()`, `ui.hide(panel)` or
  `context.pause_time()`. Names and behaviours should be easy to understand. Avoid abbreviations;
  prefer clarity over brevity.
- **Ergonomic:** Optimise for the experience of using the library, not for minimising its API
  surface. Common operations should be concise and require minimal ceremony.
- **Modular:** Keep the architecture modular, with clear separation of concerns and minimal
  coupling. Components should be independently understandable and should compose naturally.
- **Consistent:** Similar concepts should be named and behave alike. Establish conventions and apply
  them uniformly rather than introducing special cases without good reason.
- **Composable:** Design APIs and abstractions that work well together. Prefer building blocks that
  can be combined in different ways over rigid, narrowly scoped solutions.
- **Performant:** Performance should be an inherent property of the API, not something users must
  work around. Common operations should be efficient by default, without requiring knowledge of
  internals or specialised APIs to achieve good performance.

## Your first change

Everything Create needs, Mojo included, comes from [pixi](https://pixi.sh); `pixi run` sets up the
environment the first time it is used.

1. **Clone and set up**, once per clone. `pixi run setup` installs the git hooks (see
   [Checks](#checks)). It also tells `git blame` to skip the commits listed in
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

4. **Test what the change can reach**: `pixi run test render` runs one subpackage's tests (see
   [Building and testing](#building-and-testing)), `pixi run run-examples` builds every example and
   runs it headless for a few frames, which catches a change of the public API and a failure at
   startup, and `pixi run lint` checks the conventions (see [Lint](#lint)). New behaviour gets a
   test; how tests are written is in [lib/tests/README.md](lib/tests/README.md).

5. **Commit** with a [Conventional Commits](#commit-messages) message. The pre-commit hook wraps
   staged Markdown, lints the staged files, checks the formatting of staged Mojo (`pixi run format`
   fixes it) and builds a smoke test.

6. **Push and open a pull request.** CI runs the whole suite on it, and it merges once CI passes
   (see [Workflow](#workflow)).

## Building and testing

```bash
mojo run -I lib/src lib/examples/hello/main.mojo       # -I lib/src is required, see below
pixi run example hello                    # by name; no argument lists them
pixi run benchmark frame                  # lib/benchmarks/, same form; frame --cpu for the CPU backend
pixi run benchmark-compile                # how long each program in lib/benchmarks/compile takes to compile; --against main compares
pixi run test                             # whole suite, concurrent; a warning in a test fails it
pixi run test render                      # subpackage, file name sans test_, or path; several allowed
pixi run test -j 4 canvas tween           # pin worker count (default nproc, max 8)
pixi run test --shard 2/4                 # every 4th file from the 2nd; CI runs 4 shards
pixi run precompile                       # type-check the library into build/lib/create.mojoc; a warning fails it
pixi run native                           # build the compiled library, build/lib/libcreate.so; a warning fails it
pixi run build                            # both of the above, at once
pixi run run-examples                     # build every example, benchmark and the template, and run each headless; a warning fails it
pixi run run-examples --shard 2/3         # every 3rd from the 2nd, as for test
pixi run check-standalone                 # a `mojo build` program, run outside the environment
pixi run check-program-size               # three programs compile none of the machinery (ARCHITECTURE.md)
pixi run check-package                    # the conda package from lib/recipe/, built and tested as installed
pixi run lint                             # check the conventions the guides describe; --list lists the rules
pixi run lint --api build/docs/api.json   # the rules over the public API, after pixi run docs
pixi run format                           # Mojo at 80 columns, Markdown prose wrapped at 100
pixi run embed-fonts                      # regenerate text/_noto.mojo after changing a face in text/fonts/
pixi run reference                        # regenerate docs/reference from the docstrings; commit the result
pixi run docs                             # the same, then build the documentation site into build/docs/site
pixi run docs-serve                       # preview it, rebuilt as you edit (rerun after a docstring change)
pixi run docs-site                        # the published site, main and the latest release, into build/docs/published
pixi run setup                            # once per clone: git hooks + blame ignore-revs
```

**`-I lib/src` is required for every `mojo run`**, or `from create import *` fails. Pixi tasks add
it.

**So is a current `build/lib/libcreate.so`**, which a program calls into for the loops, the window
and both replays (see [The compiled library](ARCHITECTURE.md#the-compiled-library)). After changing
anything under `lib/src/`, run `pixi run native` before a plain `mojo run`. A program refuses a
library older than the source it was compiled from, since that library would run the code from
before the change. `example`, `benchmark` and `test` rebuild it themselves.

`example` and `benchmark` run against the precompiled library, `build/lib/create.mojoc` (`-I
build/lib`), not against the source, and call into the compiled library, `build/lib/libcreate.so`,
for the loops, the window and both replays (see [The compiled
library](ARCHITECTURE.md#the-compiled-library)). They depend on the `build` task, which builds both
into `build/lib/` at once, as `precompile` and `native` do one at a time. `test` builds its two at
once too: the compiler works mostly on one core, so the pair takes about as long as the slower of
them.

`test`, `run-examples` and `check-standalone` each build a package of their own into a temporary
folder, and the compiled library beside it, then build every file against that package. So the
library is parsed once rather than once for every file. `test` also builds the compiled library with
every `debug_assert` on (`-D ASSERT=all`), and the test files too, so the tests check Create's
internal invariants, which a normal build doesn't.

**Both are cached by their source.** `lib/scripts/build.sh` builds the package and the compiled
library for all of these, and keeps each result in a cache, `~/.cache/create`, under a hash of what
it was built from: its `.mojo` files, the compiler's version, the checkout's path, the build's flags
and the CPU, since the compiler builds for the CPU it runs on. Set `CREATE_TARGET_CPU` to build the
compiled library and the tests for another CPU, such as `x86-64-v3`, instead: CI does, so that what
one runner builds and caches serves runners with other CPUs too. The package is built from every
file under `lib/src/create`. The compiled library is built from `lib/src/native` and the packages
its imports reach, which is every package but `files`, so a change anywhere else under
`lib/src/create` builds both. A build whose hash is already there copies the result instead, in
under a second. So only a change to the source costs a build, about 20 s for the package and 16 s
for the compiled library (about 50 s for the first build, while the compiler's own cache is empty),
and a test run, a switch back to a branch or an edit undone costs a copy. A result is only ever
served for the source it was built from, so it is never stale. The cache keeps the 20 entries used
last, about 200 MB; set `CREATE_BUILD_CACHE` to another folder to move it, or to nothing to build
without it. CI keeps the cache between runs, so a push that leaves `lib/src/` alone, or a rerun,
copies them too.

**A warning in the library fails its build.** Both builds pass the compiler `--Werror`, so a warning
anywhere under `lib/src/` stops every task that builds the library, `precompile`, `native` and
`test` included, as it would stop CI. The package's build covers every function under
`lib/src/create`, and the compiled library's covers `lib/src/native/libcreate.mojo`, which nothing
else compiles. A warning in a test fails it too: `pixi run test` compiles each test file, and each
stop-cases file, with `--Werror`.

`mojo format`'s grammar is narrower than the compiler's and will abort a commit: `where` is reserved
(not usable as a name), and `;` statement separators don't parse.

### Compile time

**`pixi run benchmark-compile` measures how long a program takes to compile.** It builds a set of
programs one after another, each with an empty compiler cache, and prints each one's median build
time over three runs, the spread of the runs, and how many functions its LLVM IR defines:

- **Three baselines:** `empty` imports nothing, so its time is Mojo's own floor; `imports` only
  imports Create, so it adds the cost of the import alone; and `hello` is the smallest real program.
- **One program for each package,** `lib/benchmarks/compile/use_<package>.mojo`, which uses the
  package as programs do: its common calls and types, and its generic calls with several types,
  since instantiating generic code is where much of the cost is. A program that needs the frame's
  `Canvas` or a `Context` runs a `Program` headless; one that would read a file or open a device
  keeps those calls behind a branch that never runs.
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
mentions, so `List[Command]` counts for `render` as well as `std`. The pass list doesn't name the
code, so to find what is slow, compare the packages' programs, then take calls out of the slow one.

**`--against main` checks that a change helps.** It builds `main`'s package in a temporary worktree
too, builds this checkout's programs against both, alternating between them, and prints both columns
and the change. The programs are the same on both sides, so the change is the library's alone. Two
builds of the same library differ by up to about 2%, so a smaller change is noise; use `--runs 5` to
narrow it. A program that doesn't build against `main`, such as one using a name this change adds,
shows as not building there, and the compiler's error is printed above the table.

The benchmark isn't run in CI, since build times on shared runners vary too much to check against,
but `pixi run run-examples` builds its programs, so they keep compiling as the API changes. When you
add a package, add its program and call it from `everything.mojo`.

### Checks

The three hooks and CI check every change automatically, and the macOS and ARM Linux checks run by
hand:

| Where | Runs |
|---|---|
| `pre-commit` hook (after `pixi run setup`) | Wraps staged Markdown at 100 columns and restages it, lints the staged files (`pixi run lint --staged`), then checks the formatting of staged `.mojo` files and builds `lib/tests/app/test_smoke.mojo`. Constant cost |
| `commit-msg` hook (after `pixi run setup`) | Checks the commit message (see [Commit messages](#commit-messages)) |
| `pre-push` hook (after `pixi run setup`) | When the pushed commits change `lib/src/create`, `docs/reference`, `scripts/docs.py` or `pixi.lock`, regenerates the API reference from each pushed commit and stops the push if the committed `docs/reference` differs, as CI's `linux-x86-64-docs` would. About 15 s, once per push |
| CI ([.github/workflows/ci.yml](.github/workflows/ci.yml)), every PR and push to `main` | Formatting, `mojo precompile` (where a warning fails it), every example and benchmark built, and each example run headless for 30 frames (`pixi run run-examples`), a `mojo build` program run outside the environment (`pixi run check-standalone`), the number of functions hello, a program with a `UI` and one calling every loader compile (`pixi run check-program-size`), the conda package (`pixi run check-package`) on x86-64 and ARM Linux and on macOS, the test suite (where a GL test that skips fails the job), the lint (`pixi run lint`), every commit message of a pull request and the documentation site (`pixi run docs`), which fails when the committed `docs/reference` is out of date, Markdown isn't wrapped or the public API breaks a convention (`pixi run lint --api build/docs/api.json`, from the JSON the site is built from). x86-64 Linux, apart from the package |
| macOS ([.github/workflows/macos.yml](.github/workflows/macos.yml)), by hand: Actions → macOS → Run workflow, on any branch | The examples in two shards, the standalone build and the test suite in four shards on Apple silicon (`macos-examples-1`, `macos-examples-2`, `macos-tests-1`…`macos-tests-4`). Run it before relying on a change that could behave differently there (windowing, GL, library search), and before a release |
| Linux aarch64 ([.github/workflows/linux-aarch64.yml](.github/workflows/linux-aarch64.yml)), by hand: Actions → Linux aarch64 → Run workflow, on any branch | The same on 64-bit ARM Linux (`linux-aarch64-examples-1`, `linux-aarch64-examples-2`, `linux-aarch64-tests-1`…`linux-aarch64-tests-4`). Run it before relying on a change that could behave differently there (atomics and threads, SIMD widths, GL, library search), and before a release |

Both by-hand workflows call [.github/workflows/platform.yml](.github/workflows/platform.yml), which
holds their steps.

The smoke build and `mojo precompile` catch different mistakes, so neither replaces the other.
Building a program type-checks only the `def` bodies the program reaches: it catches an API change
that breaks a caller, but not a broken function that nothing calls. `mojo precompile` type-checks
every function in the library, but not how a program uses them, such as `run[T]` with the program's
own type.

The hook and CI skip their checks when every changed path is inert: `*.md`, `LICENSE`, the issue
forms and the agent and editor config. The list of inert paths is in `.githooks/_inert.sh`, which
the hook and the workflow both read. Two checks run for every change anyway, because Markdown alone
can break them: CI builds the documentation site, and the hook wraps staged Markdown, which CI
checks along with the site. The hook and CI lint every change too, since the lint takes only a
second.

### Lint

`pixi run lint` checks the conventions in these guides that can be decided from the source as it is
written: which package imports which, what each package exports, how a call stops and words its
error, that every stop has a test, how files and tests are named, what the examples may use, the
guide's navigation and the words the prose style rules out. Each failure names the line, the rule
and the section of the guide that states it, so the message is enough to fix it:

```text
lib/src/create/render/camera.mojo:1: layering: render may not import app; it may import: _bytes, _library, _native, _path, _stop, animation, color, geometry, image, math, text (see ARCHITECTURE.md#layering)
```

- **`pixi run lint --list`** lists every rule, what it checks and where the convention is written.
- **`pixi run lint --staged`**, which the pre-commit hook runs, checks the tree as it is staged, so
  it reports what CI's lint would report for the commit, in staged files or not.
- **`pixi run lint --api build/docs/api.json`** runs the rules that need the public API's types and
  signatures, read from the JSON `pixi run docs` writes: `-> Self` on a factory, `Point`s rather
  than `x, y`, `Number` parameters, verbs on values, printing and the canvas's style calls matching
  `Style`'s keywords. CI runs it after building the site.
- **An escape allows one failure on purpose.** Write `# lint: allow <rule>: <reason>` on the line or
  the line above it (`<!-- lint: allow <rule>: <reason> -->` in Markdown). Use one only where the
  convention doesn't fit the case, and say why in the reason, so a reviewer can judge it. An escape
  without a reason, naming no rule, or excusing nothing fails too.
- **Rules that need judgement are left to review:** when to raise rather than stop, checking once,
  writing plainly, and the examples' style. Read the guides for those.

A rule lives in `scripts/lint/rules/`, registered with `@rule` (or `@api_rule`), and has a passing
and a failing self-test in `scripts/lint/tests/`, run by `pixi run lint-tests`. A change that adds a
rule fixes what the rule finds in the same change, so the tree always passes.

## Workflow

`main` is protected by a ruleset: no direct pushes, no force pushes, no deletion, and a linear
history. Every change lands as a pull request, merged once the required check `ci` passes. No
approval is required. `ci` passes when `linux-x86-64-docs` and `linux-x86-64-lint` have passed and
each of the other checks has either passed or been skipped because the change is inert. The other
checks are `linux-x86-64-format`, `linux-x86-64-precompile`, the two example shards
`linux-x86-64-examples-1` and `linux-x86-64-examples-2`, `linux-x86-64-package`,
`linux-aarch64-package` and the four test shards `linux-x86-64-tests-1`…`linux-x86-64-tests-4`.
`macos-package` runs on every pull request too, but `ci` doesn't require it: GitHub's macOS runners
are sometimes not available at all, which would block every merge. When it fails, rerun it or find
out why before merging. **Rebase and merge** is the only merge method enabled: squash and merge
commits are off.

```bash
git switch -c some-change                 # from an up-to-date main
git push -u origin some-change            # pre-push checks docs/reference; CI runs on the PR
gh pr create --fill
gh pr merge --auto --rebase               # merges itself once CI is green
git switch main && git pull --ff-only
```

Each of the branch's commits lands on `main` as it is, rebased onto it with a new hash. Every commit
should therefore build and carry a finished message: tidy the branch before merging, since there is
no squash to tidy it for you. The branch doesn't need to be up to date with `main` to merge, and it
is deleted once merged. A repository admin may bypass the checks to merge a pull request when CI
itself is broken, but never to push to `main` directly.

Releases are cut by a maintainer, as [RELEASING.md](RELEASING.md) describes.

### Commit messages

Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/):
`<type>(<package>): <Summary>`, the summary in the imperative and capitalised.

- The scope is the subpackage the change is confined to (`render`, `geometry`, `app`, …, as in the
  [module table](ARCHITECTURE.md#module-layout)); leave it out when a change spans several packages
  or touches none, such as the root docs or CI.
- The types: `feat`, `fix`, `perf`, `refactor`, `docs`, `test`, `build` (pixi, the recipe,
  dependencies), `ci`, `chore`.
- A breaking change of the public API adds `!` before the colon.

The `commit-msg` hook checks each message as you commit, and CI checks every commit of a pull
request the same way. A `fixup!` commit passes the hook, so you can tidy a branch with `git commit
--fixup`, but CI refuses it until it is squashed into the commit it fixes. The same goes for the
merge commit a `git pull` writes: rebase the branch onto `main` instead (`git pull --rebase`). Keep
the subject `git revert` writes, `Revert "feat(geometry): Add Capsule"`; it passes when the subject
it quotes does.

```text
feat(geometry): Add Capsule
fix(render): Clip a rotated image's edge to the frame
refactor(app)!: Rename Context.window_size to Context.design_size
docs: Move the release process to RELEASING.md
```

## Prose style

The user guide is written for someone new to creative coding as much as for someone who knows
Processing: [Colours](docs/guide/drawing/colours.md) starts from what red, green and blue are.
Everything else written for Create follows the same style: docstrings, comments, READMEs, the
contributor docs, commit messages and pull requests.

- **Say what it does, plainly.** Present tense, active voice, and the reader as "you", never "we".
  Prefer the plain word, and leave out "simply", "easily" and "obviously": what is easy for the
  writer may not be for the reader.
- **Clear over short.** Give a sentence one idea, and spell out a step rather than leave the reader
  to infer it. A longer sentence that reads at once beats a shorter one that has to be read twice.
- **Claim only what is true now.** Describe how the library behaves, not how it used to ("no
  longer", "now"), and check a claim about speed or behaviour before making it.
- **Lead with the point.** A page opens with a paragraph saying what it covers. A paragraph or list
  item that makes one point can open with it in bold: "**Shapes are not filled by default.** A shape
  drawn with no style is…".
- **British spelling in prose, the API's in code:** "Every colour in Create is a `Color`." So
  colour, centre, grey, maths, behaviour, organise.
- **Punctuation:** no Oxford comma ("red, green and blue"); "such as" or "for example", not "e.g."
  or "i.e."; a colon, semicolon or parentheses rather than a dash.
- **Code font for every name from the code:** types, functions, arguments, constants, files and
  commands. Write a call as a program would, `canvas.fill(Color.RED)`, rather than describing it.
- **Headings in sentence case, without a full stop:** "Hue, saturation and value".
- **Examples build.** A complete program starts with `from create import *` and runs as it is. A
  fragment opens with a comment saying where it goes, ``# In `update`:``, and what it assumes, ``#
  In `create`, building the `random` field:``. A comment beside a line says what the line does, in
  lowercase and without a full stop: `# red, mostly transparent`. A comment on a line of its own is
  written in sentences, capitalised and ending in a full stop: `# Follow the player sideways.`
- **Links** are relative and written for GitHub (see [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md)).
  Link a page by its title, and a section by its heading.
- **A section's index page** lists each of its pages as `[Title](page.md): what it covers.`

## Read next

The rest is specific to one part of the repository. Read the guide for the part a change touches:

- [lib/src/CONTRIBUTING.md](lib/src/CONTRIBUTING.md): the library's code conventions: values and
  their verbs, points and vectors, printing, failures and error messages, and the Mojo version. With
  it, [ARCHITECTURE.md](ARCHITECTURE.md) for where code belongs, and the package's own README where
  it has one.
- [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md): the documentation site, the user guide, and how the
  API reference is generated from the docstrings.
- [lib/examples/CONTRIBUTING.md](lib/examples/CONTRIBUTING.md): the examples and the project
  template.
- [lib/tests/README.md](lib/tests/README.md): how tests are written and run, and how the GPU is
  covered.
