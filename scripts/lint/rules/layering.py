"""Rules for the layering (lib/ARCHITECTURE.md#layering)."""

import re

from scripts.lint.core import Failure
from scripts.lint.layering import ALLOWED, LAYERS, WINDOW, WINDOW_ALLOWED
from scripts.lint.rules import rule

DOC = "lib/ARCHITECTURE.md#layering"
SOURCE = "lib/src/create/"

# `from create.x.y import …`, `import create.x.y`, `from .x import …`: the
# module named, with its leading dots for a relative import.
_IMPORT = re.compile(r"^\s*(?:from\s+(\.*[\w.]*)\s+import\b|import\s+([\w.]+))")


def owner(path: str) -> str | None:
    """The package a source file belongs to, `_window` for app's platform
    layer, or None for the root `__init__.mojo` and files outside it."""
    if not path.startswith(SOURCE) or not path.endswith(".mojo"):
        return None
    parts = path[len(SOURCE) :].split("/")
    if len(parts) == 1:
        name = parts[0][: -len(".mojo")]
        return None if name == "__init__" else name
    if parts[0] == "app" and parts[1] == WINDOW:
        return WINDOW
    return parts[0]


def imported(path: str, line: str) -> list | None:
    """The module a line imports, as its parts under `create`, or None when
    the line imports nothing from Create."""
    match = _IMPORT.match(line)
    if not match:
        return None
    module = match.group(1) or match.group(2)
    if module.startswith("."):
        dots = len(module) - len(module.lstrip("."))
        # A relative import counts up from the file's own package.
        here = path[len(SOURCE) :].split("/")[:-1]
        if dots - 1 > len(here):
            return None
        base = here[: len(here) - (dots - 1)]
        rest = [part for part in module.lstrip(".").split(".") if part]
        return base + rest
    parts = module.split(".")
    if parts[0] != "create":
        return None
    return parts[1:]


def target(parts: list) -> str | None:
    """The package an import's parts reach, `_window` for app's platform
    layer, or None for the root."""
    if not parts:
        return None
    if parts[0] == "app" and len(parts) > 1 and parts[1] == WINDOW:
        return WINDOW
    return parts[0]


@rule(
    "layering",
    "A package imports only the packages its layer may: each layer imports "
    "only from the layers further in and from the leaves",
    DOC,
)
def layering(files):
    for file in files:
        importer = owner(file.path)
        if importer is None:
            continue
        if importer != WINDOW and importer not in ALLOWED:
            yield Failure(
                file.path, 1, "layering",
                f"{importer} has no place in the layering: add it to "
                "scripts/lint/layering.py and lib/ARCHITECTURE.md's table",
            )
            continue
        for number, line in file.code_lines():
            parts = imported(file.path, line)
            if parts is None:
                continue
            reached = target(parts)
            if reached is None:
                yield Failure(
                    file.path, number, "layering",
                    "import a name from the package that owns it, not from "
                    "`create`",
                )
                continue
            if reached == importer:
                continue
            if importer == WINDOW:
                allowed = WINDOW_ALLOWED
            elif reached == WINDOW:
                allowed = {WINDOW} if importer == "app" else set()
            else:
                allowed = ALLOWED[importer]
            if reached not in allowed:
                may = ", ".join(sorted(allowed)) or "nothing from create"
                yield Failure(
                    file.path, number, "layering",
                    f"{importer} may not import {reached}; it may import: {may}",
                )


def table_imports(text: str) -> dict:
    """What lib/ARCHITECTURE.md's layering table says each package imports, and
    the line of each row, as {package: (imports, line)}."""
    found = {}
    rows = {name for name, _ in LAYERS}
    for number, line in enumerate(text.splitlines(), 1):
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        if len(cells) != 3 or cells[0] not in rows:
            continue
        packages = re.findall(r"`([\w]+)`", cells[1])
        imports = cells[2]
        if cells[0] == "Leaves":
            for package in packages:
                found[package] = (set(), number)
        elif len(packages) == 1:
            found[packages[0]] = (set(re.findall(r"`([\w]+)`", imports)), number)
        else:
            for clause in imports.split(";"):
                names, _, listed = clause.partition(":")
                for package in re.findall(r"`([\w]+)`", names):
                    found[package] = (set(re.findall(r"`([\w]+)`", listed)), number)
    return found


@rule(
    "layering-doc",
    "lib/ARCHITECTURE.md's layering table and import graph show what each "
    "package may import, as scripts/lint/layering.py does",
    DOC,
)
def layering_doc(files):
    for file in files:
        if file.path != "lib/ARCHITECTURE.md":
            continue
        table = table_imports(file.text)
        for package, allowed in ALLOWED.items():
            if package not in table:
                yield Failure(
                    file.path, 1, "layering-doc",
                    f"the layering table has no row for {package}",
                )
                continue
            listed, number = table[package]
            if listed != allowed:
                missing = ", ".join(sorted(allowed - listed))
                extra = ", ".join(sorted(listed - allowed))
                said = "; ".join(
                    part
                    for part in (
                        missing and f"leaves out {missing}",
                        extra and f"lists {extra}, which it may not import",
                    )
                    if part
                )
                yield Failure(
                    file.path, number, "layering-doc",
                    f"the row for {package} {said}, unlike scripts/lint/layering.py",
                )

    for file in files:
        if file.path == "lib/ARCHITECTURE.md":
            yield from _graph_failures(file)


# The graph of each package's imports leaves out the leaves, `data` and
# `files`, as the sentence above it says.
GRAPH_INTRO = "Each package's imports, as a graph"
GRAPH_LEFT_OUT = {"data", "files"}
_EDGE = re.compile(r"^\s*(\w+)\s*-->\s*(\w+)\s*$")


def _graph_failures(file):
    lines = file.lines
    start = next(
        (number for number, line in enumerate(lines) if GRAPH_INTRO in line), None
    )
    if start is None:
        yield Failure(
            file.path, 1, "layering-doc",
            f'no graph of the imports: it follows "{GRAPH_INTRO}"',
        )
        return
    opening = next(
        (n for n in range(start, len(lines)) if lines[n].strip() == "```mermaid"),
        None,
    )
    if opening is None:
        yield Failure(
            file.path, start + 1, "layering-doc",
            "no mermaid block follows the graph's sentence",
        )
        return
    drawn = {}
    for number in range(opening + 1, len(lines)):
        if lines[number].strip() == "```":
            break
        match = _EDGE.match(lines[number])
        if match:
            drawn[match.groups()] = number + 1
    expected = {
        (package, imported)
        for package, allowed in ALLOWED.items()
        for imported in allowed
        if not package.startswith("_")
        and not imported.startswith("_")
        and GRAPH_LEFT_OUT.isdisjoint((package, imported))
    }
    for package, imported in sorted(expected - set(drawn)):
        yield Failure(
            file.path, opening + 1, "layering-doc",
            f"the import graph leaves out {package} --> {imported}, which "
            "scripts/lint/layering.py allows",
        )
    for (package, imported), number in sorted(drawn.items()):
        if (package, imported) not in expected:
            yield Failure(
                file.path, number, "layering-doc",
                f"the import graph draws {package} --> {imported}, which "
                "scripts/lint/layering.py doesn't allow",
            )
