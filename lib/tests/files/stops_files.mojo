"""Calls tested by test_files_stops.mojo."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    if which == "game-empty":
        _ = save_path("", "save.json")
    elif which == "game-dot":
        _ = save_path(".", "save.json")
    elif which == "game-up":
        _ = save_path("..", "save.json")
    elif which == "game-slash":
        _ = save_path("my/game", "save.json")
    elif which == "file-empty":
        _ = save_path("my-game", "")
    elif which == "file-absolute":
        _ = save_path("my-game", "/etc/save.json")
    elif which == "file-folder":
        _ = save_path("my-game", "saves/")
    elif which == "file-up":
        _ = save_path("my-game", "saves/../../other.json")
    elif which == "file-dot":
        _ = save_path("my-game", ".")
    elif which == "file-in-dot":
        _ = save_path("my-game", "saves/.")
    elif which == "file-double-slash":
        _ = save_path("my-game", "saves//slot1.json")
