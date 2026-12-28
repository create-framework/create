"""Numbering a path. The numbers a run hands out are kept for the whole
process, so each test uses a folder or a name of its own."""

from std.os import listdir, makedirs, remove, rmdir, symlink
from std.os.path import exists, islink
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *

comptime _ROOT = "/tmp/create_test_numbered_path/"


def _folder(name: String) raises -> String:
    """An empty folder for one test."""
    var folder = _ROOT + name + "/"
    if exists(folder):
        for file in listdir(folder):
            remove(folder + file)
        rmdir(folder)
    makedirs(folder)
    return folder


def test_each_call_gives_the_next_number() raises -> None:
    var folder = _folder("count")
    assert_equal(numbered_path(folder + "a.txt"), folder + "a-0001.txt")
    # Nothing was saved, and the number is used up all the same.
    assert_equal(numbered_path(folder + "a.txt"), folder + "a-0002.txt")
    assert_equal(numbered_path(folder + "b.txt"), folder + "b-0001.txt")
    assert_equal(len(listdir(folder)), 0, "it creates no file")


def test_it_carries_on_after_the_highest_in_the_folder() raises -> None:
    var folder = _folder("carry_on")
    save_text(folder + "shot-0003.png", "")
    save_text(folder + "shot-0007.png", "")
    save_text(folder + "shot-12345678901.png", "")  # too long for a number
    save_text(folder + "shot-0099.gif", "")  # another extension
    save_text(folder + "shot-final.png", "")
    save_text(folder + "other-0042.png", "")
    assert_equal(numbered_path(folder + "shot.png"), folder + "shot-0008.png")


def test_numbers_grow_past_four_digits() raises -> None:
    var folder = _folder("wide")
    save_text(folder + "big-9999.png", "")
    assert_equal(numbered_path(folder + "big.png"), folder + "big-10000.png")


def test_a_name_without_an_extension_is_numbered_at_its_end() raises -> None:
    var folder = _folder("bare.d")
    assert_equal(numbered_path(folder + "take"), folder + "take-0001")
    assert_equal(numbered_path(folder + ".hidden"), folder + ".hidden-0001")


def test_a_missing_folder_starts_from_one_and_stays_missing() raises -> None:
    var folder = _ROOT + "missing/"
    assert_equal(numbered_path(folder + "a.txt"), folder + "a-0001.txt")
    assert_false(exists(folder))


def test_every_spelling_of_a_folder_shares_one_count() raises -> None:
    var folder = _folder("spelling")
    var other = _ROOT + "spelling/../spelling/./"
    var doubled = _ROOT + "/spelling//"
    assert_equal(numbered_path(folder + "a.txt"), folder + "a-0001.txt")
    assert_equal(numbered_path(other + "a.txt"), other + "a-0002.txt")
    assert_equal(numbered_path(doubled + "a.txt"), doubled + "a-0003.txt")
    assert_equal(numbered_path(folder + "a.txt"), folder + "a-0004.txt")


def test_a_link_to_a_folder_shares_its_count() raises -> None:
    var folder = _folder("linked")
    var link = _ROOT + "link"
    if islink(link):
        remove(link)
    symlink(_ROOT + "linked", link)
    assert_equal(numbered_path(folder + "a.txt"), folder + "a-0001.txt")
    assert_equal(numbered_path(link + "/a.txt"), link + "/a-0002.txt")
    # A folder still to be created is counted the same once it is there.
    var made = link + "/made/../made/"
    assert_equal(numbered_path(made + "a.txt"), made + "a-0001.txt")
    makedirs(folder + "made")
    var direct = folder + "made/"
    assert_equal(numbered_path(direct + "a.txt"), direct + "a-0002.txt")
    rmdir(folder + "made")
    remove(link)


def test_a_relative_path_is_beside_the_caller() raises -> None:
    assert_equal(
        numbered_path("no_such_folder/take.wav"),
        source_path("no_such_folder/take-0001.wav"),
    )


def test_asset_saves_take_it() raises -> None:
    var folder = _folder("assets")
    for _ in range(2):
        JSON.parse("[1]").save(numbered_path(folder + "level.json"))
    assert_true(exists(folder + "level-0001.json"))
    assert_true(exists(folder + "level-0002.json"))
    assert_false(exists(folder + "level.json"))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
