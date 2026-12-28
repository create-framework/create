"""Compile benchmark: the `files` package, used as programs use it.

See lib/scripts/benchmark_compile.py.
"""

from std.sys import argv

from create import *


def exercise() raises:
    print(source_path("assets"), path_exists("assets"))
    if len(argv()) > 99:  # never true: no file is read or written
        var save_file = save_path("my-game", "save.json")
        make_folder("out")
        print(numbered_path("out/notes.txt"))
        save_text(save_file, "saved")
        print(load_text(save_file), len(list_folder("levels")))


def main() raises:
    exercise()
