# Pattern and image fills through the real Canvas and both replays: tiles
# start at the origin and turn with the shape, an image covers its shape's
# box, and everything a fill isn't part of (stroke, shadow) keeps its colour.
from std.testing import TestSuite, assert_equal, assert_true

from create import *
from create.app.headless import run_headless


def _blocks() -> Image:
    """4x4 in 2x2 blocks: red, green on top; blue, white below. A pixel
    inside a block reads its colour exactly, however it is filtered."""
    var r = Color.RED
    var g = Color.GREEN
    var b = Color.BLUE
    var w = Color.WHITE
    var colors: List[Color] = [
        r, r, g, g,
        r, r, g, g,
        b, b, w, w,
        b, b, w, w,
    ]  # fmt: skip
    var bytes = List[UInt8](capacity=64)
    for c in colors:
        bytes.append(c.red)
        bytes.append(c.green)
        bytes.append(c.blue)
        bytes.append(c.alpha)
    return Image.from_rgba(4, 4, bytes)


def _smooth() -> Image:
    """8x8 of colours that change from texel to texel and are never black,
    so a comparison sees every texel's filtering."""
    var bytes = List[UInt8](capacity=256)
    for y in range(8):
        for x in range(8):
            bytes.append(UInt8(40 + x * 25))
            bytes.append(UInt8(40 + y * 25))
            bytes.append(UInt8(200 - (x + y) * 10))
            bytes.append(255)
    return Image.from_rgba(8, 8, bytes)


def _odd() -> Image:
    """41x41, a size whose reciprocal isn't exact in `Float32`, its first and
    last texels far apart, so a tile's edge shows how it wraps."""
    var bytes = List[UInt8](capacity=41 * 41 * 4)
    for y in range(41):
        for x in range(41):
            bytes.append(UInt8(40 + x * 5))
            bytes.append(UInt8(40 + y * 5))
            bytes.append(200)
            bytes.append(255)
    return Image.from_rgba(41, 41, bytes)


comptime TILED = 0
comptime ROTATED = 1
comptime TWO_WALLS = 2
comptime ONE_WALL = 3
comptime COVER_WIDE = 4
comptime COVER_CIRCLE = 5
comptime TINTED = 6
comptime HALF_OPACITY = 7
comptime STROKED = 8
comptime SHADOWED = 9
comptime BACKGROUND = 10
comptime CAMERA_BACKGROUND = 11
comptime IMAGE_BACKGROUND = 12
comptime BACK_TO_COLOUR = 13
comptime STYLE_IMAGE = 14
comptime SMOOTH_TURNED = 15
comptime SMOOTH_STAR = 16
comptime SMOOTH_COVER = 17
comptime TRANSLUCENT_IMAGE = 18
comptime SWITCHED_OFF_AND_ON = 19
comptime EMPTY_IMAGE = 20
comptime FAR_AWAY = 21
comptime TURNED_RECTANGLE = 22
comptime RECTANGLE_UNDER_A_TURN = 23
comptime TURNED_ELLIPSE = 24
comptime ELLIPSE_UNDER_A_TURN = 25
comptime BARELY_TURNED = 26
comptime NOT_TURNED = 27
comptime ODD_SIZE = 28


def _turn_about(center: Point, angle: Float64) -> Transform:
    return (
        Transform(translation=Vector(center))
        @ Transform(rotation=angle)
        @ Transform(translation=-Vector(center))
    )


struct Scene[n: Int](Program):
    var blocks: Image
    var smooth: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.blocks = _blocks()
        self.smooth = _smooth()

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        # Each block of the image is 20 units, each texel 10.
        canvas.fill(Pattern(self.blocks, width=40))
        comptime if Self.n == TILED:
            canvas.rectangle((0, 0), 90, 90)
        elif Self.n == ROTATED:
            with canvas.transform(Transform(rotation=PI / 2.0)):
                canvas.rectangle((0, 0), 90, 90)
        elif Self.n == TWO_WALLS:
            canvas.rectangle((-20, 0), 40, 90)
            canvas.rectangle((20, 0), 40, 90)
        elif Self.n == ONE_WALL:
            canvas.rectangle((0, 0), 80, 90)
        elif Self.n == COVER_WIDE:
            canvas.fill(self.blocks)
            canvas.rectangle((0, 0), 80, 40)
        elif Self.n == COVER_CIRCLE:
            canvas.fill(self.blocks)
            canvas.circle((10, 0), 40)
        elif Self.n == TINTED:
            canvas.tint(Color(255, 0, 0))
            canvas.rectangle((0, 0), 90, 90)
        elif Self.n == HALF_OPACITY:
            canvas.opacity(0.5)
            canvas.rectangle((0, 0), 90, 90)
        elif Self.n == STROKED:
            canvas.stroke(Color.YELLOW, thickness=4)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == SHADOWED:
            canvas.shadow(Color.YELLOW, offset=Vector(10, -10), blur=0)
            canvas.rectangle((0, 0), 60, 60)
        elif Self.n == BACKGROUND:
            canvas.background(Pattern(self.blocks, width=40))
        elif Self.n == CAMERA_BACKGROUND:
            canvas.camera = Camera((50, 20), zoom=3.0)
            canvas.background(Pattern(self.blocks, width=40))
        elif Self.n == IMAGE_BACKGROUND:
            canvas.background(self.blocks)
        elif Self.n == BACK_TO_COLOUR:
            canvas.fill(Color.YELLOW)
            canvas.rectangle((0, 0), 90, 90)
        elif Self.n == STYLE_IMAGE:
            with canvas.style(fill=self.blocks):
                canvas.rectangle((0, 0), 80, 40)
        elif Self.n == SMOOTH_TURNED:
            canvas.fill(Pattern(self.smooth, width=27, height=19))
            with canvas.transform(Transform(rotation=0.4, scale=1.3)):
                canvas.rectangle((5, -3), 70, 60)
        elif Self.n == SMOOTH_STAR:
            canvas.fill(Pattern(self.smooth, width=13))
            canvas.polygon(
                (0, 45), (12, 12), (45, 10), (18, -8), (28, -42),
                (0, -20), (-28, -42), (-18, -8), (-45, 10), (-12, 12),
            )  # fmt: skip
        elif Self.n == SMOOTH_COVER:
            canvas.fill(self.smooth)
            with canvas.transform(Transform(rotation=-0.3)):
                canvas.circle((0, 0), 42)
        elif Self.n == TRANSLUCENT_IMAGE:
            canvas.fill(Pattern(Image.solid(2, 2, Color(0, 255, 0, 128))))
            canvas.rectangle((0, 0), 90, 90)
        elif Self.n == SWITCHED_OFF_AND_ON:
            canvas.disable_fill()
            canvas.enable_fill()
            canvas.rectangle((0, 0), 90, 90)
        elif Self.n == EMPTY_IMAGE:
            var empty = Image(PixelBuffer(0, 0))
            canvas.background(empty)
            canvas.fill(empty)
            canvas.rectangle((-20, 0), 30, 30)
            canvas.circle((20, 0), 15)
            canvas.triangle((-10, 20), (10, 20), (0, 40))
        elif Self.n == FAR_AWAY:
            # So far that a texel coordinate in `Float32` is off by half a
            # texel.
            canvas.camera = Camera((20_000_000, -20_000_000))
            canvas.fill(Pattern(self.smooth, width=27, height=19))
            canvas.rectangle((20_000_000, -20_000_000), 90, 90)
        elif Self.n == TURNED_RECTANGLE:
            canvas.fill(Pattern(self.smooth, width=27, height=19))
            canvas.draw(Rectangle((13, -7), 60, 50, rotation=0.4))
        elif Self.n == RECTANGLE_UNDER_A_TURN:
            canvas.fill(Pattern(self.smooth, width=27, height=19))
            with canvas.transform(_turn_about((13, -7), 0.4)):
                canvas.draw(Rectangle((13, -7), 60, 50))
        elif Self.n == TURNED_ELLIPSE:
            canvas.fill(Pattern(self.smooth, width=27, height=19))
            canvas.draw(Ellipse((13, -7), 60, 50, rotation=0.4))
        elif Self.n == ELLIPSE_UNDER_A_TURN:
            canvas.fill(Pattern(self.smooth, width=27, height=19))
            with canvas.transform(_turn_about((13, -7), 0.4)):
                canvas.draw(Ellipse((13, -7), 60, 50))
        elif Self.n == BARELY_TURNED:
            canvas.fill(Pattern(self.smooth, width=27, height=19))
            canvas.draw(Rectangle((13, -7), 60, 50, rotation=1e-6))
        elif Self.n == NOT_TURNED:
            canvas.fill(Pattern(self.smooth, width=27, height=19))
            canvas.draw(Rectangle((13, -7), 60, 50))
        elif Self.n == ODD_SIZE:
            canvas.fill(Pattern(_odd(), width=82))
            canvas.rectangle((0, 0), 90, 90)


def _render[n: Int]() raises -> Image:
    return run_headless[Scene[n]](width=100, height=100)


def _at(m: Image, x: Float64, y: Float64) -> Color:
    """The pixel whose centre is world point `(x, y)`, on a 100x100 design
    centred on the origin, y up: `x` and `y` end in `.5`."""
    return m.pixel(Int(x + 50.0), Int(50.0 - y))


def _near(got: Color, want: Color, tolerance: Int = 2) raises:
    var ok = (
        abs(Int(got.red) - Int(want.red)) <= tolerance
        and abs(Int(got.green) - Int(want.green)) <= tolerance
        and abs(Int(got.blue) - Int(want.blue)) <= tolerance
    )
    assert_true(ok, String("got ", got, ", want ", want))


def test_tiles_start_at_the_origin() raises -> None:
    var m = _render[TILED]()
    _near(_at(m, 10.5, -10.5), Color.RED)
    _near(_at(m, 30.5, -10.5), Color.GREEN)
    _near(_at(m, 10.5, -30.5), Color.BLUE)
    _near(_at(m, 30.5, -30.5), Color.WHITE)


def test_tiles_repeat_both_ways() raises -> None:
    var m = _render[TILED]()
    # A tile to the left, and one above: above the origin is the bottom of
    # the tile there, since the image's top row is towards +y.
    _near(_at(m, -29.5, -10.5), Color.RED)
    _near(_at(m, 10.5, 9.5), Color.BLUE)
    _near(_at(m, 30.5, 29.5), Color.GREEN)


def test_tiles_turn_with_the_shape() raises -> None:
    # A quarter turn counter-clockwise: world (10, 30) was local (30, -10).
    var m = _render[ROTATED]()
    _near(_at(m, 10.5, 30.5), Color.GREEN)


def _same_picture(a: Image, b: Image) raises:
    for y in range(100):
        for x in range(100):
            _near(a.pixel(x, y), b.pixel(x, y), tolerance=1)


def test_a_shapes_own_rotation_turns_its_tiles_about_its_centre() raises:
    # As the upright shape does under a canvas turned about its centre.
    _same_picture(
        _render[TURNED_RECTANGLE](), _render[RECTANGLE_UNDER_A_TURN]()
    )
    _same_picture(_render[TURNED_ELLIPSE](), _render[ELLIPSE_UNDER_A_TURN]())


def test_the_tiles_dont_jump_as_a_shape_starts_to_turn() raises -> None:
    _same_picture(_render[BARELY_TURNED](), _render[NOT_TURNED]())


def test_two_walls_line_up() raises -> None:
    var two = _render[TWO_WALLS]()
    var one = _render[ONE_WALL]()
    for y in range(10, 90):
        for x in range(12, 88):
            if x >= 48 and x <= 51:
                continue  # where the two walls' edges meet
            assert_equal(two.pixel(x, y), one.pixel(x, y))


def test_an_image_covers_a_wide_box() raises -> None:
    # The square image is as wide as the box, 20 units a texel, so its top
    # and bottom texel rows overhang.
    var m = _render[COVER_WIDE]()
    _near(_at(m, -20.5, 10.5), Color.RED)
    _near(_at(m, 20.5, 10.5), Color.GREEN)
    _near(_at(m, -20.5, -10.5), Color.BLUE)
    _near(_at(m, 20.5, -10.5), Color.WHITE)


def test_an_image_covers_its_shapes_own_box() raises -> None:
    # The circle is centred on (10, 0), so its image is too.
    var m = _render[COVER_CIRCLE]()
    _near(_at(m, -9.5, 20.5), Color.RED)
    _near(_at(m, 29.5, 20.5), Color.GREEN)
    _near(_at(m, -9.5, -20.5), Color.BLUE)
    _near(_at(m, 29.5, -20.5), Color.WHITE)


def test_the_tint_multiplies_the_image() raises -> None:
    var m = _render[TINTED]()
    _near(_at(m, 30.5, -30.5), Color.RED)
    _near(_at(m, 30.5, -10.5), Color.BLACK)


def test_opacity_fades_the_image() raises -> None:
    var m = _render[HALF_OPACITY]()
    _near(_at(m, 30.5, -30.5), Color(127, 127, 127))


def test_a_translucent_image_blends() raises -> None:
    var m = _render[TRANSLUCENT_IMAGE]()
    _near(_at(m, 10.5, -10.5), Color(0, 128, 0))


def test_the_stroke_keeps_its_colour() raises -> None:
    var m = _render[STROKED]()
    _near(_at(m, 38.5, 0.5), Color.YELLOW)


def test_the_shadow_keeps_its_colour() raises -> None:
    var m = _render[SHADOWED]()
    _near(_at(m, 35.5, -35.5), Color.YELLOW)


def test_a_background_tiles_from_the_centre() raises -> None:
    var m = _render[BACKGROUND]()
    _near(_at(m, 10.5, -10.5), Color.RED)
    _near(_at(m, -10.5, -30.5), Color.WHITE)


def test_the_camera_leaves_the_background_alone() raises -> None:
    var m = _render[CAMERA_BACKGROUND]()
    _near(_at(m, 10.5, -10.5), Color.RED)
    _near(_at(m, 30.5, -30.5), Color.WHITE)


def test_an_image_background_covers_the_screen() raises -> None:
    # 25 units a texel on a 100-unit screen.
    var m = _render[IMAGE_BACKGROUND]()
    _near(_at(m, -25.5, 25.5), Color.RED)
    _near(_at(m, 25.5, 25.5), Color.GREEN)
    _near(_at(m, -25.5, -25.5), Color.BLUE)
    _near(_at(m, 25.5, -25.5), Color.WHITE)


def test_a_colour_replaces_the_pattern() raises -> None:
    var m = _render[BACK_TO_COLOUR]()
    _near(_at(m, 10.5, -10.5), Color.YELLOW)


def test_switching_the_fill_keeps_the_pattern() raises -> None:
    var m = _render[SWITCHED_OFF_AND_ON]()
    _near(_at(m, 10.5, -10.5), Color.RED)


def test_a_style_takes_an_image() raises -> None:
    var styled = _render[STYLE_IMAGE]()
    var filled = _render[COVER_WIDE]()
    for y in range(0, 100):
        for x in range(0, 100):
            assert_equal(styled.pixel(x, y), filled.pixel(x, y))


def _is_all_black(m: Image) raises:
    for y in range(100):
        for x in range(100):
            assert_equal(m.pixel(x, y), Color.BLACK)


def test_an_empty_image_paints_nothing() raises -> None:
    _is_all_black(_render[EMPTY_IMAGE]())
    var gpu: Image
    try:
        gpu = run_headless[Scene[EMPTY_IMAGE]](
            width=100, height=100, backend=RenderBackend.GPU
        )
    except:
        print("SKIP — no GPU device")
        return
    _is_all_black(gpu)


def _gpu_matches_cpu[n: Int](frames: Int = 1) raises -> Bool:
    """Whether the GPU backend paints scene `n` as the CPU does, pixel for
    pixel within one level, away from the shapes' edges, where the two
    rasterisers may claim different pixels. False if there is no GPU device
    to try it with.

    Antialiasing is off, so the GPU has one sample to shade, at the pixel's
    centre, where the CPU shades it. With several, a driver may shade each and
    average them, as macOS's appears to, which differs wherever the image's
    colours bend within a pixel."""
    var gpu: Image
    try:
        gpu = run_headless[Scene[n]](
            width=100,
            height=100,
            frames=frames,
            backend=RenderBackend.GPU,
            antialiasing=Antialiasing.OFF,
        )
    except:
        return False
    var cpu = run_headless[Scene[n]](
        width=100, height=100, frames=frames, antialiasing=Antialiasing.OFF
    )
    var compared = 0
    for y in range(2, 98):
        for x in range(2, 98):
            # Only where the CPU's whole 5x5 neighbourhood is one shape's
            # interior or the background: no edge within two pixels.
            var steady = True
            var ink = cpu.pixel(x, y) != Color.BLACK
            for dy in range(-2, 3):
                for dx in range(-2, 3):
                    if (cpu.pixel(x + dx, y + dy) != Color.BLACK) != ink:
                        steady = False
            if not steady or not ink:
                continue
            var a = cpu.pixel(x, y)
            var b = gpu.pixel(x, y)
            var ok = (
                abs(Int(a.red) - Int(b.red)) <= 1
                and abs(Int(a.green) - Int(b.green)) <= 1
                and abs(Int(a.blue) - Int(b.blue)) <= 1
            )
            assert_true(
                ok,
                String(
                    "scene ", n, " at (", x, ", ", y, "): CPU ", a, ", GPU ", b
                ),
            )
            compared += 1
    assert_true(compared > 1000, String("scene ", n, ": too few pixels"))
    return True


def test_the_gpu_paints_the_same_patterns() raises -> None:
    if not _gpu_matches_cpu[TILED]():
        print("SKIP — no GPU device")
        return
    _ = _gpu_matches_cpu[ROTATED]()
    _ = _gpu_matches_cpu[TWO_WALLS]()
    _ = _gpu_matches_cpu[COVER_WIDE]()
    _ = _gpu_matches_cpu[COVER_CIRCLE]()
    _ = _gpu_matches_cpu[TINTED]()
    _ = _gpu_matches_cpu[HALF_OPACITY]()
    _ = _gpu_matches_cpu[STROKED]()
    _ = _gpu_matches_cpu[SHADOWED]()
    _ = _gpu_matches_cpu[BACKGROUND]()
    _ = _gpu_matches_cpu[IMAGE_BACKGROUND]()
    _ = _gpu_matches_cpu[SMOOTH_TURNED]()
    _ = _gpu_matches_cpu[SMOOTH_STAR]()
    _ = _gpu_matches_cpu[SMOOTH_COVER]()
    _ = _gpu_matches_cpu[TRANSLUCENT_IMAGE]()
    _ = _gpu_matches_cpu[FAR_AWAY]()
    _ = _gpu_matches_cpu[TURNED_RECTANGLE]()
    _ = _gpu_matches_cpu[TURNED_ELLIPSE]()
    _ = _gpu_matches_cpu[ODD_SIZE]()


def test_the_gpu_keeps_an_image_that_is_only_a_fill() raises -> None:
    # Past the frames an image no render uses is kept for, it still fills:
    # each record interns it again.
    _ = _gpu_matches_cpu[TILED](frames=130)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
