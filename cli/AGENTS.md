# AGENTS.md: the command line tool

The command line tool, `create-cli`. What applies to the whole repository is in the root
[AGENTS.md](../AGENTS.md) and [CONTRIBUTING.md](../CONTRIBUTING.md).

## Read always

These apply to every task in the command line tool and are imported below:

- [README.md](README.md): what each command does for its user, which every change must keep.
- [CONTRIBUTING.md](CONTRIBUTING.md): what the tool values, a first change, how the code is
  organised, building and testing, and the code conventions and output style.

@README.md

@CONTRIBUTING.md

## Read when relevant

- [RELEASING.md](../RELEASING.md), only when asked to cut a release.
- [The project template](../lib/examples/CONTRIBUTING.md#the-project-template), when changing what
  `create new` makes: the template is the library's, in `lib/template/`.

## As an agent

- Run `pixi run cli-lint` and `pixi run cli-test` for every change; add `pixi run cli-e2e` (network,
  minutes) only when the change reaches the real pixi or Create, such as `create new`.
- Write POSIX `sh`, and check it with `shellcheck` rather than trusting what bash accepts.
