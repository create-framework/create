"""The public API as `mojo doc` describes it, for the rules that need types
and signatures rather than lines of source.

`mojo doc` writes a JSON file, which `pixi run docs` keeps as
build/docs/api.json. Only the names a package's __init__.mojo exports are
public; each is found again in the source, so a failure names a line, and an
escape comment there allows it.
"""

import re
from dataclasses import dataclass

from scripts.lint.mojo import functions_in

SOURCE = "lib/src/create"


@dataclass
class Struct:
    package: str
    path: str  # the source file it is declared in
    decl: dict  # as `mojo doc` gives it

    @property
    def name(self) -> str:
        return self.decl["name"]

    @property
    def source_name(self) -> str:
        """Its name in the source, `PointOf` for `Point`: scripts/docs.py
        documents a type generic over its precision under the names a
        program writes."""
        return self.decl.get("sourceName", self.name)

    @property
    def traits(self) -> set:
        return {trait["name"] for trait in self.decl.get("parentTraits", [])}


@dataclass
class Overload:
    """One overload of a public function or method."""

    path: str
    owner: Struct | None  # the struct it is a method of, if any
    name: str
    decl: dict  # the overload, as `mojo doc` gives it
    siblings: list  # every overload of the same name, this one included

    @property
    def qualified(self) -> str:
        return f"{self.owner.name}.{self.name}" if self.owner else self.name

    @property
    def arguments(self) -> list:
        """The arguments, `self` left out."""
        return [arg for arg in self.decl["args"] if arg["name"] != "self"]

    @property
    def self_convention(self) -> str | None:
        found = [arg for arg in self.decl["args"] if arg["name"] == "self"]
        return found[0]["convention"] if found else None


class Api:
    def __init__(self, document: dict, files: list):
        self.files = {file.path: file for file in files}
        self.structs: list = []
        self.overloads: list = []
        for package in document["decl"]["packages"]:
            init = self.files.get(f"{SOURCE}/{package['name']}/__init__.mojo")
            exported = public_names(init.text) if init else set()
            for module in package["modules"]:
                path = f"{SOURCE}/{package['name']}/{module['name']}.mojo"
                for decl in module.get("structs", []):
                    if decl["name"] not in exported:
                        continue
                    struct = Struct(package["name"], path, decl)
                    self.structs.append(struct)
                    for function in decl.get("functions", []):
                        self._add(path, struct, function)
                for function in module.get("functions", []):
                    if function["name"] in exported:
                        self._add(path, None, function)

    def _add(self, path: str, owner, function: dict):
        siblings = function["overloads"]
        for overload in siblings:
            self.overloads.append(
                Overload(path, owner, function["name"], overload, siblings)
            )

    def methods(self):
        """Every public overload, `_` names and dunders but `__init__`
        left out."""
        for overload in self.overloads:
            if overload.name == "__init__" or not overload.name.startswith("_"):
                yield overload

    # Lines -------------------------------------------------------------------

    def struct_line(self, struct: Struct) -> int:
        file = self.files.get(struct.path)
        if file is None:
            return 1
        pattern = re.compile(rf"^(?:struct|comptime)\s+{re.escape(struct.source_name)}\b")
        for number, line in enumerate(file.lines, 1):
            if pattern.match(line):
                return number
        return 1

    def field_line(self, struct: Struct, field: str) -> int:
        file = self.files.get(struct.path)
        start = self.struct_line(struct)
        if file is None:
            return start
        pattern = re.compile(rf"^\s+var\s+{re.escape(field)}\s*:")
        for number, line in enumerate(file.lines[start:], start + 1):
            if pattern.match(line):
                return number
        return start

    def line(self, overload: Overload) -> int:
        """The line of the overload's `def`: the one with its name, owner,
        and arguments, or failing that the first with its name and owner."""
        file = self.files.get(overload.path)
        if file is None:
            return 1
        owner = overload.owner.source_name if overload.owner else None
        candidates = [
            function
            for function in functions_in(file)
            if function.name == overload.name and function.owner == owner
        ]
        names = [arg["name"] for arg in overload.arguments]
        for function in candidates:
            if function.parameters == names:
                return function.line
        return candidates[0].line if candidates else self.struct_line_of(overload)

    def struct_line_of(self, overload: Overload) -> int:
        return self.struct_line(overload.owner) if overload.owner else 1


def public_names(init: str) -> set:
    """The names an __init__.mojo imports from its own modules."""
    names = set()
    for module, listed in re.findall(
        r"^from\s+([.\w]+)\s+import\s+(\([^)]*\)|[^\n]+)", init, re.M
    ):
        if module.startswith("."):
            for name in re.split(r"[,\s]+", re.sub(r"#.*", "", listed.strip("()"))):
                if name and name != "as":
                    names.add(name)
    return names
