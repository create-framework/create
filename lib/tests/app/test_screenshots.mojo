# `Window.save_screenshot`: the whole frame as the window shows it, written once
# `update` returns, and where a failure to write is raised. The windowed test
# runs on SDL's dummy driver, which this file's `main` picks, so no window opens
# on the desktop. test_gpu_capture.mojo tests one of a frame the GPU draws.

from std.os import listdir, makedirs, remove, setenv
from std.os.path import exists
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)

from create import *

comptime _ROOT = "/tmp/create_test_screenshots/"


def _folder(name: String) raises -> String:
    """An empty folder for one test."""
    var folder = _ROOT + name + "/"
    makedirs(folder, exist_ok=True)
    for file in listdir(folder):
        remove(folder + file)
    return folder


def _scene(mut canvas: Canvas):
    """A black ground with a 20x20 red square on the origin."""
    canvas.background(Color.BLACK)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    canvas.rectangle((0, 0), 20, 20)


struct BlueBars(Program):
    """Asks for a screenshot before it draws, and colours the bars after."""

    def __init__(out self, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut canvas: Canvas) raises:
        Window.main().save_screenshot(_ROOT + "bars/shot.png")
        canvas.save_image(_ROOT + "bars/image.png")
        _scene(canvas)
        Window.main().set_letterbox_color(Color.BLUE)


def test_it_holds_the_whole_frame_with_the_bars() raises -> None:
    var folder = _folder("bars")
    var last = run_headless[BlueBars](200, 100, window_size=(640, 480))
    var shot = Image.load(folder + "shot.png")
    # The window's pixels, not the design's.
    assert_equal(shot.width(), 640)
    assert_equal(shot.height(), 480)
    assert_equal(shot.pixel(320, 240), Color.RED)
    assert_equal(shot.pixel(320, 100), Color.BLACK)
    assert_equal(shot.pixel(320, 5), Color.BLUE)
    assert_equal(shot.pixel(320, 474), Color.BLUE)
    for y in range(480):
        for x in range(640):
            assert_equal(shot.pixel(x, y), last.pixel(x, y))
    # The canvas's save holds what was drawn before it, at the design size.
    var image = Image.load(folder + "image.png")
    assert_equal(image.width(), 200)
    assert_true(image.pixel(100, 50) != Color.RED)


struct AddsASquare(Program):
    """Keeps what earlier frames drew, and draws one square a frame."""

    def __init__(out self, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.disable_stroke()

    def update(mut self, mut canvas: Canvas) raises:
        canvas.fill(Color.RED if Time.frame_count() == 1 else Color.GREEN)
        canvas.rectangle((-20 if Time.frame_count() == 1 else 20, 0), 20, 20)
        if Time.frame_count() == 2:
            Window.main().save_screenshot(_ROOT + "kept_drawing/shot.png")


def test_with_the_autoclear_off_it_has_what_earlier_frames_drew() raises -> (
    None
):
    var folder = _folder("kept_drawing")
    _ = run_headless[AddsASquare](100, 100, frames=2)
    var shot = Image.load(folder + "shot.png")
    assert_equal(shot.pixel(30, 50), Color.RED)
    assert_equal(shot.pixel(70, 50), Color.GREEN)


struct StillPicture(Program):
    """Asks for a screenshot of the picture that `__init__` draws."""

    def __init__(out self, mut canvas: Canvas) raises:
        Window.main().save_screenshot(_ROOT + "still/shot.png")
        _scene(canvas)


def test_init_can_ask_for_the_first_frame() raises -> None:
    var folder = _folder("still")
    _ = run_headless[StillPicture](100, 100)
    var shot = Image.load(folder + "shot.png")
    assert_equal(shot.pixel(50, 50), Color.RED)


struct DrawsOnlyOnce(Program):
    """Draws its first frames, then only asks for a screenshot, in a frame
    that keeps the last image."""

    def __init__(out self, mut canvas: Canvas) raises:
        Time.set_frame_mode(FrameMode.ON_DEMAND)

    def update(mut self, mut canvas: Canvas) raises:
        # The first frames, in case the window settles its size after one.
        if Time.frame_count() < 5:
            _scene(canvas)
        else:
            Window.main().save_screenshot(_ROOT + "on_demand/shot.png")
            Window.main().close()


def test_a_frame_that_draws_nothing_saves_the_last_image() raises -> None:
    var folder = _folder("on_demand")
    run[DrawsOnlyOnce](
        "On demand",
        # A frame limit, so no frame waits for an event.
        RunSettings(
            width=100, height=100, frames=10, backend=RenderBackend.CPU
        ),
        command_line=False,
    )
    var shot = Image.load(folder + "shot.png")
    assert_equal(shot.pixel(50, 50), Color.RED)
    assert_equal(shot.pixel(5, 5), Color.BLACK)


struct Numbered(Program):
    """Asks for two numbered screenshots in one frame."""

    def __init__(out self, mut canvas: Canvas) raises:
        canvas.background(Color.BLUE)
        for _ in range(2):
            Window.main().save_screenshot(
                _ROOT + "numbered/shot.png", naming=FileNaming.NUMBERED
            )


def test_every_one_asked_for_in_a_frame_is_written() raises -> None:
    var folder = _folder("numbered")
    _ = run_headless[Numbered](20, 20)
    for name in ["shot-0001.png", "shot-0002.png"]:
        assert_equal(Image.load(folder + name).pixel(10, 10), Color.BLUE)


struct Unnamed(Program):
    def __init__(out self, mut canvas: Canvas) raises:
        canvas.background(Color.BLUE)
        Window.main().save_screenshot()


def test_with_no_path_it_is_numbered_beside_the_caller() raises -> None:
    # Beside this file, so clear away what an earlier run left.
    var here = source_path("")
    for file in listdir(here):
        if file.startswith("screenshot-"):
            remove(here + file)
    _ = run_headless[Unnamed](20, 20)
    var written = exists(here + "screenshot-0001.png")
    if written:
        remove(here + "screenshot-0001.png")
    assert_true(written)


struct Fails[at_the_call: Bool](Program):
    """Asks for a screenshot that can't be written, in its first frame, and
    for one that can in its third. Paints green once an error has reached
    it."""

    var caught: Int
    """The frame an error was raised in, 0 before one is."""

    def __init__(out self, mut canvas: Canvas) raises:
        self.caught = 0

    def update(mut self, mut canvas: Canvas) raises:
        try:
            if Time.frame_count() == 1:
                # A folder that doesn't exist, or a folder's own name.
                Window.main().save_screenshot(
                    _ROOT
                    + ("missing/shot.png" if Self.at_the_call else "fails")
                )
            elif Time.frame_count() == 3:
                Window.main().save_screenshot(_ROOT + "fails/shot.png")
        except e:
            assert_true(
                String(e).startswith("Window.save_screenshot: cannot write"),
                String(e),
            )
            self.caught = Time.frame_count()
        canvas.background(Color(UInt8(self.caught), 0, 0))


def test_a_missing_folder_raises_at_the_call() raises -> None:
    var folder = _folder("fails")
    var last = run_headless[Fails[True]](20, 20, frames=4)
    assert_equal(last.pixel(10, 10), Color(1, 0, 0))
    assert_true(exists(folder + "shot.png"))


def test_a_failure_to_write_is_raised_by_the_next_call() raises -> None:
    var folder = _folder("fails")
    var last = run_headless[Fails[False]](20, 20, frames=4)
    assert_equal(last.pixel(10, 10), Color(3, 0, 0))
    assert_false(exists(folder + "shot.png"), "the call that raised saves none")


def test_a_failure_no_call_reported_is_raised_at_the_end() raises -> None:
    _ = _folder("fails")
    with assert_raises(contains="Window.save_screenshot: cannot write the PNG"):
        _ = run_headless[Fails[False]](20, 20, frames=2)


def main() raises:
    _ = setenv("SDL_VIDEODRIVER", "dummy", True)
    TestSuite.discover_tests[__functions_in_module()]().run()
