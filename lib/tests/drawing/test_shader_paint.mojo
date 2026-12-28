from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create._native import at, hand_over, take
from create.color.color import Color, Color32
from create.drawing._shader_paint import _ShadeRow, _ShaderPaint
from create.image._source import _Source
from create.image.pixel import Pixel
from create.image.shader import Shader
from create.math._transform32 import _Transform32
from create.math.point import Point32
from create.math.transform import Transform
from create.math.vector import Vector, Vector32


@fieldwise_init
struct _Coordinates(Shader):
    """`position` as red and green, and `local` as blue and alpha, each
    offset so that small negative numbers still fit in a byte."""

    var offset: Float32

    def color(self, pixel: Pixel) -> Color32:
        return Color32(
            UInt8(pixel.position.x + self.offset),
            UInt8(pixel.position.y + self.offset),
            UInt8(pixel.local.x * 100.0),
            UInt8(pixel.local.y * 100.0),
        )


@fieldwise_init
struct _Held(Shader):
    """Adds one to the `Int` at the address `freed` when it goes, so a test
    can see when the copies do. A shader may not have a `Pointer` field."""

    var freed: Int

    def __deinit__(deinit self):
        at[Int](self.freed) += 1

    def color(self, pixel: Pixel) -> Color32:
        return Color32.WHITE


def _shade(paint: _ShaderPaint, y: Int, x: Int, count: Int) -> List[Color]:
    var to_position = _Transform32(Transform(translation=Vector(-10, 5)))
    var to_local = _Transform32(Transform(scale=0.1))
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
        var center = Point32(Float32(2 + i) + 0.5, 3.5)
        var expected = shader.color(
            Pixel(
                _position=center + Vector32(-10, 5),
                _local=_Transform32(Transform(scale=0.1)).apply(center),
                _column=2 + i,
                _row=3,
                _source=_Source.none(),
            )
        )
        assert_equal(Color32(colors[i]), expected)


def test_a_fill_has_no_source() raises -> None:
    var pixel = Pixel(
        _position=Point32(0, 0),
        _local=Point32(0, 0),
        _column=0,
        _row=0,
        _source=_Source.none(),
    )
    assert_equal(pixel.color, Color32.TRANSPARENT)
    assert_equal(pixel.sample(Point32(3, 4)), Color32.TRANSPARENT)


def test_copies_share_the_shader_and_the_last_frees_it() raises -> None:
    var freed = hand_over(0)
    var paint = _ShaderPaint.of(_Held(freed))
    # The shader given has gone, and the paint holds a copy of its own.
    assert_equal(at[Int](freed), 1)
    var copy = paint
    assert_true(copy == paint)
    _ = paint^
    assert_equal(at[Int](freed), 1)
    _ = copy^
    assert_equal(take[Int](freed), 2)


def test_two_paints_of_one_shader_are_not_equal() raises -> None:
    var shader = _Coordinates(0.0)
    var a = _ShaderPaint.of(shader)
    var b = _ShaderPaint.of(shader)
    assert_false(a == b)
    assert_true(a != b)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
