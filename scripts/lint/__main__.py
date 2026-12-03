"""Runs the lint.

    pixi run lint            -> every rule over the tree as it is on disk
    pixi run lint --staged   -> every rule over the tree as it is staged,
                                reporting only what is wrong in staged files
    pixi run lint --list     -> each rule, what it checks, and its guide section
    pixi run lint --api FILE -> the rules over the public API, read from
                                `mojo doc`'s JSON (build/docs/api.json,
                                which `pixi run docs` writes)

A failure prints as `path:line: rule: what is wrong (see guide#section)`.

A failure can be allowed on purpose with an escape comment on the failing
line or the line above it, giving the rule and the reason:

    # lint: allow <rule>: <reason>              (Mojo)
    <!-- lint: allow <rule>: <reason> -->       (Markdown)

An escape without a reason, naming no rule, or allowing nothing fails too,
so escapes can't pile up unexplained or outlive the code they excused.
"""

import argparse
import json
import os
import sys
from pathlib import Path

from scripts.lint.core import Failure, File, Rule, allows_in, git
from scripts.lint.rules import API_RULES, RULES

ROOT = Path(__file__).resolve().parents[2]
TEXT_SUFFIXES = (".mojo", ".md", ".toml", ".txt", ".py", ".sh", ".yml")


def run(files: list, rules: list, report: set | None = None) -> list:
    """The failures the rules find in `files`, less those an escape allows,
    plus the escapes that are wrong. With `report`, only the failures in
    those paths."""
    by_path = {file.path: file for file in files}
    found = [failure for rule in rules for failure in rule.check(files)]

    # Only the files a failure is in, or that are reported, are read for
    # escapes: a staged run reads each file from the index, one at a time.
    scanned = {failure.path for failure in found}
    scanned |= report if report is not None else set(by_path)
    allows = {
        path: allows_in(by_path[path]) for path in scanned if path in by_path
    }

    kept = []
    for failure in found:
        allow = next(
            (
                allow
                for allow in allows.get(failure.path, [])
                if allow.rule == failure.rule
                and allow.reason
                and allow.line in (failure.line, failure.line - 1)
            ),
            None,
        )
        if allow is None:
            kept.append(failure)
        else:
            allow.used = True

    names = {rule.name for rule in RULES + API_RULES}
    ran = {rule.name for rule in rules}
    for file_allows in allows.values():
        for allow in file_allows:
            if allow.rule not in names:
                message = f"no rule is named {allow.rule}"
            elif not allow.reason:
                message = f"say why {allow.rule} is allowed: lint: allow {allow.rule}: <reason>"
            elif allow.rule in ran and not allow.used:
                message = f"nothing here breaks {allow.rule}: remove the escape"
            else:
                continue
            kept.append(Failure(allow.path, allow.line, "lint-allow", message))

    if report is not None:
        kept = [failure for failure in kept if failure.path in report]
    return sorted(set(kept))


def tree_files() -> list:
    """Every file git tracks or would track, as it is on disk."""
    paths = git(
        "ls-files", "-z", "--cached", "--others", "--exclude-standard"
    ).split("\0")
    return [
        File(path, _read=lambda path=path: _read_disk(path))
        for path in paths
        if path and (ROOT / path).is_file()
    ]


def staged_files() -> tuple:
    """Every file in the index, read from the index, and the paths staged.
    The files are read together, by one `git cat-file`, the first time a
    rule asks for one: a process per file would cost seconds."""
    blobs = {}
    for entry in git("ls-files", "-z", "--stage").split("\0"):
        if entry:
            info, path = entry.split("\t", 1)
            blobs[path] = info.split()[1]
    texts = {}

    def read(path: str) -> str:
        if not texts:
            # Only the kinds of file a rule reads: not the fonts and images.
            text = {p: b for p, b in blobs.items() if p.endswith(TEXT_SUFFIXES)}
            texts.update(_read_blobs(text))
        return texts.get(path, "")

    files = [File(path, _read=lambda path=path: read(path)) for path in blobs]
    staged = git(
        "diff", "--cached", "--name-only", "-z", "--diff-filter=ACMR"
    ).split("\0")
    return files, {path for path in staged if path}


def _read_blobs(blobs: dict) -> dict:
    """Each path's text, from its blob in the object store."""
    import subprocess

    order = list(blobs)
    output = subprocess.run(
        ["git", "cat-file", "--batch"],
        input="".join(f"{blobs[path]}\n" for path in order).encode(),
        capture_output=True,
        check=True,
    ).stdout
    texts, offset = {}, 0
    for path in order:
        header_end = output.index(b"\n", offset)
        size = int(output[offset:header_end].split()[2])
        start = header_end + 1
        texts[path] = output[start : start + size].decode(errors="replace")
        offset = start + size + 1  # the blob is followed by a newline
    return texts


def _read_disk(path: str) -> str:
    return (ROOT / path).read_text(errors="replace")


def doc_of(rule_name: str) -> str:
    for rule in RULES + API_RULES:
        if rule.name == rule_name:
            return rule.doc
    return "scripts/lint/__main__.py"


def main() -> int:
    parser = argparse.ArgumentParser(prog="pixi run lint")
    parser.add_argument(
        "--staged", action="store_true", help="check the staged files"
    )
    parser.add_argument(
        "--list", action="store_true", help="list the rules and exit"
    )
    parser.add_argument(
        "--api",
        metavar="FILE",
        help="check the public API in mojo doc's JSON",
    )
    arguments = parser.parse_args()

    if arguments.list:
        for rule in RULES + API_RULES:
            print(f"{rule.name}\n    {rule.summary}\n    see {rule.doc}")
        return 0

    rules = RULES
    if arguments.api:
        from scripts.lint.api import Api

        files, report = tree_files(), None
        api = Api(json.loads(Path(arguments.api).read_text()), files)
        rules = [
            Rule(rule.name, rule.summary, rule.doc, lambda _, rule=rule: rule.check(api))
            for rule in API_RULES
        ]
    elif arguments.staged:
        files, report = staged_files()
        if not report:
            return 0
    else:
        files, report = tree_files(), None

    failures = run(files, rules, report)
    for failure in failures:
        print(
            f"{failure.path}:{failure.line}: {failure.rule}: "
            f"{failure.message} (see {doc_of(failure.rule)})"
        )
    if failures:
        count = len(failures)
        print(f"lint: {count} failure{'s' if count > 1 else ''}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    os.chdir(ROOT)
    sys.exit(main())
