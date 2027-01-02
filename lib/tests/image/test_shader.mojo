from std.testing import TestSuite, assert_equal, assert_true

from create.color.color import Color, Color32
from create.image.image import Image
from create.image.pixel_buffer import PixelBuffer
from create.image.pixel import Pixel
from create.image.shader import Shader
from create.image._source import _Source
from create.math._transform32 import _Transform32
from create.math.point import Point, Point32
from create.math.transform import Transform
from create.math.vector import Vector, Vector32


@fieldwise_init
struct _Same(Shader):
    """Gives each pixel back unchanged."""

    def color(self, pixel: Pixel) -> Color32:
        return pixel.color


@fieldwise_init
struct _Local(Shader):
    """`local` as red and green, from 0 to 255."""

    def color(self, pixel: Pixel) -> Color32:
        return Color32(
            UInt8(pixel.local.x * 255.0 + 0.5),
            UInt8(pixel.local.y * 255.0 + 0.5),
            0,
        )


@fieldwise_init
struct _Shift(Shader):
    """Reads the source `offset` away from each pixel."""

    var offset: Vector32

    def color(self, pixel: Pixel) -> Color32:
        return pixel.sample(pixel.position + self.offset)


@fieldwise_init
struct _Fill(Shader):
    """One colour everywhere."""

    var fill: Color32

    def color(self, pixel: Pixel) -> Color32:
        return self.fill


def _numbered(width: Int, height: Int) -> Image:
    """An image whose every pixel is different: red its column, green its
    row."""
    var buffer = PixelBuffer(width, height)
    for y in range(height):
        for x in range(width):
            buffer.set_pixel(x, y, Color(UInt8(x * 10), UInt8(y * 10), 100))
    return Image(buffer^)


def test_a_shader_giving_each_pixel_back_copies_the_image() raises -> None:
    var image = _numbered(5, 4)
    var filtered = image.filter(_Same())
    assert_equal(filtered.width(), 5)
    assert_equal(filtered.height(), 4)
    for y in range(4):
        for x in range(5):
            assert_equal(filtered.pixel(x, y), image.pixel(x, y))
    assert_true(filtered._id != image._id)


def test_local_runs_from_the_bottom_left_to_the_top_right() raises -> None:
    var filtered = Image.solid(2, 2, Color.BLACK).filter(_Local())
    # Pixel centres sit at a quarter and three quarters of the way across.
    assert_equal(filtered.pixel(0, 1), Color(64, 64, 0))  # bottom left
    assert_equal(filtered.pixel(1, 1), Color(191, 64, 0))  # bottom right
    assert_equal(filtered.pixel(0, 0), Color(64, 191, 0))  # top left
    assert_equal(filtered.pixel(1, 0), Color(191, 191, 0))  # top right


@fieldwise_init
struct _Position(Shader):
    """`position` as red and green, moved so that all of a small image's
    fit in a byte."""

    def color(self, pixel: Pixel) -> Color32:
        return Color32(
            UInt8(pixel.position.x + 100), UInt8(pixel.position.y + 100), 0
        )


def test_position_is_the_image_drawn_centred_on_the_origin() raises -> None:
    var image = _numbered(5, 4)
    var filtered = image.filter(_Position())
    for y in range(4):
        for x in range(5):
            # Where the filter says the pixel is, read back from the image.
            # The image is an even number of pixels high, so their centres
            # are at half units, which the byte dropped.
            var c = filtered.pixel(x, y)
            var at = Point(Int(c.red) - 100, Int(c.green) - 100)
            var expected = image.pixel(at + Vector(0, 0.5), drawn_at=(0, 0))
            assert_equal(expected, image.pixel(x, y))


def test_sample_reads_a_neighbour() raises -> None:
    var image = _numbered(5, 4)
    # One unit to the right in y-up coordinates is the next column.
    var filtered = image.filter(_Shift(Vector32(1, 0)))
    assert_equal(filtered.pixel(1, 2), image.pixel(2, 2))
    # One unit up is the row above.
    filtered = image.filter(_Shift(Vector32(0, 1)))
    assert_equal(filtered.pixel(1, 2), image.pixel(1, 1))


def test_sample_past_the_edge_reads_the_edge() raises -> None:
    var image = _numbered(5, 4)
    var filtered = image.filter(_Shift(Vector32(100, 0)))
    for y in range(4):
        assert_equal(filtered.pixel(0, y), image.pixel(4, y))


def test_sample_between_pixels_mixes_them() raises -> None:
    var buffer = PixelBuffer(2, 1)
    buffer.set_pixel(0, 0, Color(0, 0, 0))
    buffer.set_pixel(1, 0, Color(200, 0, 0))
    var image = Image(buffer^)
    var filtered = image.filter(_Shift(Vector32(0.5, 0)))
    assert_equal(filtered.pixel(0, 0), Color(100, 0, 0))


def test_sample_doesnt_take_a_transparent_pixels_colour() raises -> None:
    var buffer = PixelBuffer(2, 1)
    buffer.set_pixel(0, 0, Color(0, 0, 255, 0))
    buffer.set_pixel(1, 0, Color(200, 0, 0))
    var image = Image(buffer^)
    var filtered = image.filter(_Shift(Vector32(0.5, 0)))
    assert_equal(filtered.pixel(0, 0), Color(200, 0, 0, 128))


def test_each_value_of_a_shader_keeps_its_own_settings() raises -> None:
    var image = Image.solid(3, 3, Color.BLACK)
    var red = image.filter(_Fill(Color32.RED))
    var blue = image.filter(_Fill(Color32.BLUE))
    assert_equal(red.pixel(1, 1), Color.RED)
    assert_equal(blue.pixel(1, 1), Color.BLUE)


def test_an_empty_image_filters_to_an_empty_image() raises -> None:
    var filtered = Image.solid(0, 0, Color.BLACK).filter(_Same())
    assert_equal(filtered.width(), 0)
    assert_equal(filtered.height(), 0)


def test_color_is_the_sources_pixel_in_the_same_column_and_row() raises -> None:
    # So far out that a Float32 can't tell this pixel from the next.
    comptime far = 16777216.0
    var bytes: List[UInt8] = [10, 0, 0, 255, 20, 0, 0, 255, 30, 0, 0, 255]
    var source = _Source(
        bytes.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
        3,
        1,
        _Transform32(Transform(translation=Vector(-far, 0))),
    )
    var pixel = Pixel(
        _position=Point32(Point(far + 1.5, 0.5)),
        _local=Point32(0, 0),
        _column=1,
        _row=0,
        _source=source,
    )
    assert_equal(Float64(pixel.position.x), far + 2)
    assert_equal(pixel.color, Color32(20, 0, 0))
    _ = bytes^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
