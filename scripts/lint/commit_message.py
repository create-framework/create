"""Checks commit messages against CONTRIBUTING.md#commit-messages:
`<type>(<scope>)!: <Summary>`, the scope one of the library's subpackages under
lib/src/create/ or a project such as `lib` or `cli`, and the summary
capitalised, without a full stop. A commit written with an AI tool's help
says so with an `Assisted-by: AI` trailer and never names a model or its maker
as a co-author (CONTRIBUTING.md#ai-assistance).

    python -m scripts.lint.commit_message FILE         -> the commit-msg hook
    python -m scripts.lint.commit_message --range A..B -> every commit in a range

A `fixup!`, `squash!`, or `amend!` commit passes the hook, since it is how a
branch is tidied, but fails a range: it must be squashed before it merges,
because each commit lands on main as it is. So does the merge commit a `git
pull` writes: main keeps a linear history, so a branch is rebased instead.
`git revert`'s own subject, `Revert "<subject>"`, passes both when the subject
it quotes does.
"""

import argparse
import re
import sys
from pathlib import Path

from scripts.lint.core import git

ROOT = Path(__file__).resolve().parents[2]
DOC = "CONTRIBUTING.md#commit-messages"
TYPES = ("feat", "fix", "perf", "refactor", "docs", "test", "build", "ci", "chore")
_SUBJECT = re.compile(r"^(?P<type>[a-z]+)(?:\((?P<scope>[^)]*)\))?(?P<bang>!)?: (?P<summary>.*)$")
_AUTOSQUASH = ("fixup! ", "squash! ", "amend! ")
_REVERT = re.compile(r'^Revert "(?P<reverted>.*)"$')
_MERGE = "Merge "
_SCISSORS = "# ------------------------ >8 ------------------------"
_CO_AUTHOR = re.compile(r"^co-authored-by:(?P<who>.*)$", re.IGNORECASE)
# What a co-author trailer written by an AI tool names: the tool, the model, or
# its maker's no-reply address.
_AI_CO_AUTHOR = re.compile(
    r"\b(?:devin|anthropic|chatgpt|openai|codex|copilot|gemini|cursor|claude|aider)\b"
    r"|<noreply@",
    re.IGNORECASE,
)
AI_DOC = "CONTRIBUTING.md#ai-assistance"


# The projects, named by their folder, which a change confined to one of
# them takes as its scope.
PROJECTS = ("lib", "cli")


def scopes() -> set:
    """The scopes a commit may name: the library's subpackages under
    lib/src/create/, and the projects."""
    packages = {
        path.name
        for path in (ROOT / "lib" / "src" / "create").iterdir()
        if path.is_dir() and not path.name.startswith(("_", "."))
    }
    return packages | set(PROJECTS)


def lines_of(message: str) -> list:
    """The message's lines as git would keep them: without comments, and
    without the diff `git commit --verbose` adds below the scissors line."""
    kept = []
    for line in message.splitlines():
        if line == _SCISSORS:
            break
        if not line.startswith("#"):
            kept.append(line.rstrip())
    return kept


def subject_of(message: str) -> str:
    """The first line that isn't a comment, as git would keep it."""
    return next((line for line in lines_of(message) if line.strip()), "")


def attribution_problems(message: str) -> list:
    """The co-author trailers in a commit's message that name an AI tool, a
    model, or its maker, as messages to print."""
    return [
        f"{line!r}: write Assisted-by: AI instead of naming an AI model as a co-author"
        for line in lines_of(message)
        if (match := _CO_AUTHOR.match(line)) and _AI_CO_AUTHOR.search(match["who"])
    ]


def problems(subject: str, scopes: set, in_hook: bool) -> list:
    """What is wrong with a commit's subject line, as messages to print.
    `in_hook` is True for a commit being made, which may still be tidied,
    and False for one in a pull request, which lands on main as it is."""
    if subject.startswith(_AUTOSQUASH):
        if in_hook:
            return []
        return ["squash this fixup into the commit it fixes before merging"]
    if subject.startswith(_MERGE):
        if in_hook:
            return []
        return ["rebase the branch onto main instead of merging main into it"]
    revert = _REVERT.match(subject)
    if revert:
        return problems(revert["reverted"], scopes, in_hook)

    match = _SUBJECT.match(subject)
    if not match:
        return [
            "write the subject as <type>(<package>): <Summary>, such as "
            "feat(geometry): Add Capsule"
        ]
    found = []
    if match["type"] not in TYPES:
        found.append(f"the type must be one of {', '.join(TYPES)}, got {match['type']}")
    scope = match["scope"]
    if scope is not None and scope not in scopes:
        found.append(
            f"the scope must be a package or a project ({', '.join(sorted(scopes))}), or "
            f"left out when the change spans several, got {scope}"
        )
    summary = match["summary"]
    if not summary or not summary[0].isupper():
        found.append("start the summary with a capital letter, in the imperative")
    if summary.endswith("."):
        found.append("end the summary without a full stop")
    return found


def main() -> int:
    parser = argparse.ArgumentParser(prog="commit_message")
    parser.add_argument("file", nargs="?", help="the message file, from the commit-msg hook")
    parser.add_argument("--range", help="check every commit in BASE..HEAD")
    arguments = parser.parse_args()
    allowed = scopes()

    if arguments.range:
        hashes = git("rev-list", "--reverse", arguments.range).split()
        messages = [(h[:8], git("log", "-1", "--format=%B", h)) for h in hashes]
        in_hook = False
    elif arguments.file:
        messages = [("", Path(arguments.file).read_text())]
        in_hook = True
    else:
        parser.error("give a message file or --range")

    failed = False
    for commit, message in messages:
        subject = subject_of(message)
        where = f"{commit} " if commit else ""
        for problem in problems(subject, allowed, in_hook):
            failed = True
            print(f"{where}{subject!r}: {problem} (see {DOC})")
        for problem in attribution_problems(message):
            failed = True
            print(f"{where}{problem} (see {AI_DOC})")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
