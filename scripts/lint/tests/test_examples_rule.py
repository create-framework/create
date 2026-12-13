"""The rules for the examples and the project template."""

import unittest

from scripts.lint.core import file_from_text
from scripts.lint.rules.examples import (
    example_docstring,
    example_imports,
    example_names,
    example_paths,
)

GOOD = '''"""Circles that follow the mouse. Click to change their colour."""

from create import *

comptime BACKGROUND = Color.WHITE


@fieldwise_init
struct Circles(Program):
    var count: Int

    def __init__(out self):
        self.count = 0

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        _ = Image.load("assets/ball.png")  # the _ discards the image
'''


def found(check, text: str, path: str = "lib/examples/circles/main.mojo") -> list:
    return [f.message for f in check([file_from_text(path, text)])]


class ExampleRulesTest(unittest.TestCase):
    def test_a_good_example_passes_every_rule(self):
        for check in (example_imports, example_names, example_docstring, example_paths):
            with self.subTest(check.__name__):
                self.assertEqual(found(check, GOOD), [])

    def test_a_path_into_the_package_fails(self):
        text = GOOD.replace("from create import *", "from create.ui.theme import _Theme")
        self.assertEqual(len(found(example_imports, text)), 1)

    def test_an_underscore_name_fails(self):
        for line in ("var _count: Int", "def _draw(self):", "comptime _SPEED = 3.0"):
            with self.subTest(line):
                self.assertEqual(len(found(example_names, GOOD + "    " + line + "\n")), 1)

    def test_a_main_without_a_docstring_fails(self):
        text = GOOD.split("\n", 1)[1]
        self.assertEqual(len(found(example_docstring, text)), 1)

    def test_the_template_and_other_modules_need_no_docstring(self):
        text = GOOD.split("\n", 1)[1]
        self.assertEqual(found(example_docstring, text, "lib/template/main.mojo"), [])
        self.assertEqual(found(example_docstring, text, "lib/examples/scenes/menu.mojo"), [])

    def test_an_absolute_path_fails(self):
        for path in ('"/home/me/ball.png"', '"~/ball.png"'):
            with self.subTest(path):
                text = GOOD.replace('"assets/ball.png"', path)
                self.assertEqual(len(found(example_paths, text)), 1)

    def test_a_slash_that_is_not_a_path_passes(self):
        for line in ('var s = String(a) + "/" + String(b)', 'var s = "/ 10"', 'var s = "/s"'):
            with self.subTest(line):
                self.assertEqual(found(example_paths, GOOD + "    " + line + "\n"), [])

    def test_files_outside_examples_are_not_checked(self):
        text = "from create.ui.theme import _Theme\nvar _x = 1\n"
        self.assertEqual(found(example_imports, text, "lib/tests/ui/test_theme.mojo"), [])
        self.assertEqual(found(example_names, text, "lib/src/create/ui/ui.mojo"), [])


if __name__ == "__main__":
    unittest.main()
