"""The CPU replay drawn a window of rows at a time.

Each test draws a frame on an offscreen canvas, then replays its commands
onto blank surfaces: whole, as `CpuReplay.replay` does, and prepared once
and drawn a window of a few rows at a time, each onto a blank surface of its
own. A window must match the whole replay byte for byte inside its rows and
leave every other row untouched, so the windows drawn in any order, or at
once, give the whole replay.

The rest check what a command is skipped by: each command drawn alone
changes no pixel outside its rows, one that reaches a single row or column of
the surface is drawn there, and one that reaches none, or lies outside its
clip, is not prepared.

A 120 x 90 canvas, at one pixel to the unit: screen x in -60..60, y in
-45..45, y up. Its 90 rows are divided by none of the window heights but 1.
"""

from std.math import abs, max, min
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create.math.transform import Transform
from create.image._blur import blur_reach
from create.drawing._bounds import meets, shape_box
from create.drawing._command import RenderCommand, circle_command
from create.drawing._cpu_replay import (
    _TILED_COMMANDS,
    _TILED_PIXELS,
    _TILE_ROWS,
    _Scratch,
    _draws_in_tiles,
)
from create.drawing._pixel_box import PixelBox
from create.drawing._pool import _Pool
from create.drawing._surface import MemorySurface
from create.drawing.style import _ResolvedStyle

comptime _W = 120
comptime _H = 90


def _canvas(antialiasing: Antialiasing) raises -> Canvas:
    return Canvas(_W, _H, pixel_scale=1.0, antialiasing=antialiasing)


def _assert_tiles_match(mut canvas: Canvas, rows: Int) raises:
    """Replay what `canvas` recorded whole and as windows of `rows` rows,
    and check both give the same pixels."""
    ref backend = canvas._state._backend[]
    var cmds = backend.buffer.commands.copy()
    var whole = MemorySurface(_W, _H)
    backend.cpu.replay(
        backend.resources,
        whole.surface(),
        cmds,
        backend.buffer.clips,
        backend.antialiasing,
        1.0,
    )
    var blank = MemorySurface(_W, _H)
    var frame = backend.cpu._prepare(
        backend.resources,
        blank.surface(),
        cmds,
        backend.buffer.clips,
        backend.antialiasing,
        1.0,
        Transform(),
        False,
        False,
    )
    var scratch = _Scratch()
    var lo = 0
    while lo < _H:
        var hi = min(lo + rows, _H)
        var window = MemorySurface(_W, _H)
        backend.cpu._draw(
            backend.resources,
            frame,
            scratch,
            window.surface(),
            cmds,
            1.0,
            Transform(),
            lo,
            hi,
        )
        for y in range(_H):
            for x in range(_W):
                var inside = y >= lo and y < hi
                assert_equal(
                    window.pixel(x, y),
                    whole.pixel(x, y) if inside else Color.TRANSPARENT,
                    String(
                        "pixel (", x, ", ", y, ") in rows ", lo, "..", hi - 1
                    ),
                )
        lo = hi


def _assert_pool_matches(mut canvas: Canvas, mut pool: _Pool, rows: Int) raises:
    """Replay what `canvas` recorded on the calling thread alone, and in
    tiles of `rows` rows on `pool`, and check both give the same pixels."""
    ref backend = canvas._state._backend[]
    var cmds = backend.buffer.commands.copy()
    var serial = MemorySurface(_W, _H)
    var frame = backend.cpu._prepare(
        backend.resources,
        serial.surface(),
        cmds,
        backend.buffer.clips,
        backend.antialiasing,
        1.0,
        Transform(),
        False,
        False,
    )
    var scratch = _Scratch()
    backend.cpu._draw(
        backend.resources,
        frame,
        scratch,
        serial.surface(),
        cmds,
        1.0,
        Transform(),
        0,
        _H,
    )
    var tiled = MemorySurface(_W, _H)
    backend.cpu._draw_tiles(
        pool,
        backend.resources,
        frame,
        tiled.surface(),
        cmds,
        1.0,
        Transform(),
        rows,
    )
    for y in range(_H):
        for x in range(_W):
            assert_equal(
                tiled.pixel(x, y),
                serial.pixel(x, y),
                String(
                    "pixel (", x, ", ", y, ") on ", pool.threads(), " threads"
                ),
            )


def _for_every_window[draw: def(mut Canvas) raises thin]() raises:
    """Draw with `draw` at each antialiasing level, and compare its replay
    whole with windows of 1, 7, and 32 rows, and with tiles drawn on pools of
    1, 2, and 8 threads."""
    var pools = List[_Pool]()
    for threads in [1, 2, 8]:
        pools.append(_Pool(threads))
    for level in [
        Antialiasing.OFF,
        Antialiasing.LOW,
        Antialiasing.MEDIUM,
        Antialiasing.HIGH,
    ]:
        for rows in [1, 7, 32]:
            var canvas = _canvas(level)
            draw(canvas)
            _assert_tiles_match(canvas, rows)
        for i in range(len(pools)):
            var canvas = _canvas(level)
            draw(canvas)
            _assert_pool_matches(canvas, pools[i], 32)
            # Tiles of 7 rows, which 90 doesn't divide.
            _assert_pool_matches(canvas, pools[i], 7)


def _gradients(mut canvas: Canvas) raises:
    canvas.background(Gradient.linear(Color.RED, Color.BLUE))
    canvas.fill(Gradient.radial(Color.WHITE, Color.GREEN, Color.BLACK))
    canvas.stroke(Color.YELLOW)
    canvas.circle((-20, 5), 30)
    canvas.fill(
        Gradient.linear(Color.ORANGE, Color.PURPLE, direction=Vector.RIGHT)
    )
    canvas.rotate(0.4)
    canvas.rectangle((25, -10), 50, 30)


def test_gradients_match_in_windows() raises -> None:
    _for_every_window[_gradients]()


@fieldwise_init
struct _Rings(Shader):
    """Rings around the origin, coloured by where the pixel lies across
    what it shades."""

    var spacing: Float32

    def color(self, pixel: Pixel) -> Color32:
        var d = pixel.position.distance((0, 0))
        var t = (sin(d / self.spacing) + 1.0) / 2.0
        return Color32(
            UInt8(t * 255.0),
            UInt8(pixel.local.x * 255.0),
            UInt8(pixel.local.y * 255.0),
            200,
        )


def _shaders(mut canvas: Canvas) raises:
    canvas.background(_Rings(3.0))
    canvas.fill(_Rings(2.0))
    canvas.stroke(Color.YELLOW)
    canvas.circle((-20, 5), 30)
    canvas.rotate(0.4)
    canvas.fill(_Rings(5.0))
    canvas.rectangle((25, -10), 50, 30)
    canvas.polygon((-25, -20), (0, 20), (25, -20), (0, 15))


def test_shaders_match_in_windows() raises -> None:
    _for_every_window[_shaders]()


def _clips(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.fill(Color.BLUE)
    with canvas.clip(Circle((-25, 0), 30)):
        with canvas.clip(Rectangle((-15, 10), 40, 40)):
            canvas.rectangle((-25, 0), 80, 80)
    with canvas.clip(Triangle((5, -40), (55, -40), (30, 40)), invert=True):
        canvas.fill(Color.RED.with(alpha=160))
        canvas.circle((30, 0), 35)


def test_nested_and_inverted_clips_match_in_windows() raises -> None:
    _for_every_window[_clips]()


def _text(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.font_size(24)
    canvas.fill(Color.BLACK)
    canvas.shadow(Color.BLUE, offset=Vector(3, -3), blur=4)
    canvas.text("Wave", (-25, 20))
    canvas.shadow(Color.RED, offset=Vector(2, -2), blur=3, inset=True)
    canvas.text("Inset", (-25, -15))
    canvas.rotate(0.5)
    canvas.shadow(Color.GREEN, offset=Vector(3, -3), blur=2, inset=False)
    canvas.text("Turn", (30, 10))
    canvas.shadow(inset=True)
    canvas.text("Both", (25, -25))


def test_text_and_its_shadows_match_in_windows() raises -> None:
    _for_every_window[_text]()


def _picture() raises -> Image:
    """A 16 x 16 image: a red disc on transparent."""
    var source = Canvas(16, 16, pixel_scale=1.0, antialiasing=Antialiasing.OFF)
    source.fill(Color.RED)
    source.circle((0, 0), 7)
    return source.snapshot()


def _images(mut canvas: Canvas) raises:
    var image = _picture()
    canvas.background(Color.WHITE)
    canvas.shadow(Color.BLACK, offset=Vector(6, -6), blur=5)
    canvas.image(image, (-35, 15), 30, 30)
    canvas.shadow(Color.BLUE, offset=Vector(4, -4), blur=3, inset=True)
    canvas.image(image, (-35, -20), 30, 30)
    canvas.rotate(0.6)
    canvas.shadow(Color.BLACK, offset=Vector(6, -6), blur=4, inset=False)
    canvas.image(image, (25, 15), 30, 24)
    canvas.shadow(inset=True)
    canvas.image(image, (25, -20), 30, 24)


def test_images_and_their_shadows_match_in_windows() raises -> None:
    _for_every_window[_images]()


def _lowered_shadows(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.fill(Color.ORANGE)
    canvas.stroke(Color.BLACK)
    canvas.shadow(Color.BLACK, offset=Vector(5, -5), blur=6)
    canvas.polygon((-55, -30), (-15, -40), (-25, 30), (-50, 10))
    canvas.sector((10, 0), 25, 0.3, 2.5)
    canvas.stroke(Color.BLUE, 4)
    canvas.bezier((0, -40), (60, -40), (0, 40), (55, 35))
    canvas.shadow(Color.RED, offset=Vector(3, 3), blur=4, inset=True)
    canvas.polygon((10, -40), (50, -30), (40, -5))


def test_blurred_lowered_shadows_match_in_windows() raises -> None:
    _for_every_window[_lowered_shadows]()


def _blend_modes(mut canvas: Canvas) raises:
    canvas.background(Color.GRAY)
    var modes = [
        BlendMode.NORMAL,
        BlendMode.ADD,
        BlendMode.SUBTRACT,
        BlendMode.MULTIPLY,
        BlendMode.SCREEN,
    ]
    for i in range(len(modes)):
        with canvas.style(
            fill=Color.hsv(Float64(i) * 70, 0.8, 0.9).with(alpha=200),
            blend_mode=modes[i],
        ):
            canvas.circle((-40 + 20 * i, 10 - 8 * i), 25)


def test_blend_modes_match_in_windows() raises -> None:
    _for_every_window[_blend_modes]()


def _assert_rows_hold(mut canvas: Canvas) raises:
    """Draw each command `canvas` recorded alone onto a blank surface, and
    check it changes some pixel and none outside its rows."""
    ref backend = canvas._state._backend[]
    var cmds = backend.buffer.commands.copy()
    for i in range(len(cmds)):
        var one: List[RenderCommand] = [cmds[i].copy()]
        var mem = MemorySurface(_W, _H)
        var frame = backend.cpu._prepare(
            backend.resources,
            mem.surface(),
            one,
            backend.buffer.clips,
            backend.antialiasing,
            1.0,
            Transform(),
            False,
            False,
        )
        var scratch = _Scratch()
        backend.cpu._draw(
            backend.resources,
            frame,
            scratch,
            mem.surface(),
            one,
            1.0,
            Transform(),
            0,
            _H,
        )
        var lo = frame.prepared[0].row_lo
        var hi = frame.prepared[0].row_hi
        var drew = False
        for y in range(_H):
            for x in range(_W):
                if mem.pixel(x, y) != Color.TRANSPARENT:
                    drew = True
                    assert_true(
                        y >= lo and y < hi,
                        String(
                            "command ",
                            i,
                            " wrote row ",
                            y,
                            " outside its rows ",
                            lo,
                            "..",
                            hi - 1,
                        ),
                    )
        assert_true(drew, String("command ", i, " drew nothing"))


def _every_kind(mut canvas: Canvas) raises:
    """Every kind of command, stroked thick with mitred corners, each
    alignment, its outer shadows hard and soft, and its inset shadows."""
    var image = _picture()
    canvas.fill(Color.BLUE)
    canvas.stroke(Color.BLACK, 6)
    canvas.stroke_join(StrokeJoin.MITER)
    canvas.stroke_cap(StrokeCap.SQUARE)
    canvas.font_size(24)
    for align in [StrokeAlign.INSIDE, StrokeAlign.CENTER, StrokeAlign.OUTSIDE]:
        canvas.stroke_alignment(align)
        canvas.rectangle((0, 0), 40, 20)
        canvas.rectangle((0, 0), 40, 20, corner_radius=6)
        canvas.circle((0, 0), 15)
        canvas.ellipse((0, 0), 40, 20)
        # Sharp corners, mitred past the limit.
        canvas.triangle((-30, -10), (30, -4), (-28, -2))
        canvas.sector((0, 0), 25, 0.2, 0.3)
        canvas.polygon((-25, -20), (0, 20), (25, -20), (0, 15))
    canvas.line((-30, -20), (30, 20))
    canvas.bezier((-30, 0), (30, 30), (-30, 30), (30, 0))
    canvas.spline([Point(-30, -10), Point(0, 20), Point(5, -20), Point(30, 10)])
    canvas.arc((0, 0), 20, 0.5, 4.0)
    canvas.capsule((-20, -5), (20, 5), 8)
    canvas.image(image, (0, 0), 30, 20)
    canvas.text("Wg", (0, 0))
    for blur in [0, 6]:
        canvas.shadow(Color.RED, offset=Vector(9, -7), blur=blur, spread=3)
        canvas.rectangle((0, 0), 40, 20)
        canvas.circle((0, 0), 15)
        canvas.triangle((-30, -10), (30, -4), (-28, -2))
        canvas.polygon((-25, -20), (0, 20), (25, -20), (0, 15))
        canvas.line((-30, -20), (30, 20))
        canvas.bezier((-30, 0), (30, 30), (-30, 30), (30, 0))
        canvas.image(image, (0, 0), 30, 20)
        canvas.text("Wg", (0, 0))
    canvas.shadow(Color.RED, offset=Vector(4, -4), blur=3, inset=True)
    canvas.rectangle((0, 0), 40, 20)
    canvas.polygon((-25, -20), (0, 20), (25, -20), (0, 15))
    canvas.image(image, (0, 0), 30, 20)
    canvas.text("Wg", (0, 0))


def test_a_command_writes_only_its_rows() raises -> None:
    for level in [
        Antialiasing.OFF,
        Antialiasing.LOW,
        Antialiasing.MEDIUM,
        Antialiasing.HIGH,
    ]:
        for turn in [0.0, 0.5, 2.0]:
            var canvas = _canvas(level)
            canvas.rotate(turn)
            _every_kind(canvas)
            _assert_rows_hold(canvas)


def test_a_stroke_squashed_flat_writes_only_its_rows() raises -> None:
    # A stroke keeps its thickness in pixels under a transform that can't
    # be undone, so its rows come from its pixels, not its local width.
    # Squashed to a dot, it is one pixel across, the thinnest stroke, so
    # antialiasing is off, where a pixel is the sample.
    var canvas = _canvas(Antialiasing.OFF)
    canvas.stroke(Color.WHITE, 4)
    canvas.stroke_cap(StrokeCap.ROUND)
    canvas.shadow(Color.RED, offset=Vector(0, -10), blur=6)
    with canvas.transform(Transform(scale_x=1, scale_y=0)):
        canvas.line((-30, 0), (30, 0))
        canvas.bezier((-30, 0), (-10, 40), (10, -40), (30, 0))
    with canvas.transform(Transform(translation=Vector(0.5, -20.5))):
        with canvas.transform(Transform(scale=0)):
            canvas.line((-30, 0), (30, 0))
    canvas.shadow(blur=0)
    # A dot one pixel across, on a pixel's centre.
    with canvas.transform(Transform(translation=Vector(0.5, 10.5))):
        with canvas.transform(Transform(scale=0)):
            canvas.line((-30, 0), (30, 0))
    _assert_rows_hold(canvas)


def _alone(
    mut canvas: Canvas, command: Int, width: Int, height: Int, pre: Transform
) raises -> MemorySurface:
    """Command `command` of `canvas` alone, on a surface of its own."""
    ref backend = canvas._state._backend[]
    var one: List[RenderCommand] = [backend.buffer.commands[command].copy()]
    var mem = MemorySurface(width, height)
    var frame = backend.cpu._prepare(
        backend.resources,
        mem.surface(),
        one,
        backend.buffer.clips,
        backend.antialiasing,
        1.0,
        pre,
        False,
        False,
    )
    var scratch = _Scratch()
    backend.cpu._draw(
        backend.resources,
        frame,
        scratch,
        mem.surface(),
        one,
        1.0,
        pre,
        0,
        height,
    )
    return mem^


def _assert_drawn_at_every_edge(mut canvas: Canvas) raises:
    """Move each command `canvas` recorded off each side of a small surface
    until one row or column of its pixels is left, and check they are drawn as
    they are on a surface that holds the whole command. An edge pixel may
    differ by a quarter: where an edge passes through a sample, rounding
    decides which side of it the sample is on."""
    comptime room = 3
    var wide = _W * room
    var high = _H * room
    for i in range(len(canvas._state._backend[].buffer.commands)):
        var whole = _alone(
            canvas, i, wide, high, Transform(translation=Vector(_W, _H))
        )
        var x0 = wide
        var y0 = high
        var x1 = -1
        var y1 = -1
        for y in range(high):
            for x in range(wide):
                if whole.pixel(x, y).alpha >= 128:
                    x0 = min(x0, x)
                    y0 = min(y0, y)
                    x1 = max(x1, x)
                    y1 = max(y1, y)
        assert_true(x1 >= 0, String("command ", i, " drew too little"))
        # The pixel of `whole` in the small surface's corner, each time.
        var corners: List[Tuple[Int, Int]] = [
            (x1, y0),
            (x0 - _W + 1, y0),
            (x0, y1),
            (x0, y0 - _H + 1),
        ]
        for corner in corners:
            var left = corner[0]
            var top = corner[1]
            var part = _alone(
                canvas,
                i,
                _W,
                _H,
                Transform(translation=Vector(_W - left, _H - top)),
            )
            for y in range(_H):
                for x in range(_W):
                    var want = Color.TRANSPARENT
                    var wx = x + left
                    var wy = y + top
                    if wx >= 0 and wx < wide and wy >= 0 and wy < high:
                        want = whole.pixel(wx, wy)
                    var got = part.pixel(x, y)
                    if abs(Int(got.alpha) - Int(want.alpha)) > 64:
                        raise Error(
                            String(
                                "command ",
                                i,
                                " from ",
                                left,
                                ", ",
                                top,
                                " at ",
                                x,
                                ", ",
                                y,
                                ": ",
                                got,
                                ", not ",
                                want,
                            )
                        )


def test_a_command_is_drawn_where_one_line_of_it_shows() raises -> None:
    for turn in [0.0, 0.5]:
        var canvas = _canvas(Antialiasing.MEDIUM)
        canvas.rotate(turn)
        _every_kind(canvas)
        canvas.disable_shadow()
        canvas.stroke_dash(StrokeDash(7, 5))
        canvas.rectangle((0, 0), 40, 20)
        canvas.polygon((-25, -20), (0, 20), (25, -20), (0, 15))
        canvas.bezier((-30, 0), (30, 30), (-30, 30), (30, 0))
        _assert_drawn_at_every_edge(canvas)


def test_a_dash_past_its_shapes_outline_is_drawn_at_every_edge() raises -> None:
    # A rectangle's or a circle's dashes are cut to its outline only where the
    # stroke is thicker than the shape. A square cap otherwise reaches past a
    # circle's rim, and under an uneven scale a dash, as thick in pixels all
    # round, reaches past the sides that are squashed.
    var canvas = _canvas(Antialiasing.MEDIUM)
    canvas.disable_fill()
    canvas.stroke(Color.WHITE, 60)
    canvas.stroke_alignment(StrokeAlign.INSIDE)
    canvas.stroke_cap(StrokeCap.SQUARE)
    canvas.stroke_dash(StrokeDash(8, 500))
    canvas.circle((0, 0), 60)
    canvas.stroke_cap(StrokeCap.FLAT)
    canvas.stroke(thickness=20)
    canvas.stroke_dash(StrokeDash(20, 12))
    with canvas.transform(Transform(scale_x=0.25, scale_y=4)):
        canvas.rectangle((0, 0), 80, 42)
        canvas.circle((0, 0), 20)
        # With a shadow past the shape, hard and then soft.
        for blur in [0, 4]:
            canvas.shadow(Color.RED, offset=Vector(40, 0), blur=blur)
            canvas.rectangle((0, 0), 80, 42)
            canvas.circle((0, 0), 20)
    _assert_drawn_at_every_edge(canvas)


def test_a_clip_changes_no_pixel_it_keeps() raises -> None:
    # Everything drawn through a clip is cut to the clip's box before it is
    # built. A rectangle on whole pixels keeps all of a pixel or none of it, so
    # what it keeps must be exactly what is drawn without it.
    for turn in [0.0, 0.5]:
        for box in [(0, 0, 20, 10), (-24, 13, 8, 30), (31, -20, 6, 6)]:
            var plain = _canvas(Antialiasing.MEDIUM)
            with plain.transform(Transform(rotation=turn)):
                _every_kind(plain)
            var clipped = _canvas(Antialiasing.MEDIUM)
            with clipped.clip(
                Rectangle((box[0], box[1]), box[2], box[3])
            ), clipped.transform(Transform(rotation=turn)):
                _every_kind(clipped)
            var want = plain.snapshot()
            var got = clipped.snapshot()
            for y in range(_H):
                for x in range(_W):
                    # The canvas's y points up from its middle.
                    var from_x = abs(
                        Float64(x) + 0.5 - _W / 2 - Float64(box[0])
                    )
                    var from_y = abs(
                        _H / 2 - Float64(y) - 0.5 - Float64(box[1])
                    )
                    var inside = 2 * from_x < Float64(
                        box[2]
                    ) and 2 * from_y < Float64(box[3])
                    assert_equal(
                        got.pixel(x, y),
                        want.pixel(x, y) if inside else Color.TRANSPARENT,
                        String("turned ", turn, " at ", x, ", ", y),
                    )


def test_what_cannot_be_seen_is_not_prepared() raises -> None:
    # Off each side, then on the surface but outside the clip.
    var canvas = _canvas(Antialiasing.MEDIUM)
    canvas.shadow(Color.BLACK, offset=Vector(2, -2), blur=4)
    for at in [(200, 0), (-200, 0), (0, 200), (0, -200)]:
        canvas.polygon((at[0], at[1]), (at[0] + 30, at[1]), (at[0], at[1] + 30))
        canvas.text("Off", at)
    with canvas.clip(Rectangle((-40, 0), 10, 10)):
        canvas.polygon((20, 0), (50, 0), (20, 30))
        # A shadow that shows, of a shape that doesn't.
        canvas.shadow(offset=Vector(-60, 0))
        canvas.polygon((20, -10), (50, -10), (20, 20))
    ref backend = canvas._state._backend[]
    var cmds = backend.buffer.commands.copy()
    var mem = MemorySurface(_W, _H)
    var frame = backend.cpu._prepare(
        backend.resources,
        mem.surface(),
        cmds,
        backend.buffer.clips,
        backend.antialiasing,
        1.0,
        Transform(),
        False,
        False,
    )
    var last = len(cmds) - 1
    var first = last - 9
    for i in range(first, last):
        ref p = frame.prepared[i]
        var label = String("command ", i - first)
        assert_true(p.misses(0, _H), label)
        assert_false(p.pieces, label)
        assert_false(p.shadow, label)
    ref p = frame.prepared[last]
    assert_false(p.misses(0, _H), "the shadow shows")
    assert_true(p.shadow, "the shadow shows")
    # The clip's 10 pixels and the margin of its box, and the blur's reach.
    assert_true(
        p.shadow.value().mask.width <= 16 + 2 * blur_reach(2.0),
        "cut to the clip's box",
    )
    assert_false(p.pieces, "the shape doesn't")


def test_a_box_past_any_whole_number_is_held() raises -> None:
    # An `Int` holds no end of these boxes, and turning it into one is
    # undefined.
    var surface = PixelBox(0, 0, _W, _H)
    var style = _ResolvedStyle()
    var around = circle_command(Transform(), style, 0, 0, 1e30)
    assert_true(meets(shape_box(around, Transform(), 1.0), surface))
    var beside = circle_command(Transform(), style, 1e30, 0, 10)
    assert_false(meets(shape_box(beside, Transform(), 1.0), surface))
    # What has no box can be anywhere.
    var nowhere = circle_command(Transform(), style, FloatLiteral.nan, 0, 10)
    assert_true(meets(shape_box(nowhere, Transform(), 1.0), surface))


def test_a_small_or_short_frame_draws_on_one_thread() raises -> None:
    assert_true(_draws_in_tiles(1920, 1080, 2))
    assert_false(_draws_in_tiles(1920, 1080, 1), "a clear alone")
    # Many commands draw in tiles on a small frame too.
    assert_true(_draws_in_tiles(160, 120, _TILED_COMMANDS))
    assert_false(_draws_in_tiles(160, 120, _TILED_COMMANDS - 1))
    # A frame of one tile's rows has nothing to share.
    assert_false(_draws_in_tiles(1920, _TILE_ROWS, 1000))
    assert_true(_draws_in_tiles(1920, _TILE_ROWS + 1, 1000))
    # Just above and just below the smallest frame that draws a few
    # commands in tiles.
    assert_true(_draws_in_tiles(_TILED_PIXELS // 100, 100, 2))
    assert_false(_draws_in_tiles(_TILED_PIXELS // 100 - 1, 100, 2))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
