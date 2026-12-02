"""Rules tying the library to its tests (tests/README.md)."""

import re
from pathlib import Path

from scripts.lint.core import Failure
from scripts.lint.mojo import functions_in
from scripts.lint.rules import rule
from scripts.lint.rules.failures import _arguments, _is_diagnostic, _literals, _split

ALLOWLIST = "scripts/lint/stop_coverage_allowlist.txt"
_ROOT = Path(__file__).resolve().parents[3]
_SUBJECT = re.compile(r"^(?:[A-Z]\w*(?:\.\w+)?|[a-z_]\w*)$")


def _calls(text: str, name: str):
    """Each call of `name(` in `text`, a method call included, as (its
    offset in `text`, its arguments split at top-level commas)."""
    for match in re.finditer(rf"(?<!\w){re.escape(name)}\(", text):
        yield match.start(), _split(_arguments(text, match.end() - 1))


def _argument(arguments: list, index: int, name: str) -> str | None:
    """The argument for parameter `name`, at `index` when positional."""
    for argument in arguments:
        keyword, equals, value = argument.partition("=")
        if equals and keyword.strip() == name and not value.startswith("="):
            return value.strip()
    positional = [a for a in arguments if not re.match(r"^\w+\s*=[^=]", a)]
    return positional[index].strip() if index < len(positional) else None


def _resolve(argument: str, function) -> str | None:
    """The string an argument names: a literal, or a local constant or
    variable set to one in the function's body."""
    if argument[:1] in "\"'":
        literals = _literals(argument)
        return literals[0] if literals else None
    if re.fullmatch(r"\w+", argument):
        match = re.search(
            rf"^\s*(?:comptime|var|alias)\s+{argument}\s*(?::[^=]+)?=\s*(\"[^\"]*\"|'[^']*')",
            function.body_text,
            re.M,
        )
        if match:
            return _literals(match.group(1))[0]
    return None


def stop_subjects(files) -> dict:
    """Every subject the library stops the program with, and the file and
    line it is named on. A helper that passes a `subject` parameter on to `_stop`, such
    as `_check_fps(subject, fps, at)`, is followed to its callers."""
    library = [
        file for file in files
        if file.under("src/create") and file.suffix == ".mojo" and not _is_diagnostic(file.path)
    ]
    subjects, helpers = {}, {}  # helpers: name -> (parameter index, parameter name)

    def collect(file, function, callee: str, index: int, parameter: str) -> bool:
        """Records the subjects `function` passes to `callee`; True when it
        passes its own parameter on, making it a helper too."""
        passes_on = False
        body = function.body_text
        for offset, arguments in _calls(body, callee):
            argument = _argument(arguments, index, parameter)
            if argument is None:
                continue
            subject = _resolve(argument, function)
            if subject is not None:
                line = function.body[body.count("\n", 0, offset)][0]
                subjects.setdefault(subject, (file.path, line))
            elif argument in function.parameters and function.name not in helpers:
                helpers[function.name] = (function.parameters.index(argument), argument)
                passes_on = True
        return passes_on

    for file in library:
        for function in functions_in(file):
            collect(file, function, "_stop", 0, "subject")
    changed = True
    while changed:
        changed = False
        for file in library:
            for function in functions_in(file):
                for helper, (index, parameter) in list(helpers.items()):
                    if function.name != helper and collect(file, function, helper, index, parameter):
                        changed = True
    return subjects


def tested_subjects(files) -> set:
    """The subjects the stop tests expect: the text before the first colon
    of each `assert_stops` case's expected message."""
    found = set()
    for file in files:
        if not file.under("tests") or file.suffix != ".mojo":
            continue
        if "assert_stops(" not in file.text:
            continue
        for _, arguments in _calls(file.text, "assert_stops"):
            if len(arguments) >= 3:
                expected = "".join(_literals(arguments[2]))
                found.add(expected.split(":", 1)[0])
    return found


def allowlist(files) -> dict:
    """The subjects allowed to have no test yet, each with its line in the
    allowlist."""
    listed = {}
    for file in files:
        if file.path == ALLOWLIST:
            for number, line in enumerate(file.lines, 1):
                line = line.split("#", 1)[0].strip()
                if line:
                    listed[line] = number
    return listed


@rule(
    "stop-coverage",
    "Every subject the library stops the program with has an assert_stops "
    "case in the tests",
    "tests/README.md",
)
def stop_coverage(files):
    subjects = stop_subjects(files)
    if not subjects:
        return
    tested = tested_subjects(files)
    listed = allowlist(files)
    for subject, (path, line) in sorted(subjects.items()):
        if subject in tested or subject in listed:
            continue
        yield Failure(
            path, line, "stop-coverage",
            f"{subject} stops the program, but no assert_stops case expects "
            f"it: add a case to the package's stops_<package>.mojo",
        )
    for subject, number in sorted(listed.items()):
        if subject in tested:
            yield Failure(
                ALLOWLIST, number, "stop-coverage",
                f"{subject} has an assert_stops case now: remove it from the "
                "allowlist",
            )
        elif subject not in subjects:
            yield Failure(
                ALLOWLIST, number, "stop-coverage",
                f"{subject} no longer stops the program: remove it from the "
                "allowlist",
            )
