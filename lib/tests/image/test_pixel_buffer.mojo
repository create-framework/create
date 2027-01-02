"""`PixelBuffer`: pixels built one at a time, then taken over by an
`Image`."""

from std.testing import TestSuite, assert_equal, assert_true

from create import *
from create.app.headless import run_headless


def test_a_new_buffer_is_transparent() raises -> None:
    var buffer = PixelBuffer(3, 2)
    assert_equal(buffer.width(), 3)
    assert_equal(buffer.height(), 2)
    for y in range(2):
        for x in range(3):
            assert_equal(buffer.pixel(x, y), Color.TRANSPARENT)


def test_set_then_pixel_round_trips() raises -> None:
    var buffer = PixelBuffer(3, 2)
    buffer.set_pixel(2, 1, Color.RED)
    buffer.set_pixel(0, 0, Color(1, 2, 3, 4))
    assert_equal(buffer.pixel(2, 1), Color.RED)
    assert_equal(buffer.pixel(0, 0), Color(1, 2, 3, 4))
    assert_equal(buffer.pixel(1, 1), Color.TRANSPARENT)


def test_off_the_buffer_reads_are_transparent_and_writes_do_nothing() raises -> (
    None
):
    var buffer = PixelBuffer(3, 2)
    buffer.set_pixel(-1, 0, Color.RED)
    buffer.set_pixel(3, 0, Color.RED)
    buffer.set_pixel(0, 2, Color.RED)
    assert_equal(buffer.pixel(-1, 0), Color.TRANSPARENT)
    assert_equal(buffer.pixel(0, 2), Color.TRANSPARENT)
    for y in range(2):
        for x in range(3):
            assert_equal(buffer.pixel(x, y), Color.TRANSPARENT)


def test_an_image_takes_the_buffer_over() raises -> None:
    var buffer = PixelBuffer(3, 2)
    buffer.set_pixel(2, 1, Color.RED)
    var image = Image(buffer^)
    assert_equal(image.width(), 3)
    assert_equal(image.height(), 2)
    assert_equal(image.pixel(2, 1), Color.RED)
    assert_equal(image.pixel(0, 0), Color.TRANSPARENT)


def test_a_snapshot_leaves_the_buffer_to_change() raises -> None:
    var buffer = PixelBuffer(2, 1)
    buffer.set_pixel(0, 0, Color.RED)
    var first = buffer.snapshot()
    buffer.set_pixel(1, 0, Color.BLUE)
    var second = buffer.snapshot()
    assert_equal(first.pixel(0, 0), Color.RED)
    assert_equal(first.pixel(1, 0), Color.TRANSPARENT)
    assert_equal(second.pixel(0, 0), Color.RED)
    assert_equal(second.pixel(1, 0), Color.BLUE)
    # An identity of its own each, so a backend draws the new pixels.
    assert_true(first._id != second._id)


def test_a_buffer_of_an_image_changes_a_copy() raises -> None:
    var image = Image.from_rgba(2, 1, [1, 2, 3, 4, 5, 6, 7, 0])
    var buffer = PixelBuffer(image)
    assert_equal(buffer.width(), 2)
    assert_equal(buffer.height(), 1)
    assert_equal(buffer.pixel(0, 0), Color(1, 2, 3, 4))
    assert_equal(buffer.pixel(1, 0), Color(5, 6, 7, 0))
    buffer.set_pixel(0, 0, Color.RED)
    assert_equal(buffer.pixel(0, 0), Color.RED)
    assert_equal(image.pixel(0, 0), Color(1, 2, 3, 4))


def test_an_empty_image_gives_an_empty_buffer() raises -> None:
    var buffer = PixelBuffer(Image(PixelBuffer(0, 3)))
    assert_equal(buffer.width(), 0)
    assert_equal(buffer.height(), 3)
    assert_equal(buffer.snapshot().height(), 3)


def test_pixel_index_finds_the_pixel_to_set() raises -> None:
    # Drawn 30 by 20 at (100, 0), each of the 3 x 2 pixels is 10 by 10.
    var buffer = PixelBuffer(3, 2)
    var (x, y) = buffer.pixel_index(
        (112, -3), drawn_at=(100, 0), width=30, height=20
    )
    buffer.set_pixel(x, y, Color.RED)
    assert_equal(buffer.pixel(2, 1), Color.RED)
    # Its image, drawn there, has that pixel under the same point.
    assert_equal(
        buffer.snapshot().pixel(
            (112, -3), drawn_at=(100, 0), width=30, height=20
        ),
        Color.RED,
    )
    var (column, row) = buffer.pixel_index((101, 0.5), drawn_at=(100, 0))
    assert_equal(column, 2)
    assert_equal(row, 0)


def test_each_image_has_its_own_identity() raises -> None:
    var a = Image(PixelBuffer(1, 1))
    var b = Image(PixelBuffer(1, 1))
    assert_true(a._id != b._id)


struct DrawsABuiltImage(Program):
    var image: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var buffer = PixelBuffer(20, 20)
        for y in range(20):
            for x in range(10):
                buffer.set_pixel(x, y, Color.BLUE)
        self.image = Image(buffer^)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        canvas.image(self.image, (0, 0))


def test_a_built_image_draws() raises -> None:
    # 200 x 100 design: the image spans pixels 90..110 across, 40..60 down,
    # its left half blue and its right half clear.
    var m = run_headless[DrawsABuiltImage](200, 100, frames=1)
    assert_equal(m.pixel(95, 50), Color.BLUE)
    assert_equal(m.pixel(105, 50), Color.RED)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
