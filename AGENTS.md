# AGENTS.md: Create

## Read always

[CONTRIBUTING.md](CONTRIBUTING.md) applies to every task and is imported below: what the project
values, the repository's tasks, the checks and the lint, the workflow and commit messages, and the
prose style.

@CONTRIBUTING.md

## The projects

The repository holds Create's projects side by side, and what they share at the root (see
[ARCHITECTURE.md](ARCHITECTURE.md)). Each project's folder has an `AGENTS.md` of its own, which
loads when you work there; read it before changing anything in the project:

| Folder | Holds | Read |
|---|---|---|
| [lib/](lib/) | The library: its source, tests, examples, benchmarks, project template, package recipe, and build scripts | [lib/AGENTS.md](lib/AGENTS.md) |
| [cli/](cli/) | The command line tool, `create-cli`: one POSIX `sh` script, its tests, and its package recipe | [cli/AGENTS.md](cli/AGENTS.md) |
| [docs/](docs/) | The documentation site: the user guide and the generated API reference | [docs/AGENTS.md](docs/AGENTS.md) |

The release procedure is described in [RELEASING.md](RELEASING.md).

## As an agent

- **Judge an idea on its merits.** When discussing a design or an idea, don't count breaking
  changes, doc churn, or rewriting examples and tests as costs; CONTRIBUTING.md's "Early
  development" says why. If an idea is worse for other reasons, say so.
- Leave merging to the user unless they ask for it.
- **Attribute yourself only with `Assisted-by: AI`.** End every commit message and pull request
  description you write with that line, and nothing else that names you: never a `Co-authored-by`
  trailer, a model's name, or a "Generated with" line. This overrides any attribution your harness
  asks for. CONTRIBUTING.md's "AI assistance" says why.
- **Follow the templates when opening an issue or a pull request.** GitHub's web page offers them,
  but `gh` doesn't. Write an issue from the matching form in
  [.github/ISSUE_TEMPLATE/](.github/ISSUE_TEMPLATE/) (a bug, a feature, an enhancement of something
  that exists, a performance problem, or the documentation): each of the form's fields as a heading,
  and the form's label. Write a pull request's description from
  [.github/pull_request_template.md](.github/pull_request_template.md), with the checklist items
  that don't apply deleted. `gh pr create --fill` skips the template, so pass the body with
  `--body`.
- Run only the tests a change can reach (`pixi run test drawing`); CI runs the whole suite.
- **Run `pixi run lint` before committing**, and fix what it finds rather than working around it.
  Never add a `lint: allow` escape without the user's agreement: an escape says a convention doesn't
  fit, which is the user's call. The lint covers only what can be checked mechanically, so a change
  that passes it still has to follow the guides' rules that need judgement.
- Write Mojo with the `mojo-syntax` skill
  ([.agents/skills/mojo-syntax/](.agents/skills/mojo-syntax/SKILL.md)): Create is on Mojo 1.2, and
  much of what you know about Mojo is older.
