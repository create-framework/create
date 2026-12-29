"""Reading and writing whole files through the path leaf."""

from std.ffi import external_call
from std.os import makedirs, remove, rmdir, stat
from std.os.path import exists, isdir, islink
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)

from _saves import partial_files
from create._path import (
    _partial_file,
    _read_text_file,
    _rename,
    _replace_with_partial,
    _sort_names,
    _sorted_names,
    _write_text_file,
)

comptime _FOLDER = "/tmp/create_test_path"


def _fresh(name: String) raises -> String:
    """A path in this file's scratch folder, with nothing at it."""
    makedirs(_FOLDER, exist_ok=True)
    var path = String(_FOLDER, "/", name)
    if exists(path) or islink(path):
        remove(path)
    return path


def _link(target: String, link: String):
    """Make `link` a symbolic link holding `target`."""
    var target_name = target.copy()
    var link_name = link.copy()
    _ = external_call["symlink", Int32](
        target_name.as_c_string_span().ptr(), link_name.as_c_string_span().ptr()
    )
    _ = target_name^
    _ = link_name^


def test_a_write_reads_back() raises -> None:
    var path = _fresh("new.txt")
    _write_text_file(path, "hello")
    assert_equal(_read_text_file(path), "hello")


def test_a_write_replaces_the_old_file() raises -> None:
    var path = _fresh("replaced.txt")
    _write_text_file(path, "a longer first version")
    _write_text_file(path, "short")
    assert_equal(_read_text_file(path), "short")


def test_a_write_leaves_no_temporary_file() raises -> None:
    var path = _fresh("tidy.txt")
    _write_text_file(path, "hello")
    assert_equal(len(partial_files(path)), 0)


def test_a_failed_open_names_the_file_not_the_temporary_one() raises -> None:
    # A name can be 255 bytes long at most, and the temporary file's is longer.
    var path = _fresh("long" * 62)
    try:
        _write_text_file(path, "hello")
    except e:
        assert_equal(
            String(e),
            String("cannot open the file (file name too long): ", path),
        )
        return
    raise Error("the write didn't raise")


def test_a_write_creates_missing_folders() raises -> None:
    var path = String(_FOLDER, "/new_folder/inner/file.txt")
    if exists(path):
        remove(path)
    _write_text_file(path, "hello")
    assert_equal(_read_text_file(path), "hello")


def test_a_folder_that_cant_be_created_raises() raises -> None:
    # A file can't hold another file.
    var parent = _fresh("parent.txt")
    _write_text_file(parent, "a file, not a folder")
    try:
        _write_text_file(parent + "/file.txt", "hello")
    except e:
        assert_equal(
            String(e),
            String("cannot create the folder (file exists): ", parent),
        )
        return
    raise Error("the write didn't raise")


def test_a_write_keeps_the_permissions() raises -> None:
    var path = _fresh("permissions.txt")
    _write_text_file(path, "old")
    _ = external_call["chmod", Int32](
        path.as_c_string_span().ptr(), UInt32(0o600)
    )
    _write_text_file(path, "new")
    assert_equal(stat(path).st_mode & 0o777, 0o600)


def test_a_write_through_a_link_keeps_the_link() raises -> None:
    var target = _fresh("link_target.txt")
    var link = _fresh("link.txt")
    _write_text_file(target, "old")
    _link(target, link)
    _write_text_file(link, "new")
    assert_true(islink(link), "the link is still a link")
    assert_equal(_read_text_file(target), "new")


def test_a_write_through_a_link_to_a_missing_file_creates_it() raises -> None:
    # Two links, the first relative, to a file in a folder not there either.
    var folder = String(_FOLDER, "/linked_folder")
    var target = folder + "/file.txt"
    if exists(target):
        remove(target)
        rmdir(folder)
    var first = _fresh("first_link.txt")
    var second = _fresh("second_link.txt")
    _link("second_link.txt", first)
    _link(target, second)
    _write_text_file(first, "new")
    assert_true(islink(first), "the first link is still a link")
    assert_true(islink(second), "the second link is still a link")
    assert_equal(_read_text_file(target), "new")


def test_a_write_through_a_loop_of_links_raises() raises -> None:
    var path = _fresh("loop.txt")
    _link("loop.txt", path)
    with assert_raises(contains="too many levels of symbolic links"):
        _write_text_file(path, "hello")
    assert_true(islink(path), "the link is still a link")


def test_two_writes_at_once_leave_one_of_them_whole() raises -> None:
    var path = _fresh("shared.txt")
    var first = _partial_file(path)
    var second = _partial_file(path)
    with open(first.path, "w") as file:
        file.write("the first, longer text")
    with open(second.path, "w") as file:
        file.write("the second")
    _replace_with_partial(path, first)
    assert_equal(_read_text_file(path), "the first, longer text")
    _replace_with_partial(path, second)
    assert_equal(_read_text_file(path), "the second")


def test_a_write_to_a_folders_path_creates_no_folder() raises -> None:
    var folder = String(_FOLDER, "/stray")
    for ending in ["/", "/.", "/inner/.."]:
        var path = folder + ending
        with assert_raises(
            contains=String("cannot open the file (is a directory): ", path)
        ):
            _write_text_file(path, "hello")
        assert_false(exists(folder), "no folder is left")


def test_a_failed_replace_keeps_what_was_there() raises -> None:
    # A folder can't be replaced by a file, so the rename fails.
    var path = _fresh("folder")
    if not isdir(path):
        makedirs(path)
    try:
        _write_text_file(path, "hello")
    except e:
        assert_equal(
            String(e),
            String("cannot replace the file (is a directory): ", path),
        )
        assert_true(isdir(path), "the folder is still there")
        assert_equal(len(partial_files(path)), 0)
        rmdir(path)
        return
    raise Error("the write didn't raise")


def test_rename_moves_a_file_over_another() raises -> None:
    var source = _fresh("source.txt")
    var target = _fresh("target.txt")
    _write_text_file(source, "new")
    _write_text_file(target, "old")
    _rename(source, target)
    assert_false(exists(source))
    assert_equal(_read_text_file(target), "new")


def _sorted(var names: List[String]) -> List[String]:
    _sort_names(names)
    return names^


def test_numbers_sort_by_value() raises -> None:
    assert_equal(
        _sorted(["f_10.png", "f_2.png", "f_1.png"]),
        ["f_1.png", "f_2.png", "f_10.png"],
    )


def test_names_sort_by_their_text_before_their_numbers() raises -> None:
    assert_equal(
        _sorted(["walk_1.png", "run_2.png", "run_10.png", "idle.png"]),
        ["idle.png", "run_2.png", "run_10.png", "walk_1.png"],
    )


def test_numbers_inside_a_name_sort_by_value() raises -> None:
    assert_equal(_sorted(["v10_a", "v9_b", "v9_a"]), ["v9_a", "v9_b", "v10_a"])


def test_leading_zeros_dont_change_a_number() raises -> None:
    assert_equal(
        _sorted(["10.png", "007.png", "8.png"]), ["007.png", "8.png", "10.png"]
    )


def test_a_shorter_name_comes_first() raises -> None:
    assert_equal(_sorted(["level_1b", "level_1"]), ["level_1", "level_1b"])


def test_sorted_names_lists_a_folder_in_natural_order() raises -> None:
    var folder = String(_FOLDER, "/listed")
    makedirs(folder, exist_ok=True)
    for name in ["frame_10.txt", "frame_2.txt", "frame_1.txt"]:
        _write_text_file(String(folder, "/", name), "")
    assert_equal(
        _sorted_names(folder), ["frame_1.txt", "frame_2.txt", "frame_10.txt"]
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
