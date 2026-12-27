# Architecture

Create's projects live in one repository. This page describes how it is laid out: which folder holds
which project, what the projects share at the root, and how the projects depend on each other. Each
project's row in the table below links to where its own organisation is described.

## The folders

| Folder | Holds |
|---|---|
| [lib/](lib/) | The library: its source (`lib/src/`), tests, examples, benchmarks, the project template, the launcher that reloads a program (`lib/reload/`), the package recipe, and the scripts that build, test, and run it. [lib/ARCHITECTURE.md](lib/ARCHITECTURE.md) describes its code |
| [cli/](cli/) | The command line tool, `create-cli`: the `create` command (`cli/bin/create`, one POSIX `sh` script), its tests, and its package recipe. [How it is organised](cli/CONTRIBUTING.md#how-it-is-organised) describes it |
| [docs/](docs/) | The documentation site's pages: the user guide, and the API reference generated from the library's docstrings. The site's config is `zensical.toml` at the root. [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md) describes how the site is built |
| [assets/](assets/) | The logo, drawn by its [generator](assets/logo/generator.mojo) (`pixi run logo`), and its animation, a GIF recorded by the [logo example](lib/examples/logo/main.mojo). The README and the site show them, and some examples load the logo |
| [scripts/](scripts/) | What the whole repository uses: the lint (`scripts/lint/`), the scripts that build the site (`docs.py`, `docs_site.py`, `docs_theme/`) and the Markdown wrapper (`wrap_markdown.py`) |
| [.githooks/](.githooks/), [.github/](.github/) | The git hooks and CI, which check every project (see [Checks](CONTRIBUTING.md#checks)) |
| `.agents/`, `.vscode/`, `skills-lock.json` | The agent and editor config |
| The root's files | The workspace (`pixi.toml`, `pixi.lock`), the site's config (`zensical.toml`), the README, the licence, the contributor and agent docs (`CONTRIBUTING.md`, `ARCHITECTURE.md`, `RELEASING.md`, `AGENTS.md`) and git's own config |

## What the projects share

- **One pixi workspace,** `pixi.toml` at the root, with every task. Each task runs from the root, so
  a script names its paths from there, such as `lib/src/create`.
- **One build folder,** `build/` at the root, with a folder for each project's outputs: the
  library's precompiled package and compiled library in `build/lib/`, the command line tool's
  package in `build/cli/`, and the documentation site in `build/docs/`. Deleting `build/` removes
  them all, but not the library's build cache, `~/.cache/create`, which the next build copies from
  (see [Building and testing](lib/CONTRIBUTING.md#building-and-testing)).
- **One version,** `version` in `pixi.toml`, which both packages are built and released at (see
  [RELEASING.md](RELEASING.md)).
- **One documentation site,** built from `docs/` and the root `README.md`. Its API reference is read
  from the library's source, `lib/src/create`.
- **One lint,** `pixi run lint`, which checks every project's conventions, and one set of hooks and
  CI jobs.
- **The contributor and agent docs** start at the root, which describes the repository and how a
  change lands. Each project's folder describes the project, and a project may go deeper: the
  library has guides of its own for its source, its examples, and its tests.

## How the projects depend on each other

**The command line tool uses the library only as a released package.** `create new` adds the newest
Create from the channel to a new project, and nothing in `cli/` reads `lib/`. Four things tie them
together all the same:

- **The project template** is the library's, in `lib/template/`. The library's package installs it
  to `share/create/template`, and `create new` copies it from the project's environment, so a
  project starts from the template written for the Create it has.
- **The launcher** that `create watch` updates a running program with is the library's too, in
  `lib/reload/`, and its package installs it to `share/create/reload`. The tool builds it from the
  project's environment (see [Reloading a program](lib/ARCHITECTURE.md#reloading-a-program)).
- **The release notes' address:** `create update` links a Create release's notes at this
  repository's `releases/tag/vX.Y.Z`.
- **The tool's end-to-end test** (`pixi run cli-e2e`) runs against the newest Create on the channel,
  not against this checkout's library, so a change to the library reaches it once it is released.
  The offline tests (`pixi run cli-test`) use a stub `pixi` and install no Create at all.
