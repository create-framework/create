"""Loading and saving text."""

from std.os import makedirs, remove
from std.os.path import exists
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from _saves import partial_files
from create import *

comptime _FOLDER = "/tmp/create_test_text"


def _fresh(name: String) raises -> String:
    """A path in this file's scratch folder, with nothing at it."""
    makedirs(_FOLDER, exist_ok=True)
    var path = String(_FOLDER, "/", name)
    if exists(path):
        remove(path)
    return path


def test_saved_text_loads_back() raises -> None:
    var path = _fresh("round_trip.txt")
    save_text(path, "first line\nsecond line, é\n")
    assert_equal(load_text(path), "first line\nsecond line, é\n")


def test_a_save_replaces_the_file() raises -> None:
    var path = _fresh("replaced.txt")
    save_text(path, "a longer first version")
    save_text(path, "short")
    assert_equal(load_text(path), "short")
    assert_equal(len(partial_files(path)), 0)


def test_a_relative_path_resolves_against_this_file() raises -> None:
    save_text("test_text_saved.txt", "beside the test")
    var path = source_path("test_text_saved.txt")
    assert_true(exists(path), path)
    assert_equal(load_text("test_text_saved.txt"), "beside the test")
    remove(path)


def test_loading_a_missing_file_raises_naming_it() raises -> None:
    var path = _fresh("missing.txt")
    try:
        _ = load_text(path)
    except e:
        assert_equal(
            String(e),
            String(
                "load_text: cannot open the file (no such file or directory): ",
                path,
            ),
        )
        return
    raise Error("loading a missing file didn't raise")


def test_a_save_creates_missing_folders() raises -> None:
    var path = String(_FOLDER, "/missing/notes.txt")
    if exists(path):
        remove(path)
    save_text(path, "hello")
    assert_equal(load_text(path), "hello")


def test_saving_where_a_folder_cant_go_raises_naming_it() raises -> None:
    # A file can't hold a folder.
    var parent = _fresh("parent.txt")
    save_text(parent, "a file, not a folder")
    try:
        save_text(parent + "/inner/file.txt", "hello")
    except e:
        var message = String(e)
        assert_true(
            message.startswith("save_text: cannot create the folder"), message
        )
        assert_true(message.endswith(": " + parent + "/inner"), message)
        return
    raise Error("saving inside a file didn't raise")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
