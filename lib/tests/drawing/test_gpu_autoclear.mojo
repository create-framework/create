# The autoclear off on the GPU backend: a frame starts from the last one's
# pixels, as on the CPU, and a read with the autoclear off starts from the
# last frame too. Skips with no GPU device, same as the parity test.

from std.os import remove
from std.testing import TestSuite, assert_equal

from create import *
from create.app.headless import run_headless
from create.drawing.render_backend import RenderBackend


struct InkOnce(Program):
    """A red square in `__init__`, the autoclear off, and nothing after."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        with canvas.style(fill=Color.RED, stroke_enabled=False):
            canvas.rectangle((0, 0), 20, 20)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        pass


def test_a_frame_with_the_autoclear_off_keeps_the_last() raises -> None:
    for level in [Antialiasing.OFF, Antialiasing.MEDIUM]:
        var m: Image
        try:
            m = run_headless[InkOnce](
                width=64,
                height=64,
                frames=4,
                backend=RenderBackend.GPU,
                antialiasing=level,
            )
        except e:
            print("SKIP — no GPU device:", e)
            return
        assert_equal(m.pixel(32, 32), Color.RED, String(level))
        assert_equal(m.pixel(4, 4), Color.TRANSPARENT, String(level))


struct ReadsOnTop(Program):
    """Red in `__init__`, read there; nothing more in frame 1; a blue square
    in frame 2; frame 3 reads both back."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.background(Color.RED)
        _ = canvas.color_at((0, 0))
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 1:
            return
        if app.time.frame_count() == 2:
            assert_equal(canvas.color_at((0, 0)), Color.RED, "frame 2")
            with canvas.style(fill=Color.BLUE, stroke_enabled=False):
                canvas.rectangle((0, 0), 10, 10)
        else:
            assert_equal(canvas.color_at((0, 0)), Color.BLUE, "frame 3")
            assert_equal(canvas.color_at((20, 0)), Color.RED, "frame 3")


def test_a_read_with_the_autoclear_off_starts_from_the_last_frame() raises -> (
    None
):
    try:
        _ = run_headless[InkOnce](width=8, height=8, backend=RenderBackend.GPU)
    except e:
        print("SKIP — no GPU device:", e)
        return
    # Outside the `try`: the program's own assertions must fail the test.
    var m = run_headless[ReadsOnTop](
        width=64, height=32, frames=3, backend=RenderBackend.GPU
    )
    assert_equal(m.pixel(32, 16), Color.BLUE)
    assert_equal(m.pixel(4, 4), Color.RED)


struct ReadsLate(Program):
    """With the autoclear off, red and a blue square in frame 1, nothing in
    frame 2, and the program's first reads in frame 3."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 1:
            canvas.background(Color.RED)
            with canvas.style(fill=Color.BLUE, stroke_enabled=False):
                canvas.rectangle((-16, 8), 10, 10)
        elif app.time.frame_count() == 3:
            assert_equal(canvas.color_at((-16, 8)), Color.BLUE, "blue")
            assert_equal(canvas.color_at((16, -8)), Color.RED, "red")
            var shot = canvas.snapshot(Rectangle((-16, 8), 4, 4))
            assert_equal(shot.pixel(2, 2), Color.BLUE, "a snapshot")
            # A read after more is drawn starts from the same last frame.
            with canvas.style(fill=Color.GREEN, stroke_enabled=False):
                canvas.rectangle((16, 8), 10, 10)
            assert_equal(canvas.color_at((16, 8)), Color.GREEN, "green")
            assert_equal(canvas.color_at((-16, 8)), Color.BLUE, "still blue")


def test_the_first_read_sees_the_frames_before_it() raises -> None:
    try:
        _ = run_headless[InkOnce](width=8, height=8, backend=RenderBackend.GPU)
    except e:
        print("SKIP — no GPU device:", e)
        return
    _ = run_headless[ReadsLate](
        width=64, height=32, frames=3, backend=RenderBackend.GPU
    )
    # Letterboxed, at twice the design's size.
    _ = run_headless[ReadsLate](
        width=64,
        height=32,
        frames=3,
        window_size=(128, 100),
        backend=RenderBackend.GPU,
    )


struct ReadsToTheEdge(Program):
    """With the autoclear off, red in frame 1 under blue letterbox bars. Frame
    2 draws nothing and reads the screen, which is red to its edges."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        app.window.set_letterbox_color(Color.BLUE)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 1:
            canvas.background(Color.RED)
            return
        var path = "/tmp/mojo_create_test_gpu_autoclear_edge.png"
        canvas.save_image(path)
        var saved = Image.load(path)
        remove(path)
        var shot = canvas.snapshot()
        for y in range(shot.height()):
            for x in range(shot.width()):
                assert_equal(shot.pixel(x, y), Color.RED, "a snapshot")
                assert_equal(saved.pixel(x, y), Color.RED, "a save")


def test_a_read_takes_nothing_from_the_letterbox() raises -> None:
    try:
        _ = run_headless[InkOnce](width=8, height=8, backend=RenderBackend.GPU)
    except e:
        print("SKIP — no GPU device:", e)
        return
    # The screen ends 0.28 of a pixel into a row, or a column, that the bar
    # covers, and the last row of a read at design size lands in it.
    _ = run_headless[ReadsToTheEdge](
        width=128,
        height=72,
        frames=2,
        window_size=(65, 48),
        backend=RenderBackend.GPU,
    )
    _ = run_headless[ReadsToTheEdge](
        width=72,
        height=128,
        frames=2,
        window_size=(48, 65),
        backend=RenderBackend.GPU,
    )


struct ReadsAfterAntialiasing(Program):
    """With the autoclear off, red in frame 1; frame 2 changes the
    antialiasing, which starts the drawing over on the GPU, and reads."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.background(Color.RED)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 2:
            assert_equal(canvas.color_at((0, 0)), Color.RED, "before")
            canvas.set_antialiasing(Antialiasing.OFF)
            assert_equal(canvas.color_at((0, 0)), Color.TRANSPARENT, "after")


def test_a_read_starts_over_with_the_antialiasing() raises -> None:
    try:
        _ = run_headless[InkOnce](width=8, height=8, backend=RenderBackend.GPU)
    except e:
        print("SKIP — no GPU device:", e)
        return
    var m = run_headless[ReadsAfterAntialiasing](
        width=32, height=32, frames=2, backend=RenderBackend.GPU
    )
    assert_equal(m.pixel(16, 16), Color.TRANSPARENT, "the frame itself")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
