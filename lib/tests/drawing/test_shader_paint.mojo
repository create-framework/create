from std.memory import ArcPointer
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create.color.color import Color
from create.drawing._shader_paint import _ShadeRow, _ShaderPaint
from create.image._source import _Source
from create.image.pixel import Pixel
from create.image.shader import Shader
from create.math.point import Point, Point32
from create.math.transform import Transform
from create.math.vector import Vector


@fieldwise_init
struct _Coordinates(Shader):
    """`position` as red and green, and `local` as blue and alpha, each
    offset so that small negative numbers still fit in a byte."""

    var offset: Float32

    def color(self, pixel: Pixel) -> Color:
        return Color(
            UInt8(pixel.position.x + self.offset),
            UInt8(pixel.position.y + self.offset),
            UInt8(pixel.local.x * 100.0),
            UInt8(pixel.local.y * 100.0),
        )


@fieldwise_init
struct _Held(Shader):
    """Holds a share of `count`, so a test can see when the copies go."""

    var count: ArcPointer[Int]

    def color(self, pixel: Pixel) -> Color:
        return Color.WHITE


def _shade(paint: _ShaderPaint, y: Int, x: Int, count: Int) -> List[Color]:
    var to_position = Transform(translation=Vector(-10, 5))
    var to_local = Transform(scale=0.1)
    var bytes = List[UInt8](length=count * 4, fill=0)
    var row = _ShadeRow(
        y=y,
        x=x,
        count=count,
        to_position=to_position,
        to_local=to_local,
        source=_Source.none(),
        colors=bytes.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
    )
    paint.shade(row)
    var colors = List[Color]()
    for i in range(count):
        colors.append(
            Color(
                bytes[i * 4],
                bytes[i * 4 + 1],
                bytes[i * 4 + 2],
                bytes[i * 4 + 3],
            )
        )
    return colors^


def test_shading_a_run_calls_the_shader_for_each_pixel() raises -> None:
    var shader = _Coordinates(20.0)
    var paint = _ShaderPaint.of(shader)
    var colors = _shade(paint, 3, 2, 4)
    assert_equal(len(colors), 4)
    for i in range(4):
        var center = Point(Float64(2 + i) + 0.5, 3.5)
        var expected = shader.color(
            Pixel(
                _position=Transform(translation=Vector(-10, 5)).apply(center),
                _local=Transform(scale=0.1).apply(center),
                _source=_Source.none(),
            )
        )
        assert_equal(colors[i], expected)


def test_a_fill_has_no_source() raises -> None:
    var pixel = Pixel(
        _position=Point(0, 0), _local=Point(0, 0), _source=_Source.none()
    )
    assert_equal(pixel.color, Color.TRANSPARENT)
    assert_equal(pixel.sample(Point32(3, 4)), Color.TRANSPARENT)


def test_copies_share_the_shader_and_the_last_frees_it() raises -> None:
    var count = ArcPointer(0)
    assert_equal(count.count(), 1)
    var paint = _ShaderPaint.of(_Held(count))
    # The paint holds its own copy of the shader, and the shader a share.
    assert_equal(count.count(), 2)
    var copy = paint
    assert_true(copy == paint)
    assert_equal(count.count(), 2)
    _ = paint^
    assert_equal(count.count(), 2)
    _ = copy^
    assert_equal(count.count(), 1)


def test_two_paints_of_one_shader_are_not_equal() raises -> None:
    var shader = _Coordinates(0.0)
    var a = _ShaderPaint.of(shader)
    var b = _ShaderPaint.of(shader)
    assert_false(a == b)
    assert_true(a != b)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
