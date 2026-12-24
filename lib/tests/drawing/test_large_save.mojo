# A frame saved larger than its window: curved shapes are flattened for the
# window when they are recorded, and must be flattened again for the save, or
# it shows their corners. The reference is the same frame in a window as large
# as the save, which flattens them for that size to begin with.
from std.math import max
from std.os import makedirs
from std.testing import TestSuite, assert_equal, assert_true

from create import *

comptime _FOLDER = "/tmp/create_test_large_save"
comptime _SCALE = 8


def _shapes(mut canvas: Canvas, *, stroked: Bool):
    """One of each curved shape, small enough for coarse corners at 1x."""
    canvas.background(Color.WHITE)
    canvas.fill(Color.BLACK)
    canvas.disable_stroke()
    if stroked:
        canvas.stroke(Color.RED, thickness=2)
    canvas.ellipse((-60, 25), 30, 20)
    canvas.ellipse((-20, 25), 30, 14, rotation=0.6)
    canvas.draw(Capsule((15, 20), (30, 30), 8))
    canvas.polygon((50, 12), (75, 15), (62, 38), corner_radius=6)
    canvas.draw(Sector((-60, -30), 22, 0.2, 2.0, corner_radius=4))
    canvas.draw(Shape(Circle((-20, -25), 14)).add(Circle((-20, -25), 6)))
    with canvas.clip(Ellipse((20, -25), 26, 20)):
        canvas.rectangle((20, -25), 40, 40)
    if stroked:
        canvas.stroke_dash(StrokeDash.DASHED)
    canvas.ellipse((60, -25), 30, 24)


struct Plain[stroked: Bool](Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _shapes(canvas, stroked=Self.stroked)


struct Saved[stroked: Bool](Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _shapes(canvas, stroked=Self.stroked)
        canvas.save_image(_path(Self.stroked), pixel_scale=_SCALE)


def _path(stroked: Bool) -> String:
    return String(_FOLDER, "/stroked.png" if stroked else "/filled.png")


def _furthest(a: Image, b: Image) raises -> Int:
    """The largest difference between the two images in any channel."""
    assert_equal(a.width(), b.width())
    assert_equal(a.height(), b.height())
    var most = 0
    for y in range(a.height()):
        for x in range(a.width()):
            var p = a.pixel(x, y)
            var q = b.pixel(x, y)
            most = max(most, abs(Int(p.red) - Int(q.red)))
            most = max(most, abs(Int(p.green) - Int(q.green)))
            most = max(most, abs(Int(p.blue) - Int(q.blue)))
    return most


def _check_large_save[stroked: Bool]() raises:
    makedirs(_FOLDER, exist_ok=True)
    var frame = run_headless[Saved[stroked]](180, 100)
    var saved = Image.load(_path(stroked))
    var large = run_headless[Plain[stroked]](
        180, 100, window_size=(180 * _SCALE, 100 * _SCALE)
    )
    # A rounding error may move an edge across one antialiasing sample.
    assert_true(
        _furthest(saved, large) <= 64,
        String(
            "the save strays from the large window by ", _furthest(saved, large)
        ),
    )
    assert_equal(
        _furthest(frame, run_headless[Plain[stroked]](180, 100)),
        0,
        "saving changed the frame itself",
    )


def test_a_large_save_keeps_filled_curves_smooth() raises -> None:
    _check_large_save[False]()


def test_a_large_save_keeps_stroked_curves_smooth() raises -> None:
    _check_large_save[True]()


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
