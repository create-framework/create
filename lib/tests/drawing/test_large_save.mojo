# A frame saved larger than its window: curved shapes are flattened for the
# window when they are recorded, and must be flattened again for the save, or
# it shows their corners. The reference is the same frame in a window as large
# as the save, which flattens them for that size to begin with. A turned
# shape's shadow is moved by the frame's scale, not the save's.
from std.math import max, min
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
    ref left = a._pixels[]
    ref right = b._pixels[]
    # Every byte, `lanes` at a time: a save has millions, always a multiple.
    comptime lanes = 32
    assert_equal(len(left) % lanes, 0)
    var most = SIMD[DType.uint8, lanes](0)
    for i in range(0, len(left), lanes):
        var p = left.unsafe_ptr().unsafe_load[width=lanes](offset=i)
        var q = right.unsafe_ptr().unsafe_load[width=lanes](offset=i)
        most = max(most, max(p, q) - min(p, q))
    return Int(most.reduce_max())


def _check_large_save[stroked: Bool]() raises:
    makedirs(_FOLDER, exist_ok=True)
    var frame = run_headless[Saved[stroked]](width=180, height=100)
    var saved = Image.load(_path(stroked))
    var large = run_headless[Plain[stroked]](
        width=180, height=100, window_size=(180 * _SCALE, 100 * _SCALE)
    )
    # A rounding error may move an edge across one antialiasing sample.
    var furthest = _furthest(saved, large)
    assert_true(
        furthest <= 64,
        String("the save strays from the large window by ", furthest),
    )
    assert_equal(
        _furthest(frame, run_headless[Plain[stroked]](width=180, height=100)),
        0,
        "saving changed the frame itself",
    )


def test_a_large_save_keeps_filled_curves_smooth() raises -> None:
    _check_large_save[False]()


def test_a_large_save_keeps_stroked_curves_smooth() raises -> None:
    _check_large_save[True]()


struct TurnedShadows[save: Bool](Program):
    """Shapes under a turn, whose shadows still fall straight down."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.shadow(Color.BLACK, offset=Vector(0, -12), blur=0)
        canvas.rectangle((-50, 20), 20, 20, rotation=0.6)
        canvas.shadow(Color.BLACK, offset=Vector(0, -12), blur=6)
        canvas.rectangle((0, 20), 20, 20, rotation=0.6)
        canvas.shadow(Color.BLACK, offset=Vector(0, -4), blur=0, inset=True)
        canvas.rectangle((50, 20), 20, 20, rotation=0.6)
        if Self.save:
            canvas.save_image(_FOLDER + "/shadows.png", pixel_scale=_SCALE)


def test_a_large_save_keeps_a_turned_shapes_shadow_in_place() raises -> None:
    makedirs(_FOLDER, exist_ok=True)
    _ = run_headless[TurnedShadows[True]](width=180, height=100)
    var large = run_headless[TurnedShadows[False]](
        width=180, height=100, window_size=(180 * _SCALE, 100 * _SCALE)
    )
    var furthest = _furthest(Image.load(_FOLDER + "/shadows.png"), large)
    assert_true(
        furthest <= 64,
        String("the save strays from the large window by ", furthest),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
