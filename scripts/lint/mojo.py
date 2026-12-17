"""Just enough of a Mojo file's structure for the rules: its functions, each
with its decorators, parameters, body, and the struct it belongs to.

It reads the source line by line, as `mojo format` leaves it, rather than
parsing Mojo: a rule that needs more than this should use `mojo doc`'s JSON.
"""

import re
from dataclasses import dataclass, field

_DEF = re.compile(r"^(?P<indent>\s*)def\s+(?P<name>\w+)")
_TYPE = re.compile(r"^(?P<indent>\s*)(?:struct|trait)\s+(?P<name>\w+)")
_STRING = re.compile(r'"(?:[^"\\]|\\.)*"' + r"|'(?:[^'\\]|\\.)*'")


def code_only(line: str) -> str:
    """A line without its string literals and its comment, so that a bracket
    or a `#` inside a string doesn't count."""
    return _STRING.sub('""', line).split("#", 1)[0]


@dataclass
class Function:
    name: str
    line: int  # the `def` line, 1-based
    indent: int
    owner: str | None  # the struct or trait it is declared in, if any
    decorators: list
    signature: str  # from `def` to the colon that opens the body
    body: list = field(default_factory=list)  # (line number, text)
    _body_text: str | None = field(default=None, repr=False)

    @property
    def parameters(self) -> list:
        """The parameters' names, `self` and markers such as `*` left out."""
        signature = code_only(self.signature)
        start = signature.find("(")
        depth, end = 0, len(signature)
        for index in range(start, len(signature)):
            character = signature[index]
            if character in "([":
                depth += 1
            elif character in ")]":
                depth -= 1
                if depth == 0:
                    end = index
                    break
        names, depth, current = [], 0, ""
        for character in signature[start + 1 : end] + ",":
            if character in "([":
                depth += 1
            elif character in ")]":
                depth -= 1
            if character == "," and depth == 0:
                words = current.split(":")[0].split("=")[0].split()
                name = words[-1].lstrip("*") if words else ""
                if name and name != "self":
                    names.append(name)
                current = ""
            else:
                current += character
        return names

    @property
    def body_text(self) -> str:
        if self._body_text is None:
            self._body_text = "\n".join(text for _, text in self.body)
        return self._body_text


def is_public_file(path: str) -> bool:
    """A library source file a program can reach: under lib/src/create, with no
    `_`-prefixed folder or file on its path but `__init__.mojo`."""
    if not path.startswith("lib/src/create/") or not path.endswith(".mojo"):
        return False
    parts = path[len("lib/src/create/") :].split("/")
    return not any(
        part.startswith("_") and part != "__init__.mojo" for part in parts
    )


def is_public(function: Function) -> bool:
    """A function a program can call, in a public file: neither it nor its
    struct is `_`-prefixed (a dunder such as `__init__` is public)."""
    name = function.name
    if name.startswith("_") and not (name.startswith("__") and name.endswith("__")):
        return False
    return function.owner is None or not function.owner.startswith("_")


def _header_end(lines: list, start: int) -> int:
    """The index of the line that ends a `def` or `struct` header begun at
    `start`: where its brackets close on a line ending in a colon."""
    depth, end = 0, start
    while end < len(lines):
        line = code_only(lines[end])
        depth += line.count("(") + line.count("[")
        depth -= line.count(")") + line.count("]")
        if depth <= 0 and line.rstrip().endswith(":"):
            return end
        end += 1
    return len(lines) - 1


def functions_in(file) -> list:
    """Every function in a `File`, parsed once however many rules ask."""
    cached = getattr(file, "_functions", None)
    if cached is None:
        cached = functions(file.text)
        file._functions = cached
    return cached


def functions(text: str) -> list:
    """Every function in a Mojo file's text, methods included."""
    lines = text.splitlines()
    found = []
    owners = []  # (indent, name) of the structs and traits around a line
    in_string = False  # inside a triple-quoted string, such as a docstring
    index = 0
    while index < len(lines):
        line = lines[index]
        # A docstring's lines can start in any column, so they say nothing
        # about which struct a line is in.
        quotes = line.count('"""')
        if in_string or quotes:
            if quotes % 2:
                in_string = not in_string
            index += 1
            continue
        if line.strip():
            indent = len(line) - len(line.lstrip())
            owners = [(i, n) for i, n in owners if i < indent]
        declared = _TYPE.match(line)
        if declared:
            owners.append((len(declared["indent"]), declared["name"]))
            # A header split over lines ends in a `):` in column 0, which
            # mustn't close the struct it opens.
            index = _header_end(lines, index) + 1
            continue
        match = _DEF.match(line)
        if not match:
            index += 1
            continue

        indent = len(match["indent"])
        decorators = []
        above = index - 1
        while above >= 0 and lines[above].strip().startswith("@"):
            decorators.insert(0, lines[above].strip())
            above -= 1

        end = _header_end(lines, index)
        signature = " ".join(line.strip() for line in lines[index : end + 1])

        body = []
        after = end + 1
        while after < len(lines):
            text_line = lines[after]
            if text_line.strip() and len(text_line) - len(text_line.lstrip()) <= indent:
                break
            body.append((after + 1, text_line))
            after += 1
        while body and not body[-1][1].strip():
            body.pop()

        owner = owners[-1][1] if owners else None
        found.append(
            Function(match["name"], index + 1, indent, owner, decorators, signature.strip(), body)
        )
        index = end + 1
    return found
