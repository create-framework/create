# Plan: <what the change does>

Branch: `<branch>`, from `main`.

## Goal

<A paragraph: what is true once every phase is done.>

## How (applies to every phase)

<The design decisions every phase follows: the helpers it introduces and where they live, the
pattern each part of the code adopts, the exceptions to it, and anything the user has decided.
A phase refers back here rather than repeating it.>

## Working rules

- Once per session, before the first phase you carry out, read <the guide pages and package
  READMEs this change needs>.
- Known local failures: <none | these tests, which fail on `main` too>. Each phase's gate is no
  new failures besides these.
- While fixing, run only the phase's own test file; run the gate once, all targets in one call.
- A test of a fix fails against the unfixed code: on its own file, `git stash push -- src`, run
  it, `git stash pop`, and check `git stash list` is empty.
- Each phase: implement, run its gates, check its changes are done, then stop with a short summary
  and the commit message. Commit only after explicit approval. Never move on to the next phase
  unasked.
- The sketch (`<path>`) shows every visible change so far; keep it updated, and rebuild it from
  the phases' "Sketch:" lines if it is gone. Run it with `pixi run example <path>/main.mojo`.
  Keys: <such as: R turns 45°, Shift+R back>.
- <Phases that need the macOS and Linux aarch64 workflows before the pull request, if any.>

---

## Done

| Phase | Commit | What |
|---|---|---|

Inserted along the way, outside the plan:

| Commit | What |
|---|---|

---

## To do

<The phases, each in this form:>

### Phase N — <short title>

**Goal:** <One sentence: what this phase makes true.>

**Changes:**
- <Concrete changes: files, functions, types, with what each one does, docstrings included.>
- Tests: <what each new test checks, and in which `lib/tests/<package>/test_*.mojo` file.>
- Sketch: <what it gains, to try this phase's change by hand; leave out if nothing visible
  changes.>

**Gates:** <the commands, from the skill's gates table>.

**Commit message:** `<type>(<package>): <Summary>`
