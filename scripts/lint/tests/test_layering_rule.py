"""The layering rules."""

import unittest
from pathlib import Path

from scripts.lint.core import file_from_text
from scripts.lint.rules.layering import layering, layering_doc, owner

ROOT = Path(__file__).resolve().parents[3]


def failures(path: str, text: str) -> list:
    return [(f.line, f.message) for f in layering([file_from_text(path, text)])]


class LayeringTest(unittest.TestCase):
    def test_an_allowed_import_passes(self):
        self.assertEqual(
            failures("lib/src/create/drawing/canvas.mojo", "from create.geometry import Circle\n"),
            [],
        )

    def test_an_import_from_an_outer_layer_fails(self):
        found = failures(
            "lib/src/create/drawing/canvas.mojo", "x = 1\nfrom create.app import Context\n"
        )
        self.assertEqual(len(found), 1)
        self.assertEqual(found[0][0], 2)
        self.assertIn("drawing may not import app", found[0][1])

    def test_a_plain_import_and_a_parenthesised_one_are_checked(self):
        self.assertEqual(len(failures("lib/src/create/math/point.mojo", "import create.drawing\n")), 1)
        self.assertEqual(
            len(failures("lib/src/create/math/point.mojo", "from create.drawing import (\n    Canvas,\n)\n")),
            1,
        )

    def test_imports_inside_the_package_and_from_std_pass(self):
        self.assertEqual(
            failures(
                "lib/src/create/ui/__init__.mojo",
                "from .button import Button\nfrom create.ui.theme import Theme\nfrom std.math import sqrt\n",
            ),
            [],
        )

    def test_a_relative_import_from_a_leaf_resolves_to_its_package(self):
        self.assertEqual(len(failures("lib/src/create/_stop.mojo", "from .drawing import Canvas\n")), 1)

    def test_an_import_in_a_docstring_is_not_checked(self):
        self.assertEqual(
            failures(
                "lib/src/create/math/point.mojo",
                '"""Example:\n\nfrom create.app import Context\n"""\n',
            ),
            [],
        )

    def test_the_root_import_fails_inside_the_library(self):
        found = failures("lib/src/create/math/point.mojo", "from create import *\n")
        self.assertIn("the package that owns it", found[0][1])

    def test_only_app_imports_its_window_layer(self):
        line = "from create.app._window import Window\n"
        self.assertEqual(failures("lib/src/create/app/run.mojo", line), [])
        self.assertEqual(len(failures("lib/src/create/ui/ui.mojo", line)), 1)

    def test_the_window_layer_imports_only_library(self):
        path = "lib/src/create/app/_window/window.mojo"
        self.assertEqual(failures(path, "from create._library import load_library\n"), [])
        self.assertEqual(len(failures(path, "from create.math import Point\n")), 1)

    def test_a_package_missing_from_the_layering_fails(self):
        self.assertIn("no place in the layering", failures("lib/src/create/physics/body.mojo", "")[0][1])

    def test_files_outside_the_package_are_not_checked(self):
        self.assertIsNone(owner("lib/src/native/libcreate.mojo"))
        self.assertIsNone(owner("lib/src/create/__init__.mojo"))
        self.assertIsNone(owner("lib/examples/hello/main.mojo"))


class LayeringDocTest(unittest.TestCase):
    def architecture(self) -> str:
        return (ROOT / "lib" / "ARCHITECTURE.md").read_text()

    def doc_failures(self, text: str) -> list:
        return [f.message for f in layering_doc([file_from_text("lib/ARCHITECTURE.md", text)])]

    def test_the_table_matches_the_data(self):
        self.assertEqual(self.doc_failures(self.architecture()), [])

    def test_a_package_left_out_of_a_row_fails(self):
        text = self.architecture().replace(
            "| Rendering | `drawing` | `geometry`, ", "| Rendering | `drawing` | "
        )
        found = self.doc_failures(text)
        self.assertEqual(len(found), 1)
        self.assertIn("the row for drawing leaves out geometry", found[0])

    def test_an_import_listed_that_is_not_allowed_fails(self):
        text = self.architecture().replace(
            "`input`: `math`, `_stop` |", "`input`: `math`, `_stop`, `drawing` |"
        )
        found = self.doc_failures(text)
        self.assertIn("lists drawing, which it may not import", found[0])


    def test_an_arrow_left_out_of_the_graph_fails(self):
        text = self.architecture().replace("    input --> math\n", "", 1)
        found = self.doc_failures(text)
        self.assertEqual(len(found), 1)
        self.assertIn("leaves out input --> math", found[0])

    def test_an_arrow_the_layering_does_not_allow_fails(self):
        text = self.architecture().replace(
            "    input --> math\n", "    input --> math\n    math --> drawing\n", 1
        )
        found = self.doc_failures(text)
        self.assertEqual(len(found), 1)
        self.assertIn("draws math --> drawing", found[0])

if __name__ == "__main__":
    unittest.main()
