# Architecture

Create uses a single monorepo containing all its projects. This page describes how it is laid out:
which folder holds which project, what the projects share at the root, and where each project's own
architecture is described. How the library is organised inside, its packages and which may import
which, is in [lib/ARCHITECTURE.md](lib/ARCHITECTURE.md).

## The folders

| Folder | Holds |
|---|---|
| [lib/](lib/) | The library: its source (`lib/src/`), tests, examples, benchmarks, the project template, the package recipe and the scripts that build, test and run it. [lib/ARCHITECTURE.md](lib/ARCHITECTURE.md) describes its code |
| [cli/](cli/) | The command line tool, `create-cli`: the `create` command (`cli/bin/create`, one POSIX `sh` script), its tests and its package recipe. [cli/CONTRIBUTING.md](cli/CONTRIBUTING.md) describes how it is organised |
| [docs/](docs/) | The documentation site: the user guide, the API reference generated from the library's docstrings, and the site's theme |
| [assets/](assets/) | The logo and the GIFs, shown by the README and the site and loaded by some examples |
| [scripts/](scripts/) | What the whole repository uses: the lint (`scripts/lint/`), the scripts that build the site (`docs.py`, `docs_site.py`, `docs_theme/`) and the Markdown wrapper (`wrap_markdown.py`) |
| [.githooks/](.githooks/), [.github/](.github/) | The git hooks and CI, which check every project (see [Checks](CONTRIBUTING.md#checks)) |
| `.agents/`, `.claude/`, `.vscode/` | The agent and editor config |

## What the projects share

- **One pixi workspace,** `pixi.toml` at the root, with every task. Each task runs from the root, so
  a script names its paths from there, such as `lib/src/create`.
- **One build folder,** `build/` at the root, with a folder for each project's outputs: the
  library's precompiled package and compiled library in `build/lib/`, the command line tool's
  package in `build/cli/`, and the documentation site in `build/docs/`. Deleting `build/` cleans
  everything.
- **One version,** `version` in `pixi.toml`, which both packages are built and released at (see
  [RELEASING.md](RELEASING.md)).
- **One documentation site,** built from `docs/` and the root `README.md`. Its API reference is read
  from the library's source, `lib/src/create`.
- **One lint,** `pixi run lint`, which checks every project's conventions, and one set of hooks and
  CI jobs.
- **The contributor and agent docs** come in two levels: the root's describe the repository and how
  a change lands, and each project's folder describes the project.

## How the projects depend on each other

**The command line tool uses the library only as a released package.** `create new` adds the newest
Create from the channel to a new project, and nothing in `cli/` reads `lib/`. Three things tie them
together all the same:

- **The project template** is the library's, in `lib/template/`. The library's package installs it
  to `share/create/template`, and `create new` copies it from the project's environment, so a
  project starts from the template written for the Create it has.
- **The release notes' address:** `create update` links a Create release's notes at this
  repository's `releases/tag/vX.Y.Z`.
- **The tool's tests** run against the newest Create on the channel, not against this checkout's
  library, so a change to the library reaches them once it is released.
