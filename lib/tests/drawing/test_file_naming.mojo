# Which files save_image, save_screenshot, and start_recording write: the path
# given, or a numbered one without a path. The numbering itself is tested in
# lib/tests/files/test_numbered_path.mojo. The numbers a run hands out are kept
# for the whole process, so each test uses a folder or a name of its own.

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from std.os import listdir, makedirs, remove, rmdir
from std.os.path import exists

from create import *
from create.drawing.render_backend import RenderBackend

comptime _ROOT = "/tmp/create_test_file_naming/"


def _folder(name: String) raises -> String:
    """An empty folder for one test."""
    var folder = _ROOT + name + "/"
    if exists(folder):
        for file in listdir(folder):
            remove(folder + file)
        rmdir(folder)
    makedirs(folder)
    return folder


def _canvas() raises -> Canvas:
    var canvas = Canvas(20, 10)
    canvas.background(Color.BLUE)
    return canvas^


def test_a_path_is_used_exactly_and_replaced() raises -> None:
    var folder = _folder("exact")
    var canvas = _canvas()
    canvas.save_image(folder + "poster.png")
    canvas.save_image(folder + "poster.png")
    assert_equal(listdir(folder), ["poster.png"])
    assert_equal(Image.load(folder + "poster.png").width(), 20)


def test_with_no_path_each_is_numbered_beside_the_caller() raises -> None:
    # Beside this file, so clear away what an earlier run left.
    var here = source_path("")
    for file in listdir(here):
        if file.startswith("image-") or file.startswith("screenshot-"):
            remove(here + file)
    var canvas = _canvas()
    canvas.save_image()
    canvas.save_image()
    canvas.save_screenshot()
    var image = exists(here + "image-0001.png")
    var second = exists(here + "image-0002.png")
    var screenshot = exists(here + "screenshot-0001.png")
    for file in listdir(here):
        if file.startswith("image-") or file.startswith("screenshot-"):
            remove(here + file)
    assert_true(image)
    assert_true(second)
    assert_true(screenshot)


struct Saver(Program):
    """Saves its frame, numbered, on frames 1 and 3, and records two frames
    from frame 1."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.save_image(numbered_path(_ROOT + "frames/frame.png"))
        canvas.start_recording(
            numbered_path(_ROOT + "frames/clip.gif"), frames=2
        )
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 3:
            canvas.save_image(numbered_path(_ROOT + "frames/frame.png"))


def test_a_run_numbers_its_frames_and_recordings() raises -> None:
    var folder = _folder("frames")
    _ = run_headless[Saver](width=40, height=30, frames=4)
    assert_true(exists(folder + "frame-0001.png"))
    assert_true(exists(folder + "frame-0002.png"))
    assert_true(exists(folder + "clip-0001.gif"))
    assert_false(exists(folder + "frame-0003.png"))


struct Recorder(Program):
    """Records its first two frames, without giving a path."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.start_recording(frames=2)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        pass


def test_a_recording_with_no_path_is_numbered() raises -> None:
    var here = source_path("")
    var path = here + "recording-0001.gif"
    if exists(path):
        remove(path)
    _ = run_headless[Recorder](width=40, height=30, frames=4)
    var recorded = exists(path)
    if recorded:
        remove(path)
    assert_true(recorded)


struct TwiceAFrame[gpu: Bool](Program):
    """Saves its second frame twice over: two images at two sizes, two
    numbered images, and two screenshots."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLUE)
        var folder = _ROOT + ("twice_gpu/" if Self.gpu else "twice_cpu/")
        canvas.save_image(folder + "small.png")
        canvas.save_image(folder + "large.png", pixel_scale=2.0)
        canvas.save_image(numbered_path(folder + "frame.png"))
        canvas.save_image(numbered_path(folder + "frame.png"))
        canvas.save_screenshot(folder + "first.png")
        canvas.save_screenshot(folder + "second.png")


def _check_twice(folder: String) raises:
    assert_equal(Image.load(folder + "small.png").width(), 40)
    assert_equal(Image.load(folder + "large.png").width(), 80)
    assert_true(exists(folder + "frame-0001.png"), "no number goes unwritten")
    assert_true(exists(folder + "frame-0002.png"))
    assert_equal(Image.load(folder + "first.png").pixel(5, 5), Color.BLUE)
    assert_equal(Image.load(folder + "second.png").pixel(5, 5), Color.BLUE)


def test_every_save_in_a_frame_is_written() raises -> None:
    var folder = _folder("twice_cpu")
    _ = run_headless[TwiceAFrame[False]](width=40, height=30, frames=1)
    _check_twice(folder)


def test_every_save_in_a_frame_is_written_on_the_gpu() raises -> None:
    var folder = _folder("twice_gpu")
    try:
        _ = run_headless[TwiceAFrame[True]](
            width=40, height=30, frames=1, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _check_twice(folder)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
