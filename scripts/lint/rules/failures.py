"""Rules for how a call fails (lib/src/CONTRIBUTING.md#failures-and-error-messages):
how a public function stops the program, and how a message is worded.

Only messages written as string literals are checked; a message built from
another error, `raise Error("Image.load: ", e)`, is checked by its literal
parts. The runtime diagnostics in `DIAGNOSTICS` are left out: they keep the
operation, driver error or shader log the guide asks of them, and the GIF
writer raises after `start_recording` has returned, so it names the call
itself.
"""

import re

from scripts.lint.core import Failure
from scripts.lint.mojo import functions_in, is_public, is_public_file
from scripts.lint.rules import rule

DOC = "lib/src/CONTRIBUTING.md#writing-the-message"
DIAGNOSTICS = (
    "lib/src/create/app/_platform/",  # SDL
    "lib/src/create/drawing/_gl.mojo",  # OpenGL
    "lib/src/create/drawing/_gl_backend.mojo",
    "lib/src/create/drawing/_gpu.mojo",  # SDL's GPU API
    "lib/src/create/drawing/_gpu_renderer.mojo",
    "lib/src/create/drawing/_gif.mojo",  # raises while recording, after the call
    "lib/src/create/_native.mojo",  # the compiled library, naming Create
    "lib/src/create/app/_driver.mojo",
)
# `Type.method: `, `Type: `, or `function: ` at the start of a message.
_SUBJECT = re.compile(r"^(?:[A-Z]\w*(?:\.\w+)?|[a-z_]\w*): ")
_SUBJECT_ARGUMENT = re.compile(r"^(?:[A-Z]\w*(?:\.\w+)?|[a-z_]\w*)$")
_LITERAL = re.compile(r'"((?:[^"\\]|\\.)*)"' + r"|'((?:[^'\\]|\\.)*)'")
_VAGUE = re.compile(r"\b(?:positive|non-negative|nonnegative)\b")


def _literals(text: str) -> list:
    """The string literals in a piece of code, in order, either quote."""
    return [double or single for double, single in _LITERAL.findall(text)]


def _is_diagnostic(path: str) -> bool:
    return any(
        path.startswith(entry) if entry.endswith("/") else path == entry
        for entry in DIAGNOSTICS
    )


def _arguments(text: str, open_bracket: int) -> str:
    """The text between a call's brackets, from the index of its `(`."""
    depth = 0
    for index in range(open_bracket, len(text)):
        if text[index] == "(":
            depth += 1
        elif text[index] == ")":
            depth -= 1
            if depth == 0:
                return text[open_bracket + 1 : index]
    return text[open_bracket + 1 :]


def _split(arguments: str) -> list:
    """A call's arguments, split at their top-level commas."""
    parts, depth, current, quote = [], 0, "", None
    for index, character in enumerate(arguments):
        escaped = index > 0 and arguments[index - 1] == "\\"
        if character in "\"'" and not escaped:
            if quote is None:
                quote = character
            elif quote == character:
                quote = None
        if quote is None:
            if character in "([":
                depth += 1
            elif character in ")]":
                depth -= 1
            elif character == "," and depth == 0:
                parts.append(current.strip())
                current = ""
                continue
        current += character
    parts.append(current.strip())
    return parts


def _calls(file, name: str):
    """Each call of `name(` in a file's functions, as (function, line,
    arguments), the arguments as written."""
    pattern = re.compile(rf"(?<![\w.]){re.escape(name)}\(")
    if name + "(" not in file.text:
        return
    for function in functions_in(file):
        body = function.body_text
        if name + "(" not in body:
            continue
        for match in pattern.finditer(body):
            line = function.body[body.count("\n", 0, match.start())][0]
            yield function, line, _arguments(body, match.end() - 1)


def _wording(literals: list) -> str | None:
    """What is wrong with a message's wording, given its literal parts with
    any subject removed, or None."""
    text = "".join(literals)
    first = literals[0].lstrip() if literals else ""
    if first[:1].isupper():
        return "start the message in lower case: it follows the subject's colon"
    if _VAGUE.search(text):
        return (
            "say `more than 0` or `0 or more` rather than positive or "
            "non-negative, so the reader knows whether 0 is allowed"
        )
    if text.rstrip().endswith("."):
        return "end the message without a full stop"
    return None


def _library_files(files):
    for file in files:
        if file.under("lib/src/create") and file.suffix == ".mojo" and not _is_diagnostic(file.path):
            yield file


@rule(
    "stop-call",
    "A public function that stops the program is @always_inline and passes "
    "call_location(), so the stop names the program's line",
    "lib/src/CONTRIBUTING.md#stopping-the-program",
)
def stop_call(files):
    for file in _library_files(files):
        if not is_public_file(file.path):
            continue
        reported = set()
        for function, line, arguments in _calls(file, "_stop"):
            if not is_public(function):
                continue
            if "@always_inline" not in function.decorators and function.line not in reported:
                reported.add(function.line)
                yield Failure(
                    file.path, function.line, "stop-call",
                    f"{function.name} stops the program: make it "
                    "@always_inline, so call_location() is the caller's line",
                )
            if "call_location()" not in arguments:
                yield Failure(
                    file.path, line, "stop-call",
                    "pass call_location() as the stop's location, so it "
                    "names the program's line",
                )


@rule(
    "stop-subject",
    "A stop's subject is the public call, as the API reference names it: "
    "Type.method, Type or function",
    DOC,
)
def stop_subject(files):
    for file in _library_files(files):
        for _, line, arguments in _calls(file, "_stop"):
            subject = _split(arguments)[0]
            match = _LITERAL.fullmatch(subject)
            if match and not _SUBJECT_ARGUMENT.match(match.group(1) or match.group(2)):
                yield Failure(
                    file.path, line, "stop-subject",
                    f"name the subject as the API reference does, such as "
                    f'"Image.resize", "StrokeDash" or "lerp", got {subject}',
                )


@rule(
    "message-wording",
    "A message says what is wrong in lower case, with the guide's phrases "
    "and without a full stop",
    DOC,
)
def message_wording(files):
    for file in _library_files(files):
        for _, line, arguments in _calls(file, "_stop"):
            parts = _split(arguments)
            if len(parts) > 1:
                problem = _wording(_literals(parts[1]))
                if problem:
                    yield Failure(file.path, line, "message-wording", problem)
        for _, line, arguments in _calls(file, "Error"):
            literals = _literals(arguments)
            if not literals:
                continue
            if literals[0].lower().startswith("create:"):
                yield Failure(
                    file.path, line, "message-wording",
                    "don't add a create: prefix: the subject names the call",
                )
                continue
            literals[0] = _SUBJECT.sub("", literals[0], count=1)
            problem = _wording(literals)
            if problem:
                yield Failure(file.path, line, "message-wording", problem)


@rule(
    "raise-subject",
    "A raised message names its subject exactly once: the public function "
    "adds it, and an internal one raises only what is wrong",
    DOC,
)
def raise_subject(files):
    for file in _library_files(files):
        public_file = is_public_file(file.path)
        for function, line, arguments in _calls(file, "raise Error"):
            literals = _literals(arguments)
            if not literals:
                continue
            named = bool(_SUBJECT.match(literals[0]))
            public = public_file and is_public(function)
            if public and not named:
                yield Failure(
                    file.path, line, "raise-subject",
                    f"{function.name} is public: start the message with its "
                    'subject, such as "Image.load: "',
                )
            elif not public and named:
                yield Failure(
                    file.path, line, "raise-subject",
                    f"{function.name} is internal: raise only what is wrong, "
                    "and let the public function that calls it add the "
                    "subject",
                )
