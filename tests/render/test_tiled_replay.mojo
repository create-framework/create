"""The CPU replay drawn a window of rows at a time.

Each test draws a frame on an offscreen canvas, then replays its commands
onto blank surfaces: whole, as `CpuReplay.replay` does, and prepared once
and drawn a window of a few rows at a time, each onto a blank surface of its
own. A window must match the whole replay byte for byte inside its rows and
leave every other row untouched, so the windows drawn in any order, or at
once, give the whole replay.

A 120 x 90 canvas, at one pixel to the unit: screen x in -60..60, y in
-45..45, y up. Its 90 rows are divided by none of the window heights but 1.
"""

from std.testing import TestSuite, assert_equal

from create import *
from create.math.transform import Transform
from create.render._cpu_replay import _Scratch
from create.render._surface import MemorySurface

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


def _for_every_window[draw: def(mut Canvas) raises thin]() raises:
    """Draw with `draw` at each antialiasing level, and compare its replay
    whole with windows of 1, 7 and 32 rows."""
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


def _clips(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.fill(Color.BLUE)
    with canvas.clip(Circle((-25, 0), 30)):
        with canvas.clip(Rectangle((-15, 10), 40, 40)):
            canvas.rectangle((-25, 0), 80, 80)
    with canvas.clip(Triangle((5, -40), (55, -40), (30, 40)), invert=True):
        canvas.fill(Color.RED.with_alpha(160))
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
            fill=Color.hsv(Float64(i) * 70, 0.8, 0.9).with_alpha(200),
            blend_mode=modes[i],
        ):
            canvas.circle((-40 + 20 * i, 10 - 8 * i), 25)


def test_blend_modes_match_in_windows() raises -> None:
    _for_every_window[_blend_modes]()


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
