"""The runner: escapes, reporting staged paths only, and ordering."""

import unittest

from scripts.lint.__main__ import run
from scripts.lint.core import Failure, Rule, file_from_text


def _flag_lines_containing(word: str) -> Rule:
    """A rule that fails every line containing `word`."""

    def check(files):
        for file in files:
            for number, line in enumerate(file.lines, 1):
                if word in line:
                    yield Failure(file.path, number, "no-bad", f"{word} found")

    return Rule("no-bad", "no bad lines", "nowhere", check)


RULE = _flag_lines_containing("BAD")


def rules():
    # The escapes name a rule by its registered name, so the test rule is
    # registered for the duration of each test.
    return [RULE]


class RunnerTest(unittest.TestCase):
    def setUp(self):
        from scripts.lint import rules as registry

        registry.RULES.append(RULE)
        self.addCleanup(registry.RULES.remove, RULE)

    def test_a_failure_is_reported(self):
        file = file_from_text("src/a.mojo", "fine\nBAD\n")
        self.assertEqual(
            run([file], rules()),
            [Failure("src/a.mojo", 2, "no-bad", "BAD found")],
        )

    def test_an_escape_on_the_line_allows_it(self):
        file = file_from_text("src/a.mojo", "BAD  # lint: allow no-bad: on purpose\n")
        self.assertEqual(run([file], rules()), [])

    def test_an_escape_on_the_line_above_allows_it(self):
        file = file_from_text("src/a.mojo", "# lint: allow no-bad: on purpose\nBAD\n")
        self.assertEqual(run([file], rules()), [])

    def test_an_escape_two_lines_above_does_not(self):
        file = file_from_text(
            "src/a.mojo", "# lint: allow no-bad: on purpose\n\nBAD\n"
        )
        self.assertEqual(
            [failure.rule for failure in run([file], rules())],
            ["lint-allow", "no-bad"],
        )

    def test_an_escape_without_a_reason_fails_and_allows_nothing(self):
        file = file_from_text("src/a.mojo", "BAD  # lint: allow no-bad\n")
        failures = run([file], rules())
        self.assertEqual(
            [failure.rule for failure in failures], ["lint-allow", "no-bad"]
        )
        self.assertIn("say why", failures[0].message)

    def test_an_escape_for_an_unknown_rule_fails(self):
        file = file_from_text("src/a.mojo", "# lint: allow no-such-rule: why\n")
        failures = run([file], rules())
        self.assertEqual(len(failures), 1)
        self.assertIn("no rule is named no-such-rule", failures[0].message)

    def test_an_escape_that_allows_nothing_fails(self):
        file = file_from_text("src/a.mojo", "fine  # lint: allow no-bad: why\n")
        failures = run([file], rules())
        self.assertEqual(len(failures), 1)
        self.assertIn("remove the escape", failures[0].message)

    def test_a_markdown_escape_is_a_comment_on_its_own_line(self):
        file = file_from_text(
            "docs/a.md", "<!-- lint: allow no-bad: on purpose -->\nBAD\n"
        )
        self.assertEqual(run([file], rules()), [])

    def test_a_markdown_escape_in_a_code_span_is_not_an_escape(self):
        file = file_from_text(
            "docs/a.md", "Write `<!-- lint: allow no-bad: why -->`.\nBAD\n"
        )
        self.assertEqual(
            [failure.rule for failure in run([file], rules())], ["no-bad"]
        )

    def test_a_report_keeps_only_its_paths(self):
        files = [
            file_from_text("src/a.mojo", "BAD\n"),
            file_from_text("src/b.mojo", "BAD\n"),
        ]
        self.assertEqual(
            [failure.path for failure in run(files, rules(), {"src/b.mojo"})],
            ["src/b.mojo"],
        )


if __name__ == "__main__":
    unittest.main()
