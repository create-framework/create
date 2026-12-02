"""Rules for patterns the library's code follows (src/CONTRIBUTING.md): how
it opens shared libraries, holds the canvas and resolves file paths."""

import re

from scripts.lint.core import Failure
from scripts.lint.mojo import functions_in, is_public, is_public_file
from scripts.lint.rules import rule

SOURCE = "src/"
LIBRARY_LEAF = "src/create/_library.mojo"
GUARDS = "src/create/render/canvas.mojo"
_CANVAS_POINTER = re.compile(r"\bPointer\[\s*(?:mut\s*=\s*\w+\s*,\s*)?Canvas\b")
_PATH_PARAMETER = re.compile(r"^(?:path|[a-z]\w*_path)$")


_STRING = re.compile(r'"(?:[^"\\]|\\.)*"' + r"|'(?:[^'\\]|\\.)*'")


def _code(line: str) -> str:
    """A line without its string literals and its comment."""
    return _STRING.sub('""', line).split("#", 1)[0]


@rule(
    "load-library",
    "A binding opens its library with load_library, never with _DLHandle "
    "directly: load_library decides the file name and where to look",
    "src/CONTRIBUTING.md#shared-libraries",
)
def load_library(files):
    for file in files:
        if not file.under("src") or file.suffix != ".mojo" or file.path == LIBRARY_LEAF:
            continue
        for number, line in file.code_lines():
            if "_DLHandle(" in line and "_DLHandle(" in _code(line):
                yield Failure(
                    file.path, number, "load-library",
                    'open the library with load_library("libname", version) '
                    "from create._library",
                )


@rule(
    "canvas-pointer",
    "Only the guards in canvas.mojo hold a Pointer to the Canvas; elsewhere, "
    "use an origin-tracked reference",
    "src/CONTRIBUTING.md#mojo",
)
def canvas_pointer(files):
    for file in files:
        if not file.under("src") or file.suffix != ".mojo" or file.path == GUARDS:
            continue
        for number, line in file.code_lines():
            if "Canvas" in line and _CANVAS_POINTER.search(_code(line)):
                yield Failure(
                    file.path, number, "canvas-pointer",
                    "don't hold a Pointer to the Canvas: take it as a `mut` "
                    "argument or a `ref`",
                )


def _path_functions(files) -> tuple:
    """The public functions that take a file path, as (file, function), and
    the names of every internal function."""
    public, internal = [], set()
    for file in files:
        if not file.under("src/create") or file.suffix != ".mojo":
            continue
        for function in functions_in(file):
            if not (is_public_file(file.path) and is_public(function)):
                internal.add(function.name)
            elif any(_PATH_PARAMETER.match(p) for p in function.parameters):
                public.append((file, function))
    return public, internal


@rule(
    "path-functions",
    "A public function taking a file path is @always_inline and passes the "
    "path to _caller_relative in its own body, so it resolves against the "
    "caller's file",
    "src/CONTRIBUTING.md#file-paths",
)
def path_functions(files):
    public, _ = _path_functions(files)
    for file, function in public:
        if "@always_inline" not in function.decorators:
            yield Failure(
                file.path, function.line, "path-functions",
                f"{function.name} takes a path: make it @always_inline, so "
                "call_location sees the caller",
            )
        if "_caller_relative(" not in function.body_text:
            yield Failure(
                file.path, function.line, "path-functions",
                f"{function.name} takes a path: pass it to _caller_relative "
                "in its own body, then hand the result to a _ twin",
            )


@rule(
    "library-calls-twin",
    "Library code calls a loader's or saver's _ twin, never the public "
    "function, which would resolve the path against the library's own file",
    "src/CONTRIBUTING.md#file-paths",
)
def library_calls_twin(files):
    public, internal = _path_functions(files)
    patterns = []
    for _, function in public:
        if function.name.startswith("__"):
            continue
        if "@staticmethod" in function.decorators and function.owner:
            patterns.append((re.compile(rf"\b{function.owner}\.{function.name}\("), f"{function.owner}.{function.name}"))
        elif function.name not in internal:
            # A method is matched by its name alone, so only where no
            # internal function shares it: `_Surface.save` shares `save`.
            patterns.append((re.compile(rf"\.{function.name}\("), function.name))
    if not patterns:
        return
    # Most lines call none of them, so a line is first checked for each
    # function's `name(` as plain text, which is fast, and only a line that
    # has one is matched without its strings and comment.
    calls = tuple({name.rsplit(".", 1)[-1] + "(" for _, name in patterns})
    for file in files:
        if not file.under("src") or file.suffix != ".mojo":
            continue
        if not any(call in file.text for call in calls):
            continue
        for number, line in file.code_lines():
            if not any(call in line for call in calls):
                continue
            code = _code(line)
            for pattern, name in patterns:
                if pattern.search(code):
                    yield Failure(
                        file.path, number, "library-calls-twin",
                        f"call {name}'s _ twin with an absolute path: called "
                        "from the library, it resolves against the library's "
                        "own file",
                    )
