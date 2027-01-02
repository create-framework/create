"""Compile benchmark: the `text` package, used as programs use it.

See lib/scripts/benchmark_compile.py.
"""

from std.sys import argv

from create import *


def exercise() raises:
    print(FontWeight.BOLD, FontWeight.LIGHT == FontWeight.REGULAR)
    print(Font.DEFAULT)
    if len(argv()) > 99:  # never true: it keeps the loaders compiled, not run
        var font = Font.load("fonts/Title.ttf")
        var both = Font.load("fonts/Body.ttf", italic_path="fonts/Italic.ttf")
        print(
            font.has_glyph("A"), font.path(), both.italic_path().value(), both
        )


def main() raises:
    exercise()
