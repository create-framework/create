"""Rules for how the library's source is split into files
(lib/src/CONTRIBUTING.md#one-public-type-per-file)."""

import re

from scripts.lint.core import Failure
from scripts.lint.rules import rule
from scripts.lint.rules.surface import imports, packages


def snake_case(name: str) -> str:
    """A type's name as its file is named: `FontWeight` is `font_weight`,
    `HTTPServer` is `http_server`."""
    return re.sub(
        r"(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])", "_", name
    ).lower()


def declares_type(text: str, name: str) -> bool:
    return re.search(rf"^(?:struct|trait)\s+{re.escape(name)}\b", text, re.M) is not None


@rule(
    "one-type-per-file",
    "Every public type, struct or trait, has a file of its own, named after "
    "it in snake case",
    "lib/src/CONTRIBUTING.md#one-public-type-per-file",
)
def one_type_per_file(files):
    # A second public type in a file can't share the file's name, so naming
    # each type's file after it also keeps one public type to a file.
    by_path = {file.path: file for file in files}
    for package, init in packages(files).items():
        for number, module, names in imports(init):
            if not re.fullmatch(r"\.\w+", module):
                continue
            path = f"lib/src/create/{package}/{module[1:]}.mojo"
            source = by_path.get(path)
            if source is None:
                continue
            for name in names:
                if not declares_type(source.text, name):
                    continue
                expected = f"{snake_case(name)}.mojo"
                if source.name != expected:
                    yield Failure(
                        init.path, number, "one-type-per-file",
                        f"{name} is declared in {source.name}: move it to a "
                        f"file of its own, {expected}",
                    )
