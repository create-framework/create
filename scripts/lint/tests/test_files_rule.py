"""The rules for how the library's source is split into files."""

import unittest

from scripts.lint.core import file_from_text
from scripts.lint.rules.files import one_type_per_file, snake_case


def failures(init: str, **modules: str) -> list:
    files = [file_from_text("lib/src/create/geometry/__init__.mojo", init)]
    files += [
        file_from_text(f"lib/src/create/geometry/{name}.mojo", text)
        for name, text in modules.items()
    ]
    return [f.message for f in one_type_per_file(files)]


class OneTypePerFileTest(unittest.TestCase):
    def test_snake_case(self):
        self.assertEqual(snake_case("FontWeight"), "font_weight")
        self.assertEqual(snake_case("HTTPServer"), "http_server")
        self.assertEqual(snake_case("JSON"), "json")
        self.assertEqual(snake_case("Shape"), "shape")

    def test_a_type_in_its_own_file_with_its_functions_passes(self):
        self.assertEqual(
            failures(
                "from .circle import Circle, circle_area\n",
                circle="struct Circle:\n    pass\n\nstruct _Helper:\n    pass\n\ndef circle_area():\n    pass\n",
            ),
            [],
        )

    def test_a_second_public_type_in_a_file_fails(self):
        found = failures(
            "from .circle import Circle, CircleStyle\n",
            circle="struct Circle:\n    pass\n\nstruct CircleStyle:\n    pass\n",
        )
        self.assertEqual(len(found), 1)
        self.assertIn("move it to a file of its own, circle_style.mojo", found[0])

    def test_a_public_type_in_a_file_named_otherwise_fails(self):
        self.assertIn(
            "shape.mojo",
            failures("from ._shapes import Shape\n", _shapes="trait Shape:\n    pass\n")[0],
        )


if __name__ == "__main__":
    unittest.main()
