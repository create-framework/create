"""The rules for the documentation and the prose style."""

import unittest

from scripts.lint.core import file_from_text
from scripts.lint.rules.docs import banned_words, guide_nav, section_index

NAV = 'nav = [\n  "guide/index.md",\n  "guide/data/index.md",\n  "guide/data/tables.md",\n]\n'
INDEX = "# Data\n\nReading data.\n\n- [Tables](tables.md): CSV and TSV tables.\n"
GUIDE = "# User guide\n\n## [Data](data/README.md)\n\n- [Tables](data/tables.md): CSV and\n  TSV tables.\n"


def guide(index: str = INDEX, nav: str = NAV, guide_index: str = GUIDE, **pages: str) -> list:
    found = [
        file_from_text("zensical.toml", nav),
        file_from_text("docs/guide/README.md", guide_index),
        file_from_text("docs/guide/data/README.md", index),
        file_from_text("docs/guide/data/tables.md", "# Tables\n\nText.\n"),
    ]
    found += [file_from_text(f"docs/guide/data/{name}.md", text) for name, text in pages.items()]
    return found


def messages(check, files) -> list:
    return [f.message for f in check(files)]


class GuideNavTest(unittest.TestCase):
    def test_every_page_in_the_nav_passes(self):
        self.assertEqual(messages(guide_nav, guide()), [])

    def test_a_page_missing_from_the_nav_fails(self):
        found = messages(guide_nav, guide(json="# JSON\n"))
        self.assertEqual(len(found), 1)
        self.assertIn('"guide/data/json.md"', found[0])


class SectionIndexTest(unittest.TestCase):
    def test_indexes_listing_every_page_by_title_pass(self):
        self.assertEqual(messages(section_index, guide()), [])

    def test_a_page_missing_from_its_section_fails(self):
        files = guide(json="# JSON\n")
        found = messages(section_index, files)
        self.assertEqual(len(found), 2)  # the section's index and the guide's
        self.assertTrue(all("json.md" in message for message in found))

    def test_a_page_linked_by_another_title_fails(self):
        index = INDEX.replace("[Tables]", "[CSV tables]")
        found = messages(section_index, guide(index=index))
        self.assertEqual(len(found), 1)
        self.assertIn("by its title, [Tables]", found[0])


class BannedWordsTest(unittest.TestCase):
    def check(self, path: str, text: str) -> list:
        return messages(banned_words, [file_from_text(path, text)])

    def test_each_banned_form_fails(self):
        for line in (
            "Simply call it.",
            "It is easily done.",
            "Shapes, e.g. circles.",
            "Then we draw it.",
            "We're done.",
            "A frame — the one drawn.",
        ):
            with self.subTest(line):
                self.assertEqual(len(self.check("docs/guide/a.md", line + "\n")), 1)

    def test_code_mentions_and_comments_pass(self):
        text = (
            'Leave out "simply" and "we".\n'
            "Call `simply()`.\n"
            "<!-- lint: allow x: we — e.g. -->\n"
            "```mojo\n# we simply draw — e.g.\n```\n"
            "Weave a web.\n"
        )
        self.assertEqual(self.check("docs/guide/a.md", text), [])

    def test_a_mojo_file_is_checked_in_its_docstrings_only(self):
        text = (
            'def f():\n    """Draw it simply.\n\n    ```\n    A ——— B\n    ```\n    """\n'
            "    # we simply — a comment\n    pass\n"
        )
        found = self.check("lib/src/create/drawing/canvas.mojo", text)
        self.assertEqual(len(found), 1)
        self.assertIn("simply", found[0])

    def test_the_reference_and_dot_folders_are_left_out(self):
        self.assertEqual(self.check("docs/reference/drawing/canvas.md", "we\n"), [])
        self.assertEqual(self.check(".agents/skills/x/SKILL.md", "we\n"), [])


if __name__ == "__main__":
    unittest.main()
