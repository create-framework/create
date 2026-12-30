"""The layering rules."""

import unittest
from pathlib import Path

from scripts.lint.core import File, file_from_text
from scripts.lint.rules.layering import layering, layering_doc, max_import, owner

ROOT = Path(__file__).resolve().parents[3]


def failures(path: str, text: str) -> list:
    return [(f.line, f.message) for f in layering([file_from_text(path, text)])]


def tree_failures(sources: dict) -> list:
    """The failures in several files at once, given as {path: text}."""
    files = [file_from_text(path, text) for path, text in sources.items()]
    return [(f.path, f.line, f.message) for f in layering(files)]


def source_files() -> list:
    """The library's source, as the lint reads it."""
    return [
        File(str(path.relative_to(ROOT)), _text=path.read_text())
        for path in sorted((ROOT / "lib" / "src" / "create").rglob("*.mojo"))
    ]


class MaxImportTest(unittest.TestCase):
    def found(self, name: str, text: str) -> list:
        file = file_from_text("lib/src/create/drawing/" + name, text)
        return [(f.line, f.message) for f in max_import([file])]

    def test_the_gpu_shading_file_may_import_max(self):
        self.assertEqual(
            self.found("_gpu_shading.mojo", "from max.gpu.host import DeviceContext\n"), []
        )

    def test_another_file_may_not_import_max(self):
        for line in ("from max.gpu import global_idx", "import max", "import max.gpu"):
            found = self.found("_shade.mojo", "x = 1\n" + line + "\n")
            self.assertEqual(len(found), 1, line)
            self.assertEqual(found[0][0], 2)
            self.assertIn("only drawing/_gpu_shading.mojo imports max", found[0][1])

    def test_a_name_that_starts_with_max_passes(self):
        self.assertEqual(self.found("_shade.mojo", "from maximum import largest\n"), [])

    def test_the_gpu_shading_file_may_not_import_create(self):
        for line in ("from create.math import sin", "from ._command import RenderCommand"):
            found = self.found("_gpu_shading.mojo", line + "\n")
            self.assertEqual(len(found), 1, line)
            self.assertIn("imports nothing from create", found[0][1])


class LayeringTest(unittest.TestCase):
    def test_an_allowed_import_passes(self):
        self.assertEqual(
            failures("lib/src/create/drawing/canvas.mojo", "from create.geometry import Circle\n"),
            [],
        )

    def test_an_import_from_an_outer_layer_fails(self):
        found = failures(
            "lib/src/create/drawing/canvas.mojo", "x = 1\nfrom create.app import App\n"
        )
        self.assertEqual(len(found), 1)
        self.assertEqual(found[0][0], 2)
        self.assertIn("drawing may not import app: app is in Application", found[0][1])

    def test_an_import_within_a_layer_passes(self):
        self.assertEqual(
            failures("lib/src/create/image/image.mojo", "from create.text import Font\n"), []
        )

    def test_any_layer_may_import_a_leaf(self):
        self.assertEqual(
            failures("lib/src/create/input/input.mojo", "from create._native import entry\n"), []
        )

    def test_core_may_not_load_a_library(self):
        found = failures(
            "lib/src/create/color/color.mojo", "from create._library import load_library\n"
        )
        self.assertEqual(len(found), 1)
        self.assertIn("Core loads no libraries", found[0][1])

    def test_a_cycle_within_a_layer_fails_once(self):
        found = tree_failures({
            "lib/src/create/image/image.mojo": "from create.text import Font\n",
            "lib/src/create/text/font.mojo": "x = 1\nfrom create.image import Image\n",
        })
        self.assertEqual(len(found), 1)
        self.assertIn("a cycle, image -> text -> image", found[0][2])
        self.assertEqual(found[0][:2], ("lib/src/create/image/image.mojo", 1))

    def test_a_longer_cycle_fails_once(self):
        found = tree_failures({
            "lib/src/create/audio/sound.mojo": "from create.image import Image\n",
            "lib/src/create/image/image.mojo": "from create.text import Font\n",
            "lib/src/create/text/font.mojo": "from create.audio import Sound\n",
        })
        self.assertEqual(len(found), 1)
        self.assertIn("audio -> image -> text -> audio", found[0][2])

    def test_the_library_passes(self):
        self.assertEqual([f.message for f in layering(source_files())], [])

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
                '"""Example:\n\nfrom create.app import App\n"""\n',
            ),
            [],
        )

    def test_the_root_import_fails_inside_the_library(self):
        found = failures("lib/src/create/math/point.mojo", "from create import *\n")
        self.assertIn("the package that owns it", found[0][1])

    def test_only_app_imports_its_platform_layer(self):
        line = "from create.app._platform import GPUWindow\n"
        self.assertEqual(failures("lib/src/create/app/run.mojo", line), [])
        self.assertEqual(len(failures("lib/src/create/ui/ui.mojo", line)), 1)

    def test_the_platform_layer_imports_only_library(self):
        path = "lib/src/create/app/_platform/gpu_window.mojo"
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
        files = [file_from_text("lib/ARCHITECTURE.md", text)] + source_files()
        return [f.message for f in layering_doc(files)]

    def test_the_table_and_the_graph_match(self):
        self.assertEqual(self.doc_failures(self.architecture()), [])

    def test_a_package_left_out_of_a_row_fails(self):
        text = self.architecture().replace(
            "| Core | `math`, `color`, `time`, `geometry` |", "| Core | `math`, `color`, `time` |"
        )
        found = self.doc_failures(text)
        self.assertEqual(len(found), 1)
        self.assertIn("the row for the Core layer lists math, color, time,", found[0])

    def test_a_package_in_the_wrong_row_fails(self):
        text = self.architecture().replace(
            "| Application | `app`, `input` |", "| Application | `app`, `input`, `drawing` |"
        )
        self.assertIn("the row for the Application layer", self.doc_failures(text)[0])

    def test_an_arrow_left_out_of_the_graph_fails(self):
        text = self.architecture().replace("    input --> math\n", "", 1)
        found = self.doc_failures(text)
        self.assertEqual(len(found), 1)
        self.assertIn("leaves out input --> math", found[0])

    def test_an_arrow_the_source_does_not_import_fails(self):
        text = self.architecture().replace(
            "    input --> math\n", "    input --> math\n    audio --> image\n", 1
        )
        found = self.doc_failures(text)
        self.assertEqual(len(found), 1)
        self.assertIn("draws audio --> image, which the source doesn't import", found[0])


if __name__ == "__main__":
    unittest.main()
