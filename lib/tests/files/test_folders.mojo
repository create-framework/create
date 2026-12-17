"""Listing, creating, and checking folders."""

from std.os import makedirs, remove, rmdir
from std.os.path import exists, isdir
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *

comptime _FOLDER = "/tmp/create_test_folders"


def _folder_with(name: String, files: List[String]) raises -> String:
    """A scratch folder holding exactly `files`, each empty."""
    var folder = String(_FOLDER, "/", name)
    makedirs(folder, exist_ok=True)
    for entry in list_folder(folder):
        remove(entry)
    for file in files:
        save_text(String(folder, "/", file), "")
    return folder


def test_a_folder_lists_in_natural_order() raises -> None:
    var folder = _folder_with(
        "levels", ["level_10.txt", "level_2.txt", "level_1.txt"]
    )
    assert_equal(
        list_folder(folder),
        [
            folder + "/level_1.txt",
            folder + "/level_2.txt",
            folder + "/level_10.txt",
        ],
    )


def test_a_trailing_slash_doesnt_double_up() raises -> None:
    var folder = _folder_with("slash", ["a.txt"])
    assert_equal(list_folder(folder + "/"), [folder + "/a.txt"])


def test_an_empty_folder_lists_nothing() raises -> None:
    var folder = _folder_with("empty", [])
    assert_equal(len(list_folder(folder)), 0)


def test_a_relative_folder_resolves_against_this_file() raises -> None:
    var listed = list_folder("../fixtures/anim")
    assert_true(len(listed) > 0)
    assert_true(listed[0].startswith(source_path("../fixtures/anim/")))


def test_listing_a_missing_folder_raises() raises -> None:
    var folder = String(_FOLDER, "/missing")
    try:
        _ = list_folder(folder)
    except e:
        assert_equal(
            String(e), "list_folder: the folder doesn't exist: " + folder
        )
        return
    raise Error("listing a missing folder didn't raise")


def test_listing_a_file_raises() raises -> None:
    var folder = _folder_with("holds_a_file", ["file.txt"])
    var path = folder + "/file.txt"
    try:
        _ = list_folder(path)
    except e:
        assert_equal(
            String(e), "list_folder: the path is a file, not a folder: " + path
        )
        return
    raise Error("listing a file didn't raise")


def test_make_folder_makes_every_folder_on_the_way() raises -> None:
    var top = String(_FOLDER, "/made")
    var deepest = top + "/a/b"
    if exists(deepest):
        rmdir(deepest)
        rmdir(top + "/a")
    make_folder(deepest)
    assert_true(isdir(deepest))
    make_folder(deepest)  # already there: left as it is
    assert_true(isdir(deepest))


def test_make_folder_where_a_file_is_raises_naming_it() raises -> None:
    var folder = _folder_with("blocked", ["file.txt"])
    var path = folder + "/file.txt/inner"
    try:
        make_folder(path)
    except e:
        assert_equal(
            String(e),
            "make_folder: cannot create the folder (not a directory): " + path,
        )
        return
    raise Error("making a folder inside a file didn't raise")


def test_path_exists_sees_files_and_folders() raises -> None:
    var folder = _folder_with("exists", ["here.txt"])
    assert_true(path_exists(folder))
    assert_true(path_exists(folder + "/here.txt"))
    assert_false(path_exists(folder + "/not_here.txt"))


def test_path_exists_resolves_against_this_file() raises -> None:
    assert_true(path_exists("test_folders.mojo"))
    assert_false(path_exists("not_beside_this_test.mojo"))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
