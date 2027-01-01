"""`canvas.save_svg` as a program calls it: which file it writes, what of the
frame is in it, and when. What each command is written as is
`test_svg_writer.mojo`'s."""

from std.os import listdir, makedirs, remove, rmdir
from std.os.path import exists
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)

from create import *
from create.data import XML

comptime _ROOT = "/tmp/create_test_save_svg/"


def _folder(name: String) raises -> String:
    """An empty folder for one test."""
    var folder = _ROOT + name + "/"
    if exists(folder):
        for file in listdir(folder):
            remove(folder + file)
        rmdir(folder)
    makedirs(folder)
    return folder


struct Saves(Program):
    """Saves twice in one frame: before and after its second circle."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var folder = _ROOT + "saves/"
        canvas.background(Color.WHITE)
        canvas.fill(Color.RED)
        canvas.circle((0, 0), 10)
        canvas.save_svg(folder + "one.svg")
        canvas.circle((20, 0), 10)
        canvas.save_svg(folder + "two.svg")
        canvas.save_svg(numbered_path(folder + "two.svg"))
        canvas.save_svg(
            Rectangle((20, 0), 24.5, 30), folder + "region.svg", True
        )
        canvas.save_svg()  # beside this file


def test_it_writes_what_is_drawn_when_it_is_called() raises -> None:
    var folder = _folder("saves")
    var beside = source_path("image-0001.svg")
    var image = run_headless[Saves](width=100, height=60)
    assert_equal(image.pixel(70, 30), Color.RED, "drawing goes on after it")

    var one = XML.load(folder + "one.svg")
    assert_equal(one.string("viewBox"), "0 0 100 60")
    assert_equal(len(one.children()), 2, "a background and a circle")
    assert_equal(len(XML.load(folder + "two.svg").children()), 3)
    assert_true(exists(folder + "two-0001.svg"))

    var region = XML.load(folder + "region.svg")
    assert_equal(region.string("width"), "24.5")
    assert_equal(region.string("viewBox"), "0 0 24.5 30")
    assert_equal(region.children()[0].name(), "circle", "no background")
    assert_equal(region.children()[1].string("cx"), "12.25")

    assert_true(exists(beside), beside)
    remove(beside)


struct IntoNoFolder(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.save_svg(_ROOT + "not/there.svg")


def test_a_missing_folder_raises() raises -> None:
    with assert_raises(
        contains=(
            "Canvas.save_svg: cannot open the file (no such file or"
            " directory): /tmp/create_test_save_svg/not/there.svg"
        )
    ):
        _ = run_headless[IntoNoFolder](width=100, height=60)
    assert_false(exists(_ROOT + "not"))


struct Trail(Program):
    """One circle a frame, over what the last frame left."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.disable_stroke()

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var frame = app.time.frame_count()
        if frame == 1:
            canvas.background(Color.WHITE)
        canvas.fill(Color.BLUE)
        canvas.circle((Float64(frame) * 20 - 40, 0), 8)
        if frame == 2:
            var folder = _ROOT + "trail/"
            canvas.save_svg(folder + "whole.svg")
            canvas.save_svg(folder + "alone.svg", transparent=True)


def test_the_last_frame_is_embedded_with_the_autoclear_off() raises -> None:
    var folder = _folder("trail")
    _ = run_headless[Trail](width=100, height=60, frames=2)
    var whole = XML.load(folder + "whole.svg").children()
    assert_equal(len(whole), 2)
    assert_equal(whole[0].name(), "image", "the first frame's pixels")
    assert_equal(whole[0].float("width"), 100)
    assert_equal(whole[1].name(), "circle")
    assert_equal(whole[1].string("cx"), "50")

    var alone = XML.load(folder + "alone.svg").children()
    assert_equal(len(alone), 1)
    assert_equal(alone[0].name(), "circle")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
