"""Rules for the test suite (lib/tests/README.md)."""

from scripts.lint.core import Failure
from scripts.lint.rules import rule

_PREFIXES = ("test_", "stops_", "_")
_DATA_FOLDERS = ("lib/tests/fixtures", "lib/tests/assets")


@rule(
    "test-names",
    "A Mojo file under lib/tests/ is a test_ file, a stops_ cases file or a _ "
    "helper: the runner only runs test_ files, so any other name never runs",
    "lib/tests/README.md#layout-and-naming",
)
def test_names(files):
    for file in files:
        if file.suffix != ".mojo" or not file.under("lib/tests"):
            continue
        if any(file.under(folder) for folder in _DATA_FOLDERS):
            continue
        if not file.name.startswith(_PREFIXES):
            yield Failure(
                file.path,
                1,
                "test-names",
                f"{file.name} is never run: name a test test_{file.name}, a "
                "cases file stops_<package>.mojo, or a helper _"
                f"{file.name}",
            )
