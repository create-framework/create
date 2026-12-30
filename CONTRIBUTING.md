# Contributing to Create

**Create** is a creative coding framework for Mojo. It combines the simplicity and immediacy of
creative coding with a structured, modular API, so it works not only for quick sketches but also for
small- to medium-sized projects such as 2D games, simulations, and visualisations.

This guide is for anyone who wants to contribute to Create itself. It covers what applies to the
whole repository: what the project values, its tasks, the checks every change passes, the lint, how
a change lands, and the prose style. The repository holds all of Create's projects, laid out as
[ARCHITECTURE.md](ARCHITECTURE.md) describes, and each project has a contributing guide of its own,
listed under [Read next](#read-next).

## What Create values

### Early development

Create is in early development and makes no promise of API stability yet. At this stage breaking
changes are fine. Churn in docs, examples, or tests does not provide a basis for rejecting an idea.
Changes are judged solely on whether they make the library better.

### Design ethos

The API should embody the following principles:

- **Intuitive:** The API should have a quality of obviousness: a call should read clearly, and as
  plain English where it can, such as `canvas.disable_fill()`, `ui.hide(panel)`, or
  `app.time.pause()`. Names and behaviours should be easy to understand. Avoid abbreviations; prefer
  clarity over brevity.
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

## The repository's pixi tasks

Everything Create needs, Mojo included, comes from [pixi](https://pixi.sh), in one workspace at the
root, and every task runs from the root. These tasks are the whole repository's; each project's
guide lists its own:

```bash
pixi run lint                             # check the conventions the guides describe; --list lists the rules
pixi run lint --api build/docs/api.json   # the rules over the public API, after pixi run docs
pixi run format                           # Mojo at 80 columns, Markdown prose wrapped at 100
pixi run reference                        # regenerate docs/reference from the docstrings; commit the result
pixi run docs                             # the same, then build the documentation site into build/docs/site
pixi run docs-serve                       # preview it, rebuilt as you edit (rerun after a docstring change)
pixi run docs-site                        # the published site, main and the latest release, into build/docs/published
pixi run logo                             # redraw the logo's files from assets/logo/generator.mojo
pixi run setup                            # once per clone: git hooks + blame ignore-revs
pixi task list                            # every task, with what it does
```

## Checks

The three hooks and CI check every change automatically, and the macOS and ARM Linux checks run by
hand:

| Where | Runs |
|---|---|
| `pre-commit` hook (after `pixi run setup`) | Wraps staged Markdown at 100 columns and restages it, and lints the staged files (`pixi run lint --staged`). When a staged path reaches the library, it also checks the formatting of staged `.mojo` files and builds `lib/tests/app/test_smoke.mojo`. When one reaches the command line tool, it runs `pixi run cli-lint` and `pixi run cli-test`. Constant cost |
| `commit-msg` hook (after `pixi run setup`) | Checks the commit message (see [Commit messages](#commit-messages)) |
| `pre-push` hook (after `pixi run setup`) | When the pushed commits change `lib/src/create`, `docs/reference`, `scripts/docs.py`, or `pixi.lock`, regenerates the API reference from each pushed commit and stops the push if the committed `docs/reference` differs, as CI's `linux-x86-64-docs` would. About 15 s, once per push |
| CI ([.github/workflows/ci.yml](.github/workflows/ci.yml)), every pull request and push to `main` | The checks listed below the table, on x86-64 Linux, and the package on ARM Linux and macOS too |
| CI, for a change that reaches the command line tool, and weekly | `linux-x86-64-cli`: shellcheck (`pixi run cli-lint`), the offline tests (`cli-test`), the end-to-end test against the real pixi and the newest Create (`cli-e2e`) and the package (`cli-package`). `macos-cli` runs the same on Apple silicon without the lint, and `ci` doesn't require it, as it doesn't require `macos-package`. The weekly run tests the tool against new pixi and Create releases while it is unchanged |
| macOS ([.github/workflows/macos.yml](.github/workflows/macos.yml)), by hand: Actions → macOS → Run workflow, on any branch | The examples in two shards, the standalone build, and the test suite in four shards on Apple silicon (`macos-examples-1`, `macos-examples-2`, `macos-tests-1`…`macos-tests-4`). Run it before relying on a change that could behave differently there (windowing, the GPU, library search), and before a release |
| Linux aarch64 ([.github/workflows/linux-aarch64.yml](.github/workflows/linux-aarch64.yml)), by hand: Actions → Linux aarch64 → Run workflow, on any branch | The same on 64-bit ARM Linux (`linux-aarch64-examples-1`, `linux-aarch64-examples-2`, `linux-aarch64-tests-1`…`linux-aarch64-tests-4`). Run it before relying on a change that could behave differently there (atomics and threads, SIMD widths, the GPU, library search), and before a release |

Both by-hand workflows call [.github/workflows/platform.yml](.github/workflows/platform.yml), which
holds their steps.

**What CI runs** on every pull request and push to `main`, by job:

- **`linux-x86-64-format`:** the formatting (`pixi run format`).
- **`linux-x86-64-precompile`:** `mojo precompile`, where a warning fails it.
- **`linux-x86-64-examples-1` and `-2`:** every example and benchmark built, and each example run
  headless for 30 frames (`pixi run run-examples`), with its shaders compiled for an NVIDIA graphics
  card too, although the runners have none. The first shard also runs a `mojo build` program outside
  the environment (`pixi run check-standalone`) and counts the functions three programs compile:
  hello, a program with a `UI`, and one calling every loader (`pixi run check-program-size`). The
  second also reloads a program with the launcher in `lib/reload/` (`pixi run check-reload`).
- **`linux-x86-64-tests-1`…`-4`:** the test suite in four shards, where a GPU test that skips fails
  the job.
- **`linux-x86-64-package`, `linux-aarch64-package`, and `macos-package`:** the conda package (`pixi
  run check-package`).
- **`linux-x86-64-shaders`:** the GPU backend's shaders compiled again (`pixi run embed-shaders`),
  which fails when the committed `lib/src/create/drawing/_shaders.mojo` differs.
- **`linux-x86-64-lint`:** the lint (`pixi run lint`), its self-tests (`pixi run lint-tests`) and
  every commit message of a pull request.
- **`linux-x86-64-docs`:** the documentation site (`pixi run docs`), which fails when the committed
  `docs/reference` is out of date, Markdown isn't wrapped, or the public API breaks a convention
  (`pixi run lint --api build/docs/api.json`, from the JSON the site is built from).

The smoke build and `mojo precompile` catch different mistakes, so neither replaces the other.
Building a program type-checks only the `def` bodies the program reaches: it catches an API change
that breaks a caller, but not a broken function that nothing calls. `mojo precompile` type-checks
every function in the library, but not how a program uses them, such as `run[T]` with the program's
own type.

The hook and CI run a project's checks only when a changed path can reach them, and skip them all
when every changed path is inert: `*.md`, `LICENSE`, the issue forms, and the agent and editor
config. A change confined to `cli/` skips the library's checks, and one that touches neither `cli/`
nor the workspace, the hooks, or `ci.yml` skips the command line tool's. Both lists are in
`.githooks/_inert.sh`, which the hook and the workflow both read. Two checks run for every change
anyway, because Markdown alone can break them: CI builds the documentation site, and the hook wraps
staged Markdown, which CI checks along with the site. The hook and CI lint every change too, since
the lint takes only a second.

## Lint

`pixi run lint` checks the conventions in these guides that can be decided from the source as it is
written: which package imports which, what each package exports, how a call stops and words its
error, that every stop has a test, how files and tests are named, what the examples may use, the
guide's navigation, and the words the prose style rules out. Each failure names the line, the rule,
and the section of the guide that states it, so the message is enough to fix it:

```text
lib/src/create/drawing/camera.mojo:1: layering: drawing may not import app: app is in Application, a layer further out than drawing's (Drawing); a package imports only its own layer and those further in (see lib/ARCHITECTURE.md#layering)
```

- **`pixi run lint --list`** lists every rule, what it checks, and where the convention is written.
- **`pixi run lint --staged`**, which the pre-commit hook runs, checks the tree as it is staged, so
  it reports what CI's lint would report for the commit, in staged files or not.
- **`pixi run lint --api build/docs/api.json`** runs the rules that need the public API's types and
  signatures, read from the JSON `pixi run docs` writes: `-> Self` on a factory, `Point`s rather
  than `x, y`, `Number` parameters, verbs on values, printing, and the canvas's style calls matching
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
approval is required. `ci` passes when `linux-x86-64-docs` and `linux-x86-64-lint` have passed, and
every other Linux check under [Checks](#checks), `linux-x86-64-cli` included, has either passed or
been skipped because the change can't reach it. `macos-package` and `macos-cli` run on pull requests
too, but `ci` doesn't require them: GitHub's macOS runners are sometimes not available at all, which
would block every merge. When one fails, rerun it or find out why before merging. **Rebase and
merge** is the only merge method enabled: squash and merge commits are off.

```bash
git switch -c some-change                 # from an up-to-date main
git push -u origin some-change            # pre-push checks docs/reference; CI runs on the PR
gh pr create                              # offers the pull request template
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
`<type>(<scope>): <Summary>`:

- The types are: `feat`, `fix`, `perf`, `refactor`, `docs`, `test`, `build` (pixi, the recipe,
  dependencies), `ci`, `chore`.
- The scope is the project or subpackage of the repository a change is confined to. The allowed
  scopes are:
  - a subpackage of the library, such as `drawing`, `geometry`, or `app`, for a change confined to
    it, as in the [module table](lib/ARCHITECTURE.md#module-layout)
  - `lib`, for a change confined to the library but spanning several subpackages
  - `cli`, for a change confined to the command line tool
  - None: leave it out when a change spans several projects or touches files at the repository's
    root.
- A breaking change of the public API adds `!` before the colon.
- The summary is in the imperative and uses sentence case (first letter capitalised), without a full
  stop.

The `commit-msg` hook checks each message as you commit, and CI checks every commit of a pull
request the same way. A `fixup!` commit passes the hook, so you can tidy a branch with `git commit
--fixup`, but CI refuses it until it is squashed into the commit it fixes. The same goes for the
merge commit a `git pull` writes: rebase the branch onto `main` instead (`git pull --rebase`). Keep
the subject `git revert` writes, `Revert "feat(geometry): Add Capsule"`; it passes when the subject
it quotes does.

```text
feat(geometry): Add Capsule
fix(drawing): Clip a rotated image's edge to the frame
refactor!: Rename Context to App
docs: Move the release process to RELEASING.md
```

### AI assistance

Contributions are welcome however they were made, including with the help of an AI tool. You are the
author of what you submit, and responsible for it, as you would be for code written with any other
tool.

**Say that an AI tool helped, but don't credit it as a co-author.** End the message of a commit that
an AI tool helped write with the trailer `Assisted-by: AI`, and end the pull request's description
with the same line. Never name an AI model, or the company that makes it, in a `Co-authored-by`
trailer: a co-author is a person who contributed to the commit. The `commit-msg` hook and CI refuse
a `Co-authored-by` trailer that names an AI tool.

```text
fix(drawing): Clip a rotated image's edge to the frame

Assisted-by: AI
```

## Prose style

The user guide is written for someone new to creative coding as much as for someone who knows
Processing: [Colours](docs/guide/drawing/colours.md) starts from what red, green, and blue are.
Everything else written for Create follows the same style: docstrings, comments, READMEs, the
contributor docs, commit messages, and pull requests.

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
- **Punctuation:** an Oxford comma in a list of three or more ("red, green, and blue"); "such as" or
  "for example", not "e.g." or "i.e."; a colon, semicolon, or parentheses rather than a dash.
- **Code font for every name from the code:** types, functions, arguments, constants, files, and
  commands. Write a call as a program would, `canvas.fill(Color.RED)`, rather than describing it.
- **Headings in sentence case, without a full stop:** "Hue, saturation, and value".
- **Examples build.** A complete program starts with `from create import *` and runs as it is. A
  fragment opens with a comment saying where it goes, ``# In `update`:``, and what it assumes, ``#
  In `__init__`, building the `random` field:``. A comment beside a line says what the line does, in
  lowercase and without a full stop: `# red, mostly transparent`. A comment on a line of its own is
  written in sentences, capitalised, and ending in a full stop: `# Follow the player sideways.`
- **Links** are relative and written for GitHub (see [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md)).
  Link a page by its title, and a section by its heading.
- **A section's index page** lists each of its pages as `[Title](page.md): what it covers.`

## Read next

The rest is specific to one part of the repository. Read the guide for the part a change touches:

- [lib/CONTRIBUTING.md](lib/CONTRIBUTING.md): the library: a first change, building, testing, and
  measuring compile time, and from there the guides to its code, examples, and tests.
- [cli/CONTRIBUTING.md](cli/CONTRIBUTING.md): the command line tool: what it values, a first change,
  building and testing, and its code's conventions and output style.
- [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md): the documentation site, the user guide, and how the
  API reference is generated from the docstrings.
