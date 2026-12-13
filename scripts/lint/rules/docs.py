"""Rules for the documentation (docs/CONTRIBUTING.md) and the prose style
(CONTRIBUTING.md#prose-style)."""

import re

from scripts.lint.core import Failure
from scripts.lint.rules import rule

PROSE = "CONTRIBUTING.md#prose-style"
GUIDE = "docs/guide/"
NAV = "zensical.toml"
_ENTRY = re.compile(r"^- \[([^\]]+)\]\(([^)#\s]+)\):", re.M)


def _title(text: str) -> str | None:
    for line in text.splitlines():
        if line.startswith("# "):
            return line[2:].strip()
    return None


@rule(
    "guide-nav",
    "Every page of the user guide has an entry in zensical.toml's nav, or "
    "the site leaves it out",
    "docs/CONTRIBUTING.md",
)
def guide_nav(files):
    nav = next((file for file in files if file.path == NAV), None)
    if nav is None:
        return
    for file in files:
        if not file.under("docs/guide") or file.suffix != ".md":
            continue
        # docs.py stages each section's README.md as its index.md.
        entry = file.path[len("docs/") :].replace("README.md", "index.md")
        if f'"{entry}"' not in nav.text:
            yield Failure(
                file.path, 1, "guide-nav",
                f'add "{entry}" to the nav in zensical.toml, where it '
                "belongs among its section's pages",
            )


@rule(
    "section-index",
    "A section's index page lists each of its pages as [Title](page.md): "
    "what it covers, by the page's own title",
    PROSE,
)
def section_index(files):
    pages = {file.path: file for file in files if file.under("docs/guide") and file.suffix == ".md"}
    for path, index in pages.items():
        if not path.endswith("/README.md"):
            continue
        folder = path[: -len("README.md")]
        entries = {
            link: (re.sub(r"\s+", " ", title), index.text.count("\n", 0, match.start()) + 1)
            for match in _ENTRY.finditer(index.text)
            for title, link in [match.groups()]
        }
        # The guide's own index lists the pages of every section; a
        # section's index lists its own.
        nested = path == GUIDE + "README.md"
        for page_path, page in sorted(pages.items()):
            if page_path.endswith("/README.md") or not page_path.startswith(folder):
                continue
            link = page_path[len(folder) :]
            if link.count("/") != (1 if nested else 0):
                continue
            title = _title(page.text)
            if link not in entries:
                yield Failure(
                    path, 1, "section-index",
                    f"list {link} as `- [{title}]({link}): what it covers.`",
                )
            elif title and entries[link][0] != title:
                yield Failure(
                    path, entries[link][1], "section-index",
                    f"link {link} by its title, [{title}], not "
                    f"[{entries[link][0]}]",
                )


_BANNED = [
    (re.compile(r"\b(simply|easily|obviously)\b", re.I),
     'leave out "{0}": what is easy for the writer may not be for the reader'),
    (re.compile(r"\b(e\.g\.|i\.e\.)"), 'write "such as" or "for example", not "{0}"'),
    (re.compile(r"\b([Ww]e)\b"), 'write to the reader as "you", never "we"'),
    (re.compile(r"(—)"), "use a colon, semicolon or parentheses rather than a dash"),
]
_ANY = re.compile(r"(?i:\b(?:simply|easily|obviously|we)\b)|e\.g\.|i\.e\.|—")
# Text that isn't prose: code spans, mentions in double quotes, HTML comments.
_NOT_PROSE = re.compile(r"`[^`\n]*`|\"[^\"\n]*\"|<!--.*?-->")


def _prose_files(files):
    """Markdown written for people, and the library's Mojo files, whose
    docstrings are prose too. The generated reference and the agent and
    editor config are left out."""
    for file in files:
        if file.path.startswith((".", "docs/reference/")) or "/." in file.path:
            continue
        if file.suffix == ".md" or (file.under("lib/src/create") and file.suffix == ".mojo"):
            yield file


def _prose_lines(file):
    """Each line of prose, as (number, text): Markdown outside fenced code,
    or the inside of a Mojo file's triple-quoted strings."""
    markdown = file.suffix == ".md"
    in_string = markdown  # Markdown is all prose; Mojo only in its strings
    fenced = False
    for number, line in enumerate(file.lines, 1):
        quotes = 0 if markdown else line.count('"""')
        if in_string or quotes:
            # A docstring can hold a fenced block too, such as a diagram.
            if line.lstrip().startswith(("```", "~~~")):
                fenced = not fenced
            elif not fenced:
                yield number, line.replace('"""', "")
        if quotes % 2:
            in_string = not in_string
            fenced = False


@rule(
    "banned-words",
    'Prose leaves out "simply", "easily" and "obviously", says "you", not '
    '"we", and writes "such as" and a colon rather than "e.g." and a dash',
    PROSE,
)
def banned_words(files):
    for file in _prose_files(files):
        # Most files and lines hold none of the forms, and one search finds
        # that faster than taking each line apart.
        if not _ANY.search(file.text):
            continue
        for number, line in _prose_lines(file):
            if not _ANY.search(line):
                continue
            prose = _NOT_PROSE.sub("", line)
            for pattern, message in _BANNED:
                match = pattern.search(prose)
                if match:
                    yield Failure(file.path, number, "banned-words", message.format(match.group(1)))
