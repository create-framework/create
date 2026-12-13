---
name: phased-plan
description: >
  Plan a multi-part change to Create as phases, one commit each, then carry it out phase by phase
  with the user's approval. Use when the user asks for a phased plan, to break a change into phases
  or commits, or for a step-by-step or incremental approach, and when you are about to plan a
  multi-part feature, fix or refactor before writing code.
---

# Phased plan

Plan the change as a sequence of phases, each one commit, written into a Markdown file that an agent
who hasn't read this skill can pick up and carry out. Then, once the user approves it, carry it out
one phase at a time.

Favour more, smaller phases over fewer, larger ones: each is easier to review, the plan can be
corrected between them, and the history on `main` reads better. But don't split so finely that a
phase has nothing to test or review on its own: each phase costs a round of approval and a test
build. Every commit lands on `main` as it is, so each phase must leave the library building and its
tests passing.

## Input

If `$ARGUMENTS` is given, it is the task. If not, ask the user what they want to change before
anything else.

## Before planning

Read the pages AGENTS.md's tables name for the areas the change touches, and the README of each
package it touches, before writing a phase: the plan names these for the agent that carries it out.
If the scope is still unclear after that, ask the user rather than reading on at random.

## Where the plan lives

Write the plan into a dedicated plan folder, such as `~/.claude/plans/` for Claude Code, named
after the branch: `<branch>.md`. Don't write it into the repository, or under `/tmp` or any other
folder that is cleared automatically.

To ask for approval, give the user the plan's path and a short outline of its phases, one line
each, rather than the whole plan.

## The plan's shape

Write the plan shaped after [plan-template.md](plan-template.md): its sections, then a phase in the
form shown at the end for each commit.

- **Goal** says what is true once every phase is done.
- **How** holds the design decisions every phase follows, so a phase refers back to it rather than
  repeating it.
- **Working rules** say how a phase is carried out: what to read, any known local test failures and
  how to run the sketch.
- **Done** lists the phases committed so far: phase, short hash, commit summary. When the user asks
  for a commit outside the plan, record it under "Inserted along the way". The tables are what let
  the plan be picked up again by another session, or rebuilt if the file is lost.

A phase's **Goal** is one sentence, its **Changes** name concrete files, functions and tests, and
its **Gates** come from the table below. Commit messages follow CONTRIBUTING.md's "Commit
messages", and the plan its "Prose style".

## Phases that keep every commit working

Each phase must build and pass its tests on its own. Order the phases so that nothing is removed
before what replaces it is wired in:

1. Introduce the new code (such as a helper or a type) with its tests, unused or used in one place.
2. Move the callers over, one area per phase.
3. Remove what nothing uses any more.

A public API change does not need the old and new APIs side by side: there is no promise of
stability, so one phase may rename or reshape a public name and update every caller, test and
example in the same commit. Do not add shims, deprecations or compatibility layers.

A phase that adds internal code that nothing public uses yet is a `refactor`, not a `feat`.

A phase that adds or changes a public name writes its docstring in the same phase, so no commit
leaves a public name undocumented or the reference out of date.

## Gates

Pick the gates from what the phase touches; leave out what doesn't apply:

| When the phase | Gate |
|---|---|
| Changes any code | `pixi run test <targets>`: the tests the change can reach, which are its package's and those of every package that imports it (see lib/ARCHITECTURE.md's layering), with no new failures (below). Leave the rest to CI |
| Fixes a bug, with a test | The new test fails against the unfixed code (below) |
| Changes a public name, signature or behaviour | `pixi run run-examples` (builds every example, benchmark and the template, and runs each that calls `run` headless for 30 frames; a warning or a failed run fails it) |
| Adds or changes a function nothing calls yet | `pixi run precompile` (a program build only checks what it reaches) |
| Changes a public declaration or its docstring | `pixi run reference`, and the regenerated `docs/reference` is part of the commit |
| Changes the guide or other docs | `pixi run docs` builds |
| Touches the window, GL, threads, library loading or the package | Note it in the plan; ask the user once, before the pull request, to run the macOS and Linux aarch64 workflows on the branch |

**`main` passes CI, so a test failure is the phase's own**, unless it is in a test the phase can't
reach. Then run that file on `main`; if it fails there too, record it in the plan's working rules
as a known local failure and carry on. Don't run the whole suite up front to find such failures, as they should be rare.

**Each `pixi run test` call after a change to `lib/src/` precompiles the library and builds the compiled
library**, so those calls are slow; a call with `lib/src/` as it was at an earlier call copies both from
the build cache. While fixing, run only the phase's own test file (such as `pixi run test turned`).
Then run the gate once, with every target in one call, which includes that file.

**A test of a fix fails against the unfixed code.** Check it on the test's own file: `git stash push
-- src`, run the file, then `git stash pop`, and make sure `git stash list` is empty again. A test of
a new name can't build without it, so it needs no such check. `git stash` leaves untracked files in
place, so if the fix is in a new file, move it aside for the check instead.

## The sketch

Tests check what they assert, but a change should also be tested manually. So give the user a
program to try each phase with, unless an existing example can be used to test everything the plan
changes, in which case name it (`pixi run example <name>`) instead.

- **Write one small sketch for the whole plan**, a complete Create program in your own scratchpad
  or temporary folder, never in the repository or elsewhere in the user's home directory. Write it
  with the first phase that changes something the user can see. The folder may be cleared, or
  belong to an earlier session: if the sketch is gone, rebuild it from the plan's "Sketch:" lines
  before carrying on.
- **Keep it from phase to phase.** Each phase that changes something visible adds it and keeps what
  earlier phases put there, so the user tests the change step by step and sees at once if a phase
  broke an earlier one.
- **Make the behaviour quick to reach.** Put the cases side by side on one screen, and use keys to
  switch between states the user would otherwise have to set up by hand (such as a key that turns
  everything by 45°). Draw a line of text on screen saying what each key does.
- **Pick the backend in the sketch.** Read it from the command line, with
  `RunSettings.from_arguments()` and `--gpu`, only when the change concerns the GPU.
- **Run it with `pixi run example <sketch>/main.mojo`.** The task takes a path as well as a name,
  rebuilds the precompiled package and the compiled library only when the source changed, and runs
  against them. Record the command, and the sketch's keys, in the plan's working rules.

## The documentation phase

End with a phase for documentation, unless every phase already updated its own. Name each of these
it needs:

- The user guide page for the area (`docs/guide/...`): what a user sees change, with an example
  that builds. A new page also needs an entry in `nav` in `zensical.toml`.
- The package README, for how the internals work.
- AGENTS.md's tables, when the change adds something a reader would look for there.
- lib/ARCHITECTURE.md's module table, when a package gains a responsibility or a notable file.
- An example in `lib/examples/`, if the change is natural to show there.

Docstrings are not part of this phase: each phase writes its own.

## Carrying out the plan

Once the user approves the plan, create the plan's branch from an up-to-date `main` in a worktree
of its own, unless you are already on the branch the plan is meant for:
`git fetch origin && git worktree add -b <branch> ../create-<branch> origin/main`.

Then, for each phase:

1. Implement it.
2. Run its gates. Fix any new failures; a known local failure, one that also fails on `main`, is
   not this phase's to fix.
3. Check every item of the phase's goal and changes is done, and update the sketch if the phase
   changes something you can see.
4. **Stop and present a short summary:** what changed, the gates' results, what to try in the
   sketch, and the commit message.
5. Wait for explicit approval ("approve", "proceed", "lgtm" or similar).
6. Only then commit, add the phase to the Done table, and move on. The pre-commit hook wraps
   staged Markdown, checks the formatting of staged Mojo and builds a smoke test, so don't run
   those yourself. If it refuses the commit, run the command it prints (such as
   `pixi run mojo format <files>`), restage and commit again: that needs no new approval. Never
   skip the hook with `--no-verify`.

Never move on to the next phase unasked, and never commit without approval.

After the last phase, open the pull request only if the user asks.

## When a gate won't pass

If a gate can't be made to pass after reasonable effort, stop. Say what fails and why, and ask the
user whether to skip the gate, debug it together or revise the phase.

## When the plan needs to change

- **Minor** (one phase affected, a clearly better path): propose the change to the plan before
  carrying on, and edit the plan file once the user agrees.
- **Significant** (several phases affected, or a design decision): stop and ask the user before
  proposing anything.
- **A commit the user asks for outside the plan:** make it, then record it under "Inserted along
  the way".

Never depart from the approved plan without saying so.
