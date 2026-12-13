"""The per-user folder for saves and settings."""

from std.os import makedirs, setenv, unsetenv
from std.os.path import isdir
from std.sys.info import CompilationTarget
from std.testing import TestSuite, assert_equal, assert_true

from create import *

comptime _FOLDER = "/tmp/create_test_save_path"


def _data_home(name: String) raises -> String:
    """Point the save folder at a fresh scratch folder, and return it."""
    var folder = String(_FOLDER, "/", name)
    _ = setenv("XDG_DATA_HOME", folder)
    _ = setenv("HOME", folder)
    comptime if CompilationTarget.is_macos():
        return folder + "/Library/Application Support"
    else:
        return folder


def test_the_path_is_the_file_in_the_games_folder() raises -> None:
    var data = _data_home("plain")
    var path = save_path("my-game", "save.json")
    assert_equal(path, data + "/my-game/save.json")
    assert_true(isdir(data + "/my-game"), "the folder is created")


def test_folders_in_the_file_name_are_created() raises -> None:
    var data = _data_home("nested")
    var path = save_path("my-game", "saves/slot1.json")
    assert_equal(path, data + "/my-game/saves/slot1.json")
    assert_true(isdir(data + "/my-game/saves"))


def test_the_path_works_with_a_saver_and_a_loader() raises -> None:
    _ = _data_home("round_trip")
    save_text(save_path("my-game", "settings.txt"), "volume=7")
    assert_equal(load_text(save_path("my-game", "settings.txt")), "volume=7")


def test_without_xdg_data_home_it_is_under_the_home_folder() raises -> None:
    comptime if CompilationTarget.is_macos():
        return  # macOS has no XDG_DATA_HOME
    var home = String(_FOLDER, "/home")
    _ = setenv("HOME", home)
    _ = unsetenv("XDG_DATA_HOME")
    assert_equal(
        save_path("my-game", "save.json"),
        home + "/.local/share/my-game/save.json",
    )


def test_a_relative_xdg_data_home_is_ignored() raises -> None:
    comptime if CompilationTarget.is_macos():
        return
    var home = String(_FOLDER, "/home")
    _ = setenv("HOME", home)
    _ = setenv("XDG_DATA_HOME", "relative/data")
    assert_equal(
        save_path("my-game", "save.json"),
        home + "/.local/share/my-game/save.json",
    )


def test_without_a_home_folder_it_raises() raises -> None:
    _ = unsetenv("XDG_DATA_HOME")
    _ = unsetenv("HOME")
    try:
        _ = save_path("my-game", "save.json")
    except e:
        assert_equal(
            String(e),
            "save_path: cannot find the home folder: HOME is not set",
        )
        return
    raise Error("save_path didn't raise without a home folder")


def test_a_relative_home_folder_raises() raises -> None:
    _ = unsetenv("XDG_DATA_HOME")
    _ = setenv("HOME", "relative/home")
    try:
        _ = save_path("my-game", "save.json")
    except e:
        assert_equal(
            String(e),
            (
                "save_path: cannot find the home folder: HOME is not an"
                " absolute path: relative/home"
            ),
        )
        return
    raise Error("save_path didn't raise for a relative home folder")


def test_a_folder_that_cant_be_created_raises() raises -> None:
    # A file where the data folder should be.
    makedirs(_FOLDER, exist_ok=True)
    var blocked = String(_FOLDER, "/blocked")
    save_text(blocked, "a file, not a folder")
    _ = setenv("XDG_DATA_HOME", blocked)
    _ = setenv("HOME", blocked)
    try:
        _ = save_path("my-game", "save.json")
    except e:
        var message = String(e)
        assert_true(
            message.startswith(
                "save_path: cannot create the folder (not a directory): "
            ),
            message,
        )
        return
    raise Error("save_path didn't raise for a folder it can't create")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
