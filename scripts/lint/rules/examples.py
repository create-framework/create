"""Rules for the examples and the project template
(lib/examples/CONTRIBUTING.md#style): they are copied by readers, so they use
only what a program can reach, and are written as a program would be."""

import re

from scripts.lint.core import Failure
from scripts.lint.rules import rule

DOC = "lib/examples/CONTRIBUTING.md#style"
_CREATE_IMPORT = re.compile(r"^\s*(?:from\s+create\b|import\s+create\b)")
_STAR = re.compile(r"^\s*from\s+create\s+import\s+\*\s*$")
# A declared name with one leading `_`: `_ = …` discards and `__init__` is a
# dunder, so both pass.
_UNDERSCORE_NAME = re.compile(
    r"\b(?:def|var|struct|trait|comptime|alias|ref)\s+(_[A-Za-z0-9]\w*)"
)
# A string that starts at the root or the home folder and looks like a path:
# a folder after the root, or a file with an extension. A lone "/", such as a
# score's separator, isn't one.
_ABSOLUTE_PATH = re.compile(r"[\"'](?:~/|/[^\"'\s/]+(?:/|\.\w+[\"']))")


def _program_files(files):
    for file in files:
        if file.suffix == ".mojo" and (file.under("lib/examples") or file.under("lib/template")):
            yield file


def _code(line: str) -> str:
    return line.split("#", 1)[0]


@rule(
    "example-imports",
    "An example imports Create only with `from create import *`: it is "
    "copied, so it uses only what a program can reach",
    DOC,
)
def example_imports(files):
    for file in _program_files(files):
        for number, line in file.code_lines():
            if _CREATE_IMPORT.match(line) and not _STAR.match(line):
                yield Failure(
                    file.path, number, "example-imports",
                    "import Create with `from create import *`, as a program "
                    "does: a path into the package reaches what a program "
                    "can't",
                )


@rule(
    "example-names",
    "An example's names have no leading _: a program isn't a package, so "
    "the _ marks nothing",
    DOC,
)
def example_names(files):
    for file in _program_files(files):
        for number, line in file.code_lines():
            match = _UNDERSCORE_NAME.search(_code(line))
            if match:
                yield Failure(
                    file.path, number, "example-names",
                    f"name it {match.group(1).lstrip('_')}: a leading _ marks a "
                    "name as internal to a package, and an example is none",
                )


@rule(
    "example-docstring",
    "An example's main.mojo opens with a docstring saying what it shows "
    "and how to interact with it",
    DOC,
)
def example_docstring(files):
    for file in _program_files(files):
        if file.name != "main.mojo" or not file.under("lib/examples"):
            continue
        first = next((line for line in file.lines if line.strip()), "")
        if not first.lstrip().startswith('"""'):
            yield Failure(
                file.path, 1, "example-docstring",
                "open with a docstring saying what the example shows, and how "
                "to interact with it where it reacts to input",
            )


@rule(
    "example-paths",
    "An example loads its assets by a path relative to its own file, which "
    "Create resolves wherever it is run from",
    DOC,
)
def example_paths(files):
    for file in _program_files(files):
        for number, line in file.code_lines():
            if _ABSOLUTE_PATH.search(line):
                yield Failure(
                    file.path, number, "example-paths",
                    "name the file relative to this one, such as "
                    '"assets/player.png": an absolute path is only on your '
                    "machine",
                )
