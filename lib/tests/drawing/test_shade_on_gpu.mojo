# Rectangles of pixels shaded on the graphics card: each is what the CPU gives,
# within one level a channel. With no card that runs Mojo, as in CI, these check
# that the caller is told, so nothing here skips.
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create._native import at, hand_over, take
from create.drawing._command import filter_command
from create.drawing._frame_planner import FramePlanner
from create.drawing._gpu_shading import has_device
from create.drawing._pool import _POOL
from create.drawing._raster import _PlacedShader
from create.drawing._shade import shade_rect, shade_rect_on_gpu
from create.drawing._shader_paint import (
    _ShadeOnGPUCallback,
    _ShadeRect,
    _ShadeRow,
    _ShaderCell,
    _ShaderPaint,
)
from std.memory import ArcPointer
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
struct _Glow(Shader):
    """Its channels run far below 0 and above 255."""

    def color(self, pixel: Pixel) -> Color32:
        var glow = 1 - pixel.local.distance((0.3, 0.2)) * 6
        return Color32(glow * 255, glow * 999, -glow * 99, glow * 400)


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


def test_channels_out_of_range() raises -> None:
    _check("glow", _placed(_Glow()))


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


comptime _FUNCTIONS = 45


@fieldwise_init
struct _Maths(Shader):
    """One function a column of ten pixels, so that each `Float32` function a
    shader may call is compiled for the card and compared."""

    def color(self, pixel: Pixel) -> Color32:
        var x = pixel.local.y * 2 + 0.05  # about 0.05 to 0.75
        var results: Array[Float32, _FUNCTIONS] = [
            sin(x * 5),
            cos(x * 5),
            tan(x),
            asin(x),
            acos(x),
            atan2(x, Float32(0.4)),
            sqrt(x),
            exp(x) / 3,
            -log(x) / 3,
            log(x + 1, base=2),
            floor(x * 5) / 5,
            ceiling(x * 5) / 5,
            clamp(x, 0.2, 0.5),
            x if is_nan(clamp(sqrt(-x), 0, 1)) else Float32(0),
            x if is_nan(smoothstep(sqrt(-x), 0, 1)) else Float32(0),
            x if is_nan(ease(Easing.OUT_BOUNCE, sqrt(-x))) else Float32(0),
            Float32(1) if is_nan(x) else x,
            Float32(1) if is_infinite(x) else x,
            x if is_finite(x) else Float32(0),
            lerp(x, 1, 0.5),
            map(x, 0, 1, 1, 0),
            inverse_lerp(x, 0, 2),
            smoothstep(x, 0, 1),
            sign(x - 0.5),
            fractional_part(x * 3),
            wrap(x, 0.3),
            degrees(x) / 90,
            radians(x * 50),
            ease(Easing.OUT_BOUNCE, x),
            ease(Easing.IN_OUT_ELASTIC, x),
            ease(Easing.OUT_EXPONENTIAL, x),
            ease(Easing.IN_OUT_BACK, x),
            Color32(200, 90, 40).luminance() * x,
            Color32.RED.to_hsv()[1] * x,
            Color32(200, 90, 40).to_oklch()[0] * x,
            Vector32.from_angle(x).normalize().x,
            pixel.local.distance((0.3, 0.1)),
            Vector32.from_angle(x).with_magnitude(0.7).x,
            move_towards(x, 0.5, 0.1),
            angle_difference(x * 9, 1) / 4,
            Vector32.from_angle(x).limit(0.5).x,
            Vector32.from_angle(x).move_towards(Vector32.UP, 0.2).x,
            Vector32.from_angle(x).reflect(Vector32(1, x)).x,
            pixel.local.move_towards((0.3, 0.1), 0.2).x,
            pixel.local.rotate(x, about=(0.5, 0.5)).x,
        ]
        var which = min(Int(pixel.position.x) // 10, _FUNCTIONS + 1)
        if which == _FUNCTIONS:
            return Color32.hsv(x * 360, 0.8, 0.9)
        if which > _FUNCTIONS:
            return Color32.oklch(0.7, 0.1, x * 360)
        var value = clamp(results[which] / 2 + 0.5, 0, 1)
        return Color32(UInt8(value * 255), 0, 0)


def test_every_maths_function() raises -> None:
    _check("maths", _placed(_Maths()), 0, 0, (_FUNCTIONS + 2) * 10, 70)


@fieldwise_init
struct _Clouds(Shader):
    var noise: Noise32
    var time: Float32

    def color(self, pixel: Pixel) -> Color32:
        return Color32(
            self.noise.at(pixel.position.x) * 255,
            self.noise.at(pixel.position) * 255,
            self.noise.at(pixel.position, self.time) * 255,
        )


def test_noise() raises -> None:
    _check("noise", _placed(_Clouds(Noise32(7, feature_size=30), 1.5)))


@fieldwise_init
struct _Smear(Shader):
    """Reads its own pixel, one between four others, and one past the edge."""

    def color(self, pixel: Pixel) -> Color32:
        var beside = pixel.sample(pixel.position + Vector32(2.25, -1.5))
        var outside = pixel.sample(Point32(-9999, pixel.position.y))
        return pixel.color.lerp(beside, 0.5).lerp(outside, 0.25)


def test_a_shader_with_a_source() raises -> None:
    var width = 130
    var height = 70
    var pixels = List[UInt8](length=width * height * 4, fill=0)
    for i in range(len(pixels)):
        pixels[i] = UInt8(i * 7 % 256)
    var placed = _placed(_Smear())
    placed.source = _Source(
        pixels.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
        width,
        height,
        _Transform32(Transform()),
    )
    _check("source", placed)
    _check("part of a source", placed, 40, 20, 50, 30)
    _ = pixels^  # read through its address alone, which doesn't keep it


def test_an_empty_rectangle() raises -> None:
    assert_false(shade_rect_on_gpu(_placed(_Across()), 0, 0, 0, 10))


# The planner's choice, checked with shaders that say which device was asked: one
# byte of 1 from the CPU's function, and of 2 from the card's.


def _on_cpu(calls: Int, row: Int) abi("C"):
    ref r = at[_ShadeRow](row)
    for i in range(r.count * 4):
        r.colors[unsafe_offset=i] = 1


def _on_gpu(calls: Int, rect: Int, pixels: Int, error: Int) abi("C") -> Bool:
    at[Int](calls) += 1
    ref r = at[_ShadeRect](rect)
    for i in range(r.width * r.height * 4):
        at[UInt8](pixels + i) = 2
    return True


def _fails(calls: Int, rect: Int, pixels: Int, error: Int) abi("C") -> Bool:
    at[Int](calls) += 1
    at[String](error) = "the test's error"
    return False


def _no_card(calls: Int, rect: Int, pixels: Int, error: Int) abi("C") -> Bool:
    at[Int](calls) += 1
    return False


def _keeps(calls: Int) abi("C"):
    """The test frees the count itself."""
    pass


def _fake(calls: Int, on_gpu: _ShadeOnGPUCallback) -> _PlacedShader:
    var paint = _ShaderPaint(
        _cell=ArcPointer(_ShaderCell(calls, _keeps)),
        _shade=_on_cpu,
        _shade_on_gpu=on_gpu,
    )
    return _PlacedShader(
        paint, _Transform32(), _Transform32(), _Source.none(), Color.WHITE
    )


def test_the_planner_shades_on_the_card_from_16_by_16_pixels() raises -> None:
    var calls = hand_over(0)
    var shader = _fake(calls, _on_gpu)
    var planner = FramePlanner()
    assert_equal(planner._shaded(shader, 0, 0, 16, 16)[0], 1, "switched off")
    planner.shades_on_gpu = True
    assert_equal(planner._shaded(shader, 0, 0, 16, 16)[0], 2)
    assert_equal(planner._shaded(shader, 0, 0, 64, 4)[0], 2)
    assert_equal(planner._shaded(shader, 0, 0, 16, 15)[0], 1, "too small")
    assert_true(planner.shades_on_gpu)
    assert_equal(take[Int](calls), 2)


def test_the_planner_shades_a_filter_on_the_card() raises -> None:
    var calls = hand_over(0)
    var filter = filter_command(
        _fake(calls, _on_gpu).paint, Transform(), 20, 30
    )
    var planner = FramePlanner()
    planner.shades_on_gpu = True
    planner.begin(20, 30, 1, grid=1)
    planner._filter(filter, List[UInt8](length=20 * 30 * 4, fill=0))
    assert_equal(at[Int](calls), 1)
    assert_equal(planner.segment.uploads[0].width, 20)
    assert_equal(planner.segment.uploads[0].height, 30)
    assert_equal(planner.segment.uploads[0].pixels[][0], 2)
    _ = filter^
    assert_equal(take[Int](calls), 1)


def _check_stops_trying(on_gpu: _ShadeOnGPUCallback) raises:
    var calls = hand_over(0)
    var shader = _fake(calls, on_gpu)
    var planner = FramePlanner()
    planner.shades_on_gpu = True
    for _ in range(3):
        assert_equal(planner._shaded(shader, 0, 0, 100, 100)[0], 1)
    assert_false(planner.shades_on_gpu)
    assert_equal(take[Int](calls), 1)


def test_the_planner_stops_trying_after_a_failure() raises -> None:
    _check_stops_trying(_fails)


def test_the_planner_stops_trying_with_no_card() raises -> None:
    _check_stops_trying(_no_card)


def main() raises:
    if not has_device():
        print("No graphics card runs Mojo here: checked the fallback only.")
    try:
        TestSuite.discover_tests[__functions_in_module()]().run()
    finally:
        # `shade_rect` starts the process's pool in this program, rather than in
        # the compiled library. `mojo run` unmaps the program's code when `main`
        # returns, which would crash a worker still on its way back to waiting.
        # Dropping the pool waits for each worker to end.
        _POOL.get_or_create_ptr()[].pool = None
