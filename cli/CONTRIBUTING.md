# Contributing to the command line tool

**create-cli** is the command line tool for Create, the creative coding library for Mojo, and lives
in this folder. It starts, runs, builds, and updates Create projects, and leaves the work itself to
[pixi](https://pixi.sh).

This guide is for anyone working on the command line tool: what it values, how to make a first
change, how it is organised, building and testing it, and its code's conventions. What applies to
the whole repository is in the [main contributing guide](../CONTRIBUTING.md): what the project
values, how a change lands, commit messages, and the prose style. Releases are cut by a maintainer,
as [RELEASING.md](../RELEASING.md) describes. Using the tool is covered in the [README](README.md).

## What the CLI values

The CLI follows [Create's design ethos](../CONTRIBUTING.md#design-ethos): intuitive, ergonomic,
modular, consistent, composable, and performant. For a command line tool that means:

- **Intuitive:** Commands and options say what they do, in full words. Every command has a `--help`,
  and an error says what went wrong and what to do about it.
- **Ergonomic:** The common path is one short command that works from anywhere inside a project.
  Pixi's output is shown only when it helps (`--verbose`, or a failure).
- **Consistent:** Commands take their options, report their steps, and fail alike, through the same
  helpers (`die`, `step`, `quietly`).
- **No lock-in:** A project is a plain pixi project. Everything the CLI does, pixi can do by hand;
  the CLI keeps no configuration or state of its own.
- **Safe:** A command that fails leaves nothing half-made behind, and a new project always builds:
  its template comes from the Create release it installs, which is written and tested for that
  release.

## Your first change

Everything the CLI needs comes from pixi, in the repository's workspace at its root, in an
environment of its own, `cli`; `pixi run` sets up the environment the first time it is used. Run
every task from the repository's root, not from this folder.

1. **Clone and set up**, once per clone. `pixi run setup` installs the git hooks (see
   [Checks](#checks)):

   ```bash
   git clone https://github.com/create-framework/create.git
   cd create
   pixi run setup
   ```

2. **Run it from the checkout.** `cli/bin/create` runs as it is: `cli/bin/create new /tmp/demo`.

3. **Make the change on a branch**, from an up-to-date `main`: `git switch -c some-change`. [How it
   is organised](#how-it-is-organised) says where it belongs.

4. **Test it**: `pixi run cli-lint` and `pixi run cli-test` take a few seconds. New behaviour gets a
   test in `tests/unit.sh`; a change that reaches pixi or Create for real also runs `pixi run
   cli-e2e`.

5. **Commit** with a [Conventional Commits](../CONTRIBUTING.md#commit-messages) message, scoped
   `cli`: `fix(cli): Pass over a pixi.toml without a main.mojo`. The pre-commit hook runs the lint
   and the offline tests.

6. **Push and open a pull request.** CI runs everything on Linux and macOS, and it merges once CI
   passes (see [Workflow](../CONTRIBUTING.md#workflow)).

## How it is organised

| Path | What it is |
|---|---|
| [bin/create](bin/create) | The CLI: one POSIX `sh` script, with a `cmd_<name>` and a `usage_<name>` per command |
| [tests/unit.sh](tests/unit.sh) | Offline tests: `bin/create` against a stub `pixi` that records how it is called |
| [tests/e2e.sh](tests/e2e.sh) | End to end, against the real pixi and the newest Create: `create new`, then `build`, `update`, `upgrade`, and `doctor` |
| [recipe/recipe.yaml](recipe/recipe.yaml) | The `noarch` conda package; the build writes the repository's version into the script |
| [scripts/package.sh](scripts/package.sh) | Builds the package at the repository's version, `version` in the root `pixi.toml` |

**The project template is Create's.** `create new` adds the newest Mojo and Create, and pixi pins
the project to the versions it resolved. It then copies the template that Create package installs at
`share/create/template` in the project's environment, and replaces `MyApp` in its `main.mojo` with
the project's name in PascalCase, the name of the program's struct (`struct_name` says how), and
fills in the window's title, or leaves it out where the struct's name in words is the title already
(`fill_name` says when). The template is the library's, in [lib/template/](../lib/template/) (see
[The project template](../lib/examples/CONTRIBUTING.md#the-project-template)), and the library's CI
builds it, so each Create release ships one written for it. A Create older than 0.3.1 ships no
template, and `create new` says so.

**The launcher is Create's too.** `create watch` builds the project as a shared library, and a small
program that comes with Create, the launcher, runs it. Both are built from the files that Create
package installs at `share/create/reload` (see [Reloading a
program](../lib/ARCHITECTURE.md#reloading-a-program)). After a save, `create watch` builds the next
library and writes its path to a file, which is removed once the running program sees it. If the
file is still there after 5 seconds, the program is stuck, and `create watch` starts the launcher
again. After an update of Mojo or Create, `create watch` builds the launcher again and starts the
new one, since the one running keeps the Create it opened. A Create that ships no launcher has its
program stopped and the next one started instead.

## Building and testing

```bash
cli/bin/create new /tmp/demo   # the CLI runs from the checkout
pixi run cli-lint              # shellcheck every script
pixi run cli-test              # offline tests against a stub pixi, a few seconds
pixi run cli-e2e               # end to end against the real pixi; needs the network, takes minutes
pixi run cli-package           # the conda package, built and tested, into build/cli/
pixi run setup                 # once per clone: the git hooks
```

### Checks

Two tiers of automated checks:

| Where | Runs |
|---|---|
| `pre-commit` hook (after `pixi run setup`) | `pixi run cli-lint` and `pixi run cli-test`, when a staged path can reach them (see `.githooks/_inert.sh`). A few seconds |
| CI ([.github/workflows/ci.yml](../.github/workflows/ci.yml)), every PR and push to `main` that can reach the CLI, and weekly | `linux-x86-64-cli`: the lint, the offline tests, the end-to-end test, and the package; `macos-cli`: the same without the lint, not required to merge. The weekly run tests the CLI against new pixi and Create releases while it is unchanged |

## Code conventions

- **POSIX `sh`, not bash.** `bin/create` runs under `/bin/sh` on Linux and macOS, whose shells
  differ in the corners; CI runs the tests on both. Every script passes `shellcheck`.
- **Pixi does the work.** The CLI shells out to pixi rather than reimplementing it, and depends on
  nothing pixi doesn't provide.
- **A command is a `cmd_<name>` and a `usage_<name>`,** dispatched at the bottom of the script. Its
  `--help` prints the `usage_` text; a new command also gets a line in `usage`, the README's usage
  block and bullet, and tests.
- **Output** follows the [output style](#output-style): progress through `step`, errors through
  `die` (to stderr, exiting 1), pixi's own output through `quietly`, and every colour through `out`
  or `err`.
- **Clean up on failure.** A command that makes files removes them if it fails, as `create new` does
  through its `EXIT` trap.
- **Tests:** a behaviour the stub pixi can show is tested in `tests/unit.sh`; only what needs the
  real pixi or Create goes in `tests/e2e.sh`. A test that changes the environment does it in a
  subshell.

### Output style

The CLI's output is quiet: plain text, with a few colours that each mean one thing, so a reader
learns them once. It follows [Homebrew](https://brew.sh)'s steps and the [Command Line Interface
Guidelines](https://clig.dev).

**Styles.** Text is styled only through `out <style> <text>` (stdout) and `err <style> <text>`
(stderr), never with escape codes of its own. There are seven styles, and each has one job:

| Style | Looks | For |
|---|---|---|
| `step` | bold blue | The `==>` of a step |
| `bold` | bold | A step's text, a heading (`Usage:`, `Options:`), the name of what a command made |
| `dim` | dim | Detail the reader can skip: an unchanged version, the version before a change, a release notes link |
| `good` | green | What succeeded or is new: a new version, doctor's `✓` |
| `warn` | bold yellow | Something worth a look: a note's heading, doctor's `–` |
| `bad` | bold red | What failed: `create:` before an error, doctor's `✗`, `<n> problems found.` |
| `command` | cyan | A command, wherever output or help writes one: `create upgrade`, `'create run gpu'` |

**When there is colour.** Each stream decides for itself: colour on a terminal, never with
`NO_COLOR` set, and always with `FORCE_COLOR` set (not `0`) unless `NO_COLOR` is too. Help printed
to stderr after a wrong command follows stderr's choice.

**Symbols.** `==>` starts a step and `->` joins an old version to a new one. `create doctor` marks a
line `✓`, `–`, or `✗`, or `ok`, `--`, and `!!` where the locale is not UTF-8. Nothing else: no
emoji, spinners, boxes, or progress bars.

**The shapes output takes:**

- **A step** is `==> <Verb>ing <what>`, such as `==> Updating project 'demo'`, one before each phase
  that waits on pixi or Mojo. A name in it is in single quotes.
- **A result** is indented two spaces under its step, such as ` create 0.2.0 -> 0.3.0`, or is one
  line of its own after it, such as `Built <path>`.
- **A note** is a blank line, a heading ending in `:` in `warn`, its items indented two spaces, a
  blank line, then plain sentences, ending with a hint.
- **A command** in text is in single quotes inside a sentence (`see 'create update --help'`), and
  bare after a colon that ends a hint (`To upgrade anyway, use: create upgrade`). The quotes stay
  unstyled, so the text reads the same without colour.
- **An error** is one line, `create: <what went wrong>`, starting lowercase, then `; ` and what to
  do about it when there is something: `unknown option '--x'; see 'create update --help'`.

**Words.** Plurals follow the count (`1 problem found.`, `2 problems found.`); nothing writes
`problem(s)`. The CLI calls itself `create` in errors, as the command typed, and `create-cli` only
where it names the package (`--version`, `pixi global update create-cli`).
