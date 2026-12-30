# Rectangles of pixels shaded on the graphics card: each is what the CPU gives,
# within one level a channel. With no card that runs Mojo, as in CI, these check
# that the caller is told, so nothing here skips.
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create.drawing._gpu_shading import has_device
from create.drawing._raster import _PlacedShader
from create.drawing._shade import shade_rect, shade_rect_on_gpu
from create.drawing._shader_paint import _ShaderPaint
from create.image._source import _Source
from create.math._transform32 import _Transform32


@fieldwise_init
struct _Waves(Shader):
    var time: Float32
    var tone: Color32
    var center: Point32

    def color(self, pixel: Pixel) -> Color32:
        var wave = (
            sin(pixel.position.distance(self.center) / 9 - self.time) + 1
        ) / 2
        return self.tone.lerp(Color32(10, 200, 90, 128), wave)


@fieldwise_init
struct _Across(Shader):
    """Has no fields."""

    def color(self, pixel: Pixel) -> Color32:
        return Color32(
            UInt8(clamp(pixel.local.x * 255, 0, 255)),
            UInt8(clamp(pixel.local.y * 255, 0, 255)),
            pixel.color.alpha,
        )


@fieldwise_init
struct _Bands(Shader):
    var tones: Array[Color32, 3]
    var width: Optional[Float32]
    var first: Int

    def color(self, pixel: Pixel) -> Color32:
        var band = floor(pixel.position.x / self.width.or_else(10))
        return self.tones[(Int(band) + self.first) % 3]


def _placed[
    S: Shader
](
    shader: S, tint: Color = Color.WHITE, transform: Transform = Transform()
) -> _PlacedShader:
    return _PlacedShader(
        _ShaderPaint.of(shader),
        _Transform32(transform),
        _Transform32(Transform(scale=1 / 200)),
        _Source.none(),
        tint,
    )


def _check(
    name: String,
    placed: _PlacedShader,
    x: Int = 0,
    y: Int = 0,
    width: Int = 130,
    height: Int = 70,
) raises:
    var shaded = shade_rect_on_gpu(placed, x, y, width, height)
    assert_equal(Bool(shaded), has_device(), name)
    if not shaded:
        return
    ref gpu = shaded.value()
    var cpu = shade_rect(placed, x, y, width, height)
    assert_equal(len(gpu), len(cpu))
    for i in range(len(cpu)):
        assert_true(
            abs(Int(cpu[i]) - Int(gpu[i])) <= 1,
            String(name, ", byte ", i, ": CPU ", cpu[i], ", GPU ", gpu[i]),
        )


def test_a_shader_with_fields() raises -> None:
    _check("waves", _placed(_Waves(1.5, Color32.MAGENTA, (40, 30))))


def test_a_shader_with_no_fields() raises -> None:
    _check("across", _placed(_Across()))


def test_an_array_and_an_optional() raises -> None:
    var tones: Array[Color32, 3] = [Color32.RED, Color32.BLUE, Color32.GREEN]
    _check("bands", _placed(_Bands(tones.copy(), Float32(7.5), 1)))
    _check("bands with no width", _placed(_Bands(tones.copy(), None, 2)))


def test_a_rectangle_away_from_the_origin() raises -> None:
    var placed = _placed(_Waves(0, Color32.CYAN, (300, 200)))
    _check("away", placed, 251, 133, 77, 91)


def test_a_turned_shader() raises -> None:
    var turned = Transform(rotation=0.7, scale=0.5, translation=Vector(9, -4))
    _check(
        "turned",
        _placed(_Waves(2, Color32.YELLOW, (5, 5)), transform=turned),
    )


def test_a_translucent_tint() raises -> None:
    var tint = Color(200, 100, 255, 90)
    var waves = _Waves(3, Color32.MAGENTA, (40, 30))
    _check("tinted", _placed(waves, tint))
    # Too small for the pool of threads, so tinted on this one.
    _check("small and tinted", _placed(waves, tint), 0, 0, 9, 5)


def test_an_empty_rectangle() raises -> None:
    assert_false(shade_rect_on_gpu(_placed(_Across()), 0, 0, 0, 10))


def main() raises:
    if not has_device():
        print("No graphics card runs Mojo here: checked the fallback only.")
    TestSuite.discover_tests[__functions_in_module()]().run()
