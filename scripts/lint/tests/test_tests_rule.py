"""The rules for the test suite."""

import unittest

from scripts.lint.core import file_from_text
from scripts.lint.rules.tests import test_names


def names_failing(*paths: str) -> list:
    return [failure.path for failure in test_names([file_from_text(p, "") for p in paths])]


class TestNamesTest(unittest.TestCase):
    def test_tests_cases_and_helpers_pass(self):
        self.assertEqual(
            names_failing(
                "tests/test_bytes.mojo",
                "tests/ui/test_button.mojo",
                "tests/ui/stops_ui.mojo",
                "tests/_stops.mojo",
            ),
            [],
        )

    def test_any_other_name_fails(self):
        self.assertEqual(
            names_failing("tests/ui/button_test.mojo"),
            ["tests/ui/button_test.mojo"],
        )

    def test_fixtures_and_files_outside_tests_are_not_checked(self):
        self.assertEqual(
            names_failing(
                "tests/fixtures/program.mojo",
                "tests/assets/program.mojo",
                "tests/README.md",
                "src/create/ui/button.mojo",
            ),
            [],
        )


if __name__ == "__main__":
    unittest.main()
