"""What a rule works with: the files to check, the failures it reports, and
the escape comments that allow a failure on purpose."""

import re
import subprocess
from dataclasses import dataclass, field
from pathlib import PurePosixPath
from typing import Callable, Iterable, Optional


@dataclass
class File:
    """A file in the tree, by its path from the repository's root. Its text
    is read when a rule first asks for it, from the worktree or, for a
    staged run, from the index."""

    path: str
    _read: Callable[[], str] = field(repr=False, default=lambda: "")
    _text: Optional[str] = field(repr=False, default=None)

    @property
    def text(self) -> str:
        if self._text is None:
            self._text = self._read()
        return self._text

    @property
    def lines(self) -> list:
        return self.text.splitlines()

    @property
    def name(self) -> str:
        return PurePosixPath(self.path).name

    @property
    def suffix(self) -> str:
        return PurePosixPath(self.path).suffix

    def under(self, folder: str) -> bool:
        return self.path.startswith(folder.rstrip("/") + "/")

    def code_lines(self):
        """Each line of a Mojo file that is code, as (number, line): lines
        inside a triple-quoted string, such as a docstring, are left out."""
        inside = False
        for number, line in enumerate(self.lines, 1):
            quotes = line.count('"""')
            if inside or quotes:
                if quotes % 2:
                    inside = not inside
                continue
            yield number, line


def file_from_text(path: str, text: str) -> File:
    """A file with the text given, for the self-tests."""
    return File(path, _text=text)


@dataclass(frozen=True, order=True)
class Failure:
    """One broken convention: where, which rule, and what is wrong. `line` is
    1-based; a failure about the whole file is on line 1."""

    path: str
    line: int
    rule: str
    message: str


@dataclass(frozen=True)
class Rule:
    """A convention and the check that enforces it. `doc` is the section of
    the guide that states the convention, as a path and an anchor."""

    name: str
    summary: str
    doc: str
    check: Callable[[list], Iterable[Failure]]


# `# lint: allow <rule>: <reason>` in Mojo, `<!-- lint: allow <rule>: <reason>
# -->` in Markdown, on the failing line or the line above it.
_MOJO_ALLOW = re.compile(r"#\s*lint:\s*allow\s+([a-z0-9-]+)\s*(?::\s*(.*?))?\s*$")
_MARKDOWN_ALLOW = re.compile(
    r"^\s*<!--\s*lint:\s*allow\s+([a-z0-9-]+)\s*(?::\s*(.*?))?\s*-->\s*$"
)


@dataclass
class Allow:
    path: str
    line: int
    rule: str
    reason: str
    used: bool = False


def allows_in(file: File) -> list:
    """The escape comments in a Mojo or Markdown file."""
    if file.suffix == ".mojo":
        pattern = _MOJO_ALLOW
    elif file.suffix == ".md":
        pattern = _MARKDOWN_ALLOW
    else:
        return []
    found = []
    for number, line in enumerate(file.lines, 1):
        match = pattern.search(line)
        if match:
            found.append(
                Allow(file.path, number, match.group(1), match.group(2) or "")
            )
    return found


def git(*args: str) -> str:
    return subprocess.run(
        ["git", *args], check=True, capture_output=True, text=True
    ).stdout
