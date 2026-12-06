"""Files calls that stop at the program's call."""

from std.testing import TestSuite

from _stops import assert_stops


def test_save_path_game_names_one_folder() raises:
    for stop in [
        ("game-empty", '""'),
        ("game-dot", '"."'),
        ("game-up", '".."'),
        ("game-slash", '"my/game"'),
    ]:
        assert_stops(
            "stops_files.mojo",
            stop[0],
            String(
                (
                    'save_path: game must be a folder name, not empty, "." or'
                    ' "..", and without "/", got '
                ),
                stop[1],
            ),
        )


def test_save_path_file_stays_inside_the_folder() raises:
    for stop in [
        ("file-empty", '""'),
        ("file-absolute", '"/etc/save.json"'),
        ("file-folder", '"saves/"'),
        ("file-up", '"saves/../../other.json"'),
        ("file-dot", '"."'),
        ("file-in-dot", '"saves/."'),
        ("file-double-slash", '"saves//slot1.json"'),
    ]:
        assert_stops(
            "stops_files.mojo",
            stop[0],
            String(
                (
                    "save_path: file must be a relative path to a file, its"
                    ' parts separated by single "/" and none of them "." or'
                    ' "..", got '
                ),
                stop[1],
            ),
        )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
