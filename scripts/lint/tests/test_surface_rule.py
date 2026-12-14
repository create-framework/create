"""The public surface rules."""

import unittest

from scripts.lint.core import file_from_text
from scripts.lint.rules.surface import own_exports, root_init

ROOT = '"""The API."""\n\nfrom create.geometry import *\nfrom create.math import *\n'
PACKAGES = [
    file_from_text("lib/src/create/geometry/__init__.mojo", ""),
    file_from_text("lib/src/create/math/__init__.mojo", ""),
]


def root_failures(text: str) -> list:
    files = [file_from_text("lib/src/create/__init__.mojo", text), *PACKAGES]
    return [f.message for f in root_init(files)]


def export_failures(init: str, **modules: str) -> list:
    files = [file_from_text("lib/src/create/geometry/__init__.mojo", init)]
    files += [
        file_from_text(f"lib/src/create/geometry/{name}.mojo", text)
        for name, text in modules.items()
    ]
    return [f.message for f in own_exports(files)]


class RootInitTest(unittest.TestCase):
    def test_a_star_import_of_each_subpackage_passes(self):
        self.assertEqual(root_failures(ROOT), [])

    def test_a_name_of_its_own_fails(self):
        self.assertIn("only star-imports", root_failures(ROOT + "comptime X = 1\n")[0])

    def test_a_subpackage_left_out_fails(self):
        text = ROOT.replace("from create.math import *\n", "")
        self.assertIn("from create.math import *", root_failures(text)[0])

    def test_a_subpackage_imported_twice_fails(self):
        self.assertIn("already imported", root_failures(ROOT + "from create.math import *\n")[0])


class OwnExportsTest(unittest.TestCase):
    def test_names_declared_by_the_package_pass(self):
        self.assertEqual(
            export_failures(
                "from .circle import Circle, circle_area\nfrom .shape import (\n    Shape,  # the trait\n)\n",
                circle="@fieldwise_init\nstruct Circle:\n    pass\n\ndef circle_area():\n    pass\n",
                shape="trait Shape:\n    pass\n",
            ),
            [],
        )

    def test_a_name_imported_into_a_module_and_reexported_fails(self):
        found = export_failures(
            "from .circle import Circle, Point\n",
            circle="from create.math import Point\n\nstruct Circle:\n    pass\n",
        )
        self.assertEqual(len(found), 1)
        self.assertIn("Point is not declared", found[0])

    def test_an_export_from_another_package_fails(self):
        self.assertIn("own modules", export_failures("from create.math import Point\n")[0])

    def test_a_name_exported_under_another_is_checked_by_its_own(self):
        self.assertEqual(
            export_failures("from .circle import Circle as Round\n", circle="struct Circle:\n    pass\n"),
            [],
        )

    def test_a_reexport_from_the_standard_library_fails(self):
        self.assertIn("own modules", export_failures("from std.math import sqrt\n")[0])

    def test_math_may_not_reexport_std_math_either(self):
        files = [file_from_text("lib/src/create/math/__init__.mojo", "from std.math import (\n    sqrt,\n)\n")]
        self.assertIn("own modules", list(own_exports(files))[0].message)


if __name__ == "__main__":
    unittest.main()
