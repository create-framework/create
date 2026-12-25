"""The commit message check, against the examples in CONTRIBUTING.md."""

import unittest

from scripts.lint.commit_message import attribution_problems, problems, scopes, subject_of

SCOPES = {"app", "geometry", "drawing", "ui"}


def check(subject: str, in_hook: bool = False) -> list:
    return problems(subject, SCOPES, in_hook)


class CommitMessageTest(unittest.TestCase):
    def test_the_guides_examples_pass(self):
        for subject in (
            "feat(geometry): Add Capsule",
            "fix(drawing): Clip a rotated image's edge to the frame",
            "refactor(app)!: Rename Context.window_size to Context.design_size",
            "docs: Move the release process to RELEASING.md",
        ):
            with self.subTest(subject):
                self.assertEqual(check(subject), [])

    def test_a_subject_without_a_type_fails(self):
        self.assertEqual(len(check("fixed stuff")), 1)

    def test_an_unknown_type_fails(self):
        self.assertIn("the type must be", check("feature(ui): Add a thing")[0])

    def test_a_scope_that_is_no_package_fails(self):
        self.assertIn("the scope must be a package", check("fix(core): Fix a thing")[0])

    def test_a_lowercase_summary_fails(self):
        self.assertIn("capital", check("fix(ui): fix a thing")[0])

    def test_a_full_stop_fails(self):
        self.assertIn("full stop", check("fix(ui): Fix a thing.")[0])

    def test_a_fixup_passes_the_hook_but_not_a_range(self):
        subject = "fixup! feat(ui): Add a thing"
        self.assertEqual(check(subject, in_hook=True), [])
        self.assertIn("squash", check(subject)[0])

    def test_a_merge_passes_the_hook_but_not_a_range(self):
        subject = "Merge branch 'main' into some-change"
        self.assertEqual(check(subject, in_hook=True), [])
        self.assertIn("rebase", check(subject)[0])

    def test_gits_revert_subject_passes_when_what_it_quotes_does(self):
        self.assertEqual(check('Revert "feat(geometry): Add Capsule"'), [])
        self.assertEqual(check('Revert "Revert "feat(geometry): Add Capsule""'), [])
        self.assertIn("capital", check('Revert "fix(ui): fix a thing"')[0])

    def test_the_subject_skips_comments_and_blank_lines(self):
        self.assertEqual(
            subject_of("\n# Please enter the message\nfix(ui): Fix it\n\nBody\n"),
            "fix(ui): Fix it",
        )

    def test_the_scopes_are_the_subpackages_and_the_projects(self):
        allowed = scopes()
        self.assertIn("ui", allowed)
        self.assertIn("geometry", allowed)
        self.assertIn("lib", allowed)
        self.assertIn("cli", allowed)
        self.assertNotIn("_platform", allowed)


    def test_the_subject_ignores_a_verbose_commits_diff(self):
        message = (
            "\n# ------------------------ >8 ------------------------\n"
            "diff --git a/x b/x\n"
        )
        self.assertEqual(subject_of(message), "")


class AttributionTest(unittest.TestCase):
    def test_assisted_by_ai_passes(self):
        self.assertEqual(attribution_problems("fix(ui): Fix it\n\nAssisted-by: AI\n"), [])

    def test_a_human_co_author_passes(self):
        message = "fix(ui): Fix it\n\nCo-authored-by: Ada <123+ada@users.noreply.github.com>\n"
        self.assertEqual(attribution_problems(message), [])

    def test_an_ai_co_author_fails(self):
        for trailer in (
            "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>",
            "Co-authored-by: Copilot <175728472+Copilot@users.noreply.github.com>",
            "co-authored-by: Some Model <noreply@example.ai>",
        ):
            with self.subTest(trailer):
                problems = attribution_problems(f"fix(ui): Fix it\n\n{trailer}\n")
                self.assertIn("Assisted-by: AI", problems[0])

    def test_a_commented_or_diffed_co_author_passes(self):
        message = (
            "fix(ui): Fix it\n# Co-Authored-By: Claude <noreply@anthropic.com>\n"
            "# ------------------------ >8 ------------------------\n"
            "Co-Authored-By: Claude <noreply@anthropic.com>\n"
        )
        self.assertEqual(attribution_problems(message), [])


if __name__ == "__main__":
    unittest.main()
