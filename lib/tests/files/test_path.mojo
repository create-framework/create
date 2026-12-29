"""Resolving a relative path against the calling source file."""

from std.os import remove
from std.testing import TestSuite, assert_equal, assert_true

from std.os.path import exists

from create import *

import _loads


def test_a_relative_path_resolves_against_this_file() raises -> None:
    var path = source_path("x.png")
    assert_true(path.startswith("/"), path)
    assert_true(path.endswith("/tests/files/x.png"), path)


def test_an_absolute_path_is_kept() raises -> None:
    assert_equal(source_path("/tmp/x.png"), "/tmp/x.png")


def _resolved_in_a_helper() -> String:
    return source_path("y.png")


def test_a_helper_resolves_against_its_own_file() raises -> None:
    assert_equal(_resolved_in_a_helper(), source_path("y.png"))


def test_a_loader_resolves_against_its_caller() raises -> None:
    var relative = JSON.load("../fixtures/data/config.json")
    var resolved = JSON.load(source_path("../fixtures/data/config.json"))
    assert_equal(String(relative), String(resolved))


def test_a_saver_resolves_against_its_caller() raises -> None:
    var path = "test_path_saved.json"
    JSON.parse('{"a": 1}').save(path)
    var back = JSON.load(source_path(path))
    remove(source_path(path))
    assert_equal(String(back), '{"a":1}')


# The helpers in lib/tests/_loads.mojo name their files relative to lib/tests/, and
# these load the same files relative to lib/tests/files, so each pair agrees only
# when a path resolves against the file that makes the call.


def test_each_loader_resolves_against_the_file_that_calls_it() raises -> None:
    var image = Image.load(source_path("../fixtures/test_2x2.png"))
    assert_equal(_loads.image().width(), image.width())
    var animation = Animation.from_folder(source_path("../fixtures/anim"))
    assert_equal(_loads.animation().frame_count(), animation.frame_count())
    # A font prints the path it opened: absolute, from lib/tests/.
    var here = source_path("")  # lib/tests/files/
    var tests = String(here[byte = : here.rfind("/files/").value() + 1])
    var face = tests + "fixtures/fonts/RobotoFlex-slnt.ttf"
    assert_equal(
        String(_loads.font()), String(Font.load(face, italic_path=face))
    )
    var sound = Sound.load(source_path("../fixtures/tone.wav"))
    assert_equal(_loads.sound().frame_count(), sound.frame_count())
    var table = Table.load(source_path("../fixtures/data/scores.csv"))
    assert_equal(_loads.table().row_count(), table.row_count())
    var json = JSON.load(source_path("../fixtures/data/config.json"))
    assert_equal(String(_loads.json()), String(json))


def test_each_saver_resolves_against_the_file_that_calls_it() raises -> None:
    var table = Table.load(source_path("../fixtures/data/scores.csv"))
    _loads.save_table(table, "test_path_saved.csv")
    var json = JSON.parse('{"a": 1}')
    _loads.save_json(json, "test_path_saved.json")
    var canvas = Canvas(4, 4)
    _loads.save_image(canvas, "test_path_saved.png")
    for name in [
        "test_path_saved.csv",
        "test_path_saved.json",
        "test_path_saved.png",
    ]:
        var path = source_path(String("../", name))
        assert_true(exists(path), path)
        remove(path)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
