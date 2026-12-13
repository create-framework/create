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
                "lib/tests/test_bytes.mojo",
                "lib/tests/ui/test_button.mojo",
                "lib/tests/ui/stops_ui.mojo",
                "lib/tests/_stops.mojo",
            ),
            [],
        )

    def test_any_other_name_fails(self):
        self.assertEqual(
            names_failing("lib/tests/ui/button_test.mojo"),
            ["lib/tests/ui/button_test.mojo"],
        )

    def test_fixtures_and_files_outside_tests_are_not_checked(self):
        self.assertEqual(
            names_failing(
                "lib/tests/fixtures/program.mojo",
                "lib/tests/assets/program.mojo",
                "lib/tests/README.md",
                "lib/src/create/ui/button.mojo",
            ),
            [],
        )


if __name__ == "__main__":
    unittest.main()
