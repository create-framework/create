"""Rules for the public surface (lib/ARCHITECTURE.md#imports-and-public-surface)."""

import re

from scripts.lint.core import Failure
from scripts.lint.rules import rule

DOC = "lib/ARCHITECTURE.md#imports-and-public-surface"
ROOT_INIT = "lib/src/create/__init__.mojo"
_PACKAGE_INIT = re.compile(r"^lib/src/create/([a-z]\w*)/__init__\.mojo$")
_STAR = re.compile(r"^from create\.(\w+) import \*$")
# The standard library modules a package may re-export from, by package.
STD_REEXPORTS = {"math": {"std.math"}}


def packages(files) -> dict:
    """The subpackages, by name, each with its `__init__.mojo`."""
    found = {}
    for file in files:
        match = _PACKAGE_INIT.match(file.path)
        if match:
            found[match.group(1)] = file
    return found


@rule(
    "root-init",
    "The root __init__.mojo has no names of its own: it star-imports each "
    "subpackage, once",
    DOC,
)
def root_init(files):
    init = next((file for file in files if file.path == ROOT_INIT), None)
    if init is None:
        return
    starred = {}
    for number, line in init.code_lines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        match = _STAR.match(line)
        if not match:
            yield Failure(
                ROOT_INIT, number, "root-init",
                "the root only star-imports the subpackages: add a name to "
                "the package that owns it",
            )
        elif match.group(1) in starred:
            yield Failure(
                ROOT_INIT, number, "root-init",
                f"create.{match.group(1)} is already imported on line "
                f"{starred[match.group(1)]}",
            )
        else:
            starred[match.group(1)] = number
    for name in sorted(set(packages(files)) - set(starred)):
        yield Failure(
            ROOT_INIT, 1, "root-init",
            f"add `from create.{name} import *`: a program reaches a "
            "subpackage only through the root",
        )
    for name, number in starred.items():
        if name not in packages(files):
            yield Failure(
                ROOT_INIT, number, "root-init", f"there is no subpackage {name}"
            )


def imports(init) -> list:
    """Each import of an __init__.mojo as (line, module, [names]); a name
    imported `as` another is given by its original name."""
    found = []
    lines = list(init.code_lines())
    index = 0
    while index < len(lines):
        number, line = lines[index]
        match = re.match(r"^\s*from\s+(\S+)\s+import\s+(.*)$", line)
        if match is None:
            if re.match(r"^\s*import\s", line):
                found.append((number, line.split()[1], []))
            index += 1
            continue
        module, names = match.group(1), match.group(2)
        if names.strip().startswith("("):
            while ")" not in names and index + 1 < len(lines):
                index += 1
                names += " " + lines[index][1]
        names = re.sub(r"#[^\n]*", "", names).strip().strip("()")
        listed = [item.split()[0] for item in names.split(",") if item.strip()]
        found.append((number, module, listed))
        index += 1
    return found


def defines(text: str, name: str) -> bool:
    """Whether a module declares `name` at its top level."""
    return re.search(
        rf"^(?:struct|trait|def|fn|comptime|alias|var)\s+{re.escape(name)}\b",
        text,
        re.M,
    ) is not None


@rule(
    "own-exports",
    "A subpackage's __init__.mojo exports only names its own modules "
    "declare, never another package's",
    DOC,
)
def own_exports(files):
    by_path = {file.path: file for file in files}
    for package, init in packages(files).items():
        folder = f"lib/src/create/{package}"
        for number, module, names in imports(init):
            if module in STD_REEXPORTS.get(package, set()):
                continue
            if not re.fullmatch(r"\.\w+", module):
                yield Failure(
                    init.path, number, "own-exports",
                    f"export only from the package's own modules (`from "
                    f".module import Name`), not from {module}",
                )
                continue
            name = module[1:]
            source = by_path.get(f"{folder}/{name}.mojo") or by_path.get(
                f"{folder}/{name}/__init__.mojo"
            )
            if source is None:
                continue  # the compiler reports a missing module
            for exported in names:
                if not defines(source.text, exported):
                    yield Failure(
                        init.path, number, "own-exports",
                        f"{exported} is not declared in {source.path}: export "
                        "a name from the package that declares it",
                    )
