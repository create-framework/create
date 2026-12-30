"""Rules for the layering (lib/ARCHITECTURE.md#layering)."""

import re

from scripts.lint.core import Failure
from scripts.lint.layering import (
    LAYERS,
    PLATFORM,
    PLATFORM_ALLOWED,
    forbidden,
    layer_of,
)
from scripts.lint.rules import rule

DOC = "lib/ARCHITECTURE.md#layering"
SOURCE = "lib/src/create/"

# `from create.x.y import …`, `import create.x.y`, `from .x import …`: the
# module named, with its leading dots for a relative import.
_IMPORT = re.compile(r"^\s*(?:from\s+(\.*[\w.]*)\s+import\b|import\s+([\w.]+))")


def owner(path: str) -> str | None:
    """The package a source file belongs to, `_platform` for app's platform
    layer, or None for the root `__init__.mojo` and files outside it."""
    if not path.startswith(SOURCE) or not path.endswith(".mojo"):
        return None
    parts = path[len(SOURCE) :].split("/")
    if len(parts) == 1:
        name = parts[0][: -len(".mojo")]
        return None if name == "__init__" else name
    if parts[0] == "app" and parts[1] == PLATFORM:
        return PLATFORM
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
    """The package an import's parts reach, `_platform` for app's platform
    layer, or None for the root."""
    if not parts:
        return None
    if parts[0] == "app" and len(parts) > 1 and parts[1] == PLATFORM:
        return PLATFORM
    return parts[0]


def imports(files):
    """Each import of one package by another in the library's source, as
    (file, line number, importer, imported). `imported` is None for an
    import of the root `create`."""
    for file in files:
        importer = owner(file.path)
        if importer is None:
            continue
        for number, line in file.code_lines():
            parts = imported(file.path, line)
            if parts is None:
                continue
            reached = target(parts)
            if reached != importer:
                yield file, number, importer, reached


def _refusal(importer: str, reached: str) -> str | None:
    """Why `importer` may not import `reached`, or None when it may."""
    if importer == PLATFORM:
        if reached in PLATFORM_ALLOWED:
            return None
        return f"{PLATFORM} imports nothing from create but " + ", ".join(
            sorted(PLATFORM_ALLOWED)
        )
    if reached == PLATFORM:
        return None if importer == "app" else f"only app imports {PLATFORM}"
    if layer_of(reached) is None:
        return (
            f"{reached} has no place in the layering: add it to "
            "scripts/lint/layering.py and lib/ARCHITECTURE.md's table"
        )
    if layer_of(reached) < layer_of(importer):
        outer = LAYERS[layer_of(reached)][0]
        own = LAYERS[layer_of(importer)][0]
        return (
            f"{reached} is in {outer}, a layer further out than {importer}'s "
            f"({own}); a package imports only its own layer and those further in"
        )
    return forbidden(importer, reached)


GPU_SHADING = SOURCE + "drawing/_gpu_shading.mojo"
_MAX_IMPORT = re.compile(r"^\s*(?:from|import)\s+max(?:\.|\s|$)")


@rule(
    "max-import",
    "Only drawing/_gpu_shading.mojo imports max, and it imports nothing from "
    "create",
    DOC,
)
def max_import(files):
    for file in files:
        if not file.under("lib/src") or file.suffix != ".mojo":
            continue
        for number, line in file.code_lines():
            if file.path != GPU_SHADING:
                if _MAX_IMPORT.match(line):
                    yield Failure(
                        file.path, number, "max-import",
                        "only drawing/_gpu_shading.mojo imports max: give it "
                        "what this needs from the GPU",
                    )
            elif imported(file.path, line) is not None:
                yield Failure(
                    file.path, number, "max-import",
                    "drawing/_gpu_shading.mojo imports nothing from create: "
                    "take what it needs as an argument or a parameter",
                )


@rule(
    "layering",
    "A package imports only its own layer and the layers further in, the "
    "imports form no cycle, and Core loads no libraries",
    DOC,
)
def layering(files):
    edges = {}
    for file in files:
        importer = owner(file.path)
        if importer is not None and importer != PLATFORM and layer_of(importer) is None:
            yield Failure(
                file.path, 1, "layering",
                f"{importer} has no place in the layering: add it to "
                "scripts/lint/layering.py and lib/ARCHITECTURE.md's table",
            )
    for file, number, importer, reached in imports(files):
        if importer != PLATFORM and layer_of(importer) is None:
            continue
        if reached is None:
            yield Failure(
                file.path, number, "layering",
                "import a name from the package that owns it, not from "
                "`create`",
            )
            continue
        refusal = _refusal(importer, reached)
        if refusal:
            yield Failure(
                file.path, number, "layering",
                f"{importer} may not import {reached}: {refusal}",
            )
            continue
        edges.setdefault((importer, reached), (file.path, number))
    for cycle in cycles(set(edges)):
        path, number = edges[(cycle[0], cycle[1])]
        yield Failure(
            path, number, "layering",
            "the imports form a cycle, " + " -> ".join(cycle)
            + ": a package in a layer may import another in it only if that "
            "one doesn't import it back",
        )


def cycles(edges: set) -> list:
    """One cycle through each group of packages that import each other, as
    the packages in order with the first repeated at the end."""
    graph = {}
    for start, end in sorted(edges):
        graph.setdefault(start, []).append(end)
        graph.setdefault(end, [])
    found = []
    for group in _strongly_connected(graph):
        if len(group) < 2:
            continue
        members = set(group)
        first = min(group)
        # Walk from the first package back to it inside the group.
        path = [first]
        seen = {first}
        def walk(node):
            for next_node in graph[node]:
                if next_node == first:
                    return True
                if next_node in members and next_node not in seen:
                    seen.add(next_node)
                    path.append(next_node)
                    if walk(next_node):
                        return True
                    path.pop()
            return False
        walk(first)
        found.append(path + [first])
    return sorted(found)


def _strongly_connected(graph: dict) -> list:
    """The groups of nodes in `graph` that each reach every other one in the
    group (Tarjan's algorithm)."""
    index = {}
    low = {}
    stack = []
    on_stack = set()
    groups = []

    def visit(node):
        index[node] = low[node] = len(index)
        stack.append(node)
        on_stack.add(node)
        for next_node in graph[node]:
            if next_node not in index:
                visit(next_node)
                low[node] = min(low[node], low[next_node])
            elif next_node in on_stack:
                low[node] = min(low[node], index[next_node])
        if low[node] == index[node]:
            group = []
            while True:
                member = stack.pop()
                on_stack.discard(member)
                group.append(member)
                if member == node:
                    break
            groups.append(group)

    for node in sorted(graph):
        if node not in index:
            visit(node)
    return groups


def table_rows(text: str) -> dict:
    """The packages lib/ARCHITECTURE.md's layering table lists in each layer,
    and the line of each row, as {layer: (packages, line)}."""
    found = {}
    names = {name for name, _ in LAYERS}
    for number, line in enumerate(text.splitlines(), 1):
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        if len(cells) < 2 or cells[0] not in names:
            continue
        found[cells[0]] = (re.findall(r"`(\w+)`", cells[1]), number)
    return found


@rule(
    "layering-doc",
    "lib/ARCHITECTURE.md's layering table lists each layer's packages as "
    "scripts/lint/layering.py does, and its import graph shows the imports "
    "the source makes",
    DOC,
)
def layering_doc(files):
    for file in files:
        if file.path != "lib/ARCHITECTURE.md":
            continue
        rows = table_rows(file.text)
        for name, packages in LAYERS:
            if name not in rows:
                yield Failure(
                    file.path, 1, "layering-doc",
                    f"the layering table has no row for the {name} layer",
                )
                continue
            listed, number = rows[name]
            if listed != packages:
                yield Failure(
                    file.path, number, "layering-doc",
                    f"the row for the {name} layer lists "
                    + (", ".join(listed) or "nothing")
                    + ", unlike scripts/lint/layering.py: "
                    + ", ".join(packages),
                )
        yield from _graph_failures(file, files)


# The graph of each package's imports leaves out the leaves and `files`,
# as the sentence above it says.
GRAPH_INTRO = "Each package's imports, as a graph"
GRAPH_LEFT_OUT = {"files", PLATFORM}
_EDGE = re.compile(r"^\s*(\w+)\s*-->\s*(\w+)\s*$")


def source_edges(files) -> set:
    """Each (importer, imported) pair of packages the source imports, as the
    graph shows them: without the leaves and the packages it leaves out."""
    return {
        (importer, reached)
        for _, _, importer, reached in imports(files)
        if reached is not None
        and not importer.startswith("_")
        and not reached.startswith("_")
        and GRAPH_LEFT_OUT.isdisjoint((importer, reached))
    }


def _graph_failures(file, files):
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
    expected = source_edges(files)
    for package, imported in sorted(expected - set(drawn)):
        yield Failure(
            file.path, opening + 1, "layering-doc",
            f"the import graph leaves out {package} --> {imported}, which "
            "the source imports",
        )
    for (package, imported), number in sorted(drawn.items()):
        if (package, imported) not in expected:
            yield Failure(
                file.path, number, "layering-doc",
                f"the import graph draws {package} --> {imported}, which "
                "the source doesn't import",
            )
