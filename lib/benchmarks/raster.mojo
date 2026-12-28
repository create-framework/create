"""Timings for the CPU raster path, headless.

    pixi run benchmark raster

No window: this drives `_raster.mojo` and the CPU replay directly over a
`MemorySurface`, so it measures rasterisation alone, with no SDL present and
no event pump. `pixi run benchmark frame --cpu` is the other half of the
picture: a sketch through the real window loop, which is what a program
actually pays.

It has three parts:

- **Primitives**, at 1920x1080: the raster calls on their own, on the calling
  thread, and the image filters on a 1024x1024 image.
- **Replays**: each frame recorded once through a `Canvas` with a 1280x720
  design, then replayed at 1920x1080 (pixel scale 1.5) and 2560x1440 (pixel
  scale 2), at antialiasing `OFF` and `MEDIUM`. Each replay is timed on the
  calling thread alone and in tiles on the pool, `thread_count()` threads,
  so the last column is what the tiles gain.
- **Recording**: the `Canvas` calls that record each of those frames, which a
  program pays every frame before the replay.

Every case seeds `Random(1234)`, so every run measures the same geometry.
Times are ms a frame, the mean over the repetitions.
"""

from std.time import perf_counter_ns

from create import *
from create.drawing._cpu_replay import _TILE_ROWS, _Scratch
from create.drawing._pool import _Pool, thread_count
from create.drawing._raster import (
    blit_alpha,
    blit_image,
    fill_all,
    fill_pixels,
    fill_quad,
)
from create.drawing._curve import stroke_segment
from create.drawing._surface import MemorySurface

comptime W = 1920
comptime H = 1080
comptime REPS = 20
comptime SHAPES = 2000

comptime DESIGN_WIDTH = 1280
comptime DESIGN_HEIGHT = 720
comptime REPLAYS = 10
"""Repetitions of each replay, which cost more than a primitive."""


def three_decimals(v: Float64) -> String:
    return String(Float64(Int(v * 1000.0 + 0.5)) / 1000.0)


def report(label: String, t0: Int, t1: Int, reps: Int = REPS):
    var per = Float64(t1 - t0) / 1.0e6 / Float64(reps)
    print(label + three_decimals(per) + " ms")


def fill_bench():
    var mem = MemorySurface(W, H)

    var t0 = perf_counter_ns()
    for _ in range(REPS):
        var s = mem.surface()
        fill_all(s, Color(10, 20, 30))
    var t1 = perf_counter_ns()
    report("fill_all opaque              ", t0, t1)

    t0 = perf_counter_ns()
    for _ in range(REPS):
        var s = mem.surface()
        fill_all(s, Color(10, 20, 30, 192))
    t1 = perf_counter_ns()
    report("fill_all alpha               ", t0, t1)

    t0 = perf_counter_ns()
    for _ in range(REPS):
        var s = mem.surface()
        fill_pixels(s, 0, 0, W, H, Color(10, 20, 30))
    t1 = perf_counter_ns()
    report("fill_pixels opaque           ", t0, t1)

    t0 = perf_counter_ns()
    for _ in range(REPS):
        var s = mem.surface()
        fill_pixels(s, 0, 0, W, H, Color(10, 20, 30, 192))
    t1 = perf_counter_ns()
    report("fill_pixels alpha            ", t0, t1)


def image_bench():
    comptime SW = 64
    comptime SH = 64
    var src = List[UInt8](length=SW * SH * 4, fill=0)
    var sp = src.unsafe_ptr()
    for i in range(SW * SH):
        sp[unsafe_offset=i * 4] = 200
        sp[unsafe_offset=i * 4 + 1] = 80
        sp[unsafe_offset=i * 4 + 2] = 80
        sp[unsafe_offset=i * 4 + 3] = 255

    var mem = MemorySurface(W, H)

    var t0 = perf_counter_ns()
    for _ in range(REPS):
        var s = mem.surface()
        for row in range(0, H, 260):
            for col in range(0, W, 260):
                blit_image(s, sp, SW, SH, col, row, 256, 256)
    var t1 = perf_counter_ns()
    report("image blit, upscaled 4x      ", t0, t1)

    t0 = perf_counter_ns()
    for _ in range(REPS):
        var s = mem.surface()
        for row in range(0, H, 20):
            for col in range(0, W, 20):
                blit_image(s, sp, SW, SH, col, row, 16, 16)
    t1 = perf_counter_ns()
    report("image blit, downscaled 4x    ", t0, t1)

    t0 = perf_counter_ns()
    for _ in range(REPS):
        var s = mem.surface()
        for row in range(0, H - SH, 66):
            for col in range(0, W - SW, 66):
                blit_image(s, sp, SW, SH, col, row, SW, SH)
    t1 = perf_counter_ns()
    report("image blit, 1:1 opaque       ", t0, t1)

    # A sprite: an opaque disc with a soft rim, transparent outside it.
    var sprite = List[UInt8](length=SW * SH * 4, fill=0)
    var pp = sprite.unsafe_ptr()
    for y in range(SH):
        for x in range(SW):
            var dx = Float64(x) - 31.5
            var dy = Float64(y) - 31.5
            var d = (dx * dx + dy * dy) ** 0.5
            var a = max(0.0, min(1.0, 30.0 - d))
            var i = (y * SW + x) * 4
            pp[unsafe_offset=i] = 80
            pp[unsafe_offset=i + 1] = 200
            pp[unsafe_offset=i + 2] = 120
            pp[unsafe_offset=i + 3] = UInt8(Int(a * 255.0 + 0.5))

    t0 = perf_counter_ns()
    for _ in range(REPS):
        var s = mem.surface()
        for row in range(0, H - SH, 66):
            for col in range(0, W - SW, 66):
                blit_image(s, pp, SW, SH, col, row, SW, SH)
    t1 = perf_counter_ns()
    report("image blit, 1:1 sprite       ", t0, t1)

    # A glyph-like coverage mask: the sprite's alpha alone.
    var mask = List[UInt8](length=SW * SH, fill=0)
    for i in range(SW * SH):
        mask[i] = sprite[i * 4 + 3]
    var mp = mask.unsafe_ptr()
    t0 = perf_counter_ns()
    for _ in range(REPS):
        var s = mem.surface()
        for row in range(0, H - SH, 66):
            for col in range(0, W - SW, 66):
                blit_alpha(s, mp, SW, SH, col, row, Color(240, 240, 240, 230))
    t1 = perf_counter_ns()
    report("alpha mask blit              ", t0, t1)


def image_filter_bench():
    comptime SIDE = 1024
    comptime FILTER_REPS = 5
    var bytes = List[UInt8](capacity=SIDE * SIDE * 4)
    var rng = Random(1234)
    for _ in range(SIDE * SIDE):
        bytes.append(UInt8(rng.int(0, 255)))
        bytes.append(UInt8(rng.int(0, 255)))
        bytes.append(UInt8(rng.int(0, 255)))
        bytes.append(UInt8(rng.int(0, 255)))
    var image = Image.from_rgba(SIDE, SIDE, bytes)
    var t0 = perf_counter_ns()
    for _ in range(FILTER_REPS):
        _ = image.gray()
    var t1 = perf_counter_ns()
    report("gray, 1024x1024              ", t0, t1, FILTER_REPS)
    t0 = perf_counter_ns()
    for _ in range(FILTER_REPS):
        _ = image.erode()
    t1 = perf_counter_ns()
    report("erode, 1024x1024             ", t0, t1, FILTER_REPS)
    t0 = perf_counter_ns()
    for _ in range(FILTER_REPS):
        _ = image.dilate()
    t1 = perf_counter_ns()
    report("dilate, 1024x1024            ", t0, t1, FILTER_REPS)
    t0 = perf_counter_ns()
    for _ in range(FILTER_REPS):
        _ = image.edges()
    t1 = perf_counter_ns()
    report("edges, 1024x1024             ", t0, t1, FILTER_REPS)


def line_bench():
    var mem = MemorySurface(W, H)
    var c = Color(200, 60, 60, 192)

    var t0 = perf_counter_ns()
    for _ in range(REPS):
        var s = mem.surface()
        var rng = Random(1234)
        for _i in range(SHAPES):
            var x = rng.float(-900.0, 900.0)
            var y = rng.float(-500.0, 500.0)
            var len = rng.float(20.0, 80.0)
            var quad = stroke_segment(
                Point(x, y), Point(x + len, y + len * 0.3), 6.0
            )
            ref q = quad.value()
            var qx: Array[Float64, 4] = [q[0].x, q[1].x, q[2].x, q[3].x]
            var qy: Array[Float64, 4] = [q[0].y, q[1].y, q[2].y, q[3].y]
            fill_quad(s, qx, qy, c)
    var t1 = perf_counter_ns()
    report("2000 thick alpha lines        ", t0, t1)


def cases() -> List[String]:
    """The replay cases' names, in `draw_case`'s order."""
    return [
        "2000 rects, alpha",
        "2000 circles, alpha",
        "2000 triangles, alpha",
        "2000 rects turned, alpha",
        "20 stroked circles r133",
        "200 gradient rects",
        "60 text lines",
        "200 shadowed rects",
        "200 shadowed lines",
        "full-frame shader",
        "200 pattern rects",
        "200 images turned",
        "60 text lines turned",
        "200 inset shadowed rects",
        "2000 ellipses, alpha",
        "20 stroked ellipses r200",
        "200 rounded polygons",
        "50 stroked shapes, a hole",
    ]


@fieldwise_init
struct Ripple(Shader):
    """A cheap shader of the kind a sketch fills a frame with: rings of
    colour around a point, a `sin` and a `sqrt` a pixel."""

    var center: Point32

    def color(self, pixel: Pixel) -> Color32:
        var d = pixel.position.distance(self.center)
        var t = (sin(d / 6.0) + 1.0) / 2.0
        return Color32(UInt8(t * 255.0), UInt8(pixel.local.x * 255.0), 120)


@fieldwise_init
struct Scanlines(Shader):
    """A filter of the kind a sketch ends its frame with: every other row
    darkened, read through `sample` with a little sideways smear."""

    def color(self, pixel: Pixel) -> Color32:
        var c = pixel.sample(pixel.position + Vector32(0.5, 0))
        if Int(pixel.position.y) % 2 == 0:
            return c.lerp(Color32.BLACK, 0.4)
        return c


def blob(x: Float64, y: Float64, size: Float64) -> Shape:
    """A shape of four curves about `(x, y)`, with a round hole."""
    return (
        Path((x - size, y))
        .bezier_to((x - size, y + size), (x, y + size * 0.6), (x, y + size))
        .bezier_to(
            (x + size * 0.5, y + size), (x + size, y + size), (x + size, y)
        )
        .bezier_to((x + size, y - size), (x, y - size * 0.6), (x, y - size))
        .bezier_to(
            (x - size * 0.5, y - size), (x - size, y - size), (x - size, y)
        )
        .close()
        .add(Circle((x, y), size * 0.3))
    )


def draw_case(mut canvas: Canvas, kind: Int) raises:
    """Record replay case `kind` of `cases()` on `canvas`, in design units."""
    var rng = Random(1234)
    if kind == 5:
        canvas.background(Gradient.linear(Color(20, 24, 40), Color(60, 30, 70)))
    else:
        canvas.background(Color(0x10, 0x12, 0x18))
    if kind <= 3:
        canvas.disable_stroke()
        canvas.fill(Color(200, 60, 60, 192))
        if kind == 3:
            canvas.rotate(PI / 4.0)
        for _ in range(SHAPES):
            var x = rng.float(-600.0, 600.0)
            var y = rng.float(-330.0, 330.0)
            var size = rng.float(5.0, 23.0)
            if kind == 0 or kind == 3:
                canvas.rectangle((x, y), size, size * 0.7)
            elif kind == 1:
                canvas.circle((x, y), size * 0.5)
            else:
                canvas.triangle(
                    (x, y + size), (x - size, y - size), (x + size, y - size)
                )
    elif kind == 4:
        canvas.fill(Color(200, 60, 60, 192))
        canvas.stroke(Color(240, 240, 240), 2)
        for _ in range(20):
            canvas.circle(
                (rng.float(-470.0, 470.0), rng.float(-200.0, 200.0)), 133
            )
    elif kind == 5:
        canvas.disable_stroke()
        for _ in range(200):
            var x = rng.float(-600.0, 600.0)
            var y = rng.float(-330.0, 330.0)
            canvas.fill(
                Gradient.linear(
                    Color(255, 200, 60, 220),
                    Color(60, 120, 255, 220),
                    direction=Vector.RIGHT,
                )
            )
            canvas.rectangle((x, y), rng.float(40.0, 160.0), 60)
    elif kind == 9:
        canvas.background(Ripple((100, 50)))
    elif kind == 10:
        canvas.disable_stroke()
        var bytes = List[UInt8](capacity=16 * 16 * 4)
        for i in range(16 * 16):
            bytes.append(UInt8(i % 16 * 16))
            bytes.append(UInt8(i // 16 * 16))
            bytes.append(160)
            bytes.append(220)
        canvas.fill(Pattern(Image.from_rgba(16, 16, bytes), width=24))
        for _ in range(200):
            var x = rng.float(-600.0, 600.0)
            var y = rng.float(-330.0, 330.0)
            canvas.rectangle((x, y), rng.float(40.0, 160.0), 60)
    elif kind == 11:
        var bytes = List[UInt8](capacity=64 * 64 * 4)
        for i in range(64 * 64):
            bytes.append(UInt8(i % 64 * 4))
            bytes.append(UInt8(i // 64 * 4))
            bytes.append(160)
            bytes.append(255)
        var image = Image.from_rgba(64, 64, bytes)
        canvas.rotate(PI / 6.0)
        for _ in range(200):
            canvas.image(
                image, (rng.float(-600.0, 600.0), rng.float(-330.0, 330.0))
            )
    elif kind == 12:
        canvas.fill(Color.WHITE)
        canvas.font_size(16)
        canvas.rotate(PI / 12.0)
        for i in range(60):
            canvas.text(
                "2000 shapes, two images and sixty lines of text, this one",
                (
                    -600.0 + Float64(i % 2) * 620.0,
                    340.0 - Float64(i // 2) * 22.0,
                ),
            )
    elif kind == 13:
        canvas.disable_stroke()
        canvas.shadow(color=Color(0, 0, 0, 160), blur=8, inset=True)
        canvas.fill(Color(200, 60, 60))
        for _ in range(200):
            var x = rng.float(-600.0, 600.0)
            var y = rng.float(-330.0, 330.0)
            canvas.rectangle((x, y), rng.float(40.0, 160.0), 60)
    elif kind == 7 or kind == 8:
        canvas.shadow(color=Color(0, 0, 0, 120), blur=12)
        canvas.fill(Color(200, 60, 60))
        canvas.stroke(Color(240, 240, 240), 4)
        canvas.stroke_cap(StrokeCap.ROUND)
        for _ in range(200):
            var x = rng.float(-600.0, 600.0)
            var y = rng.float(-330.0, 330.0)
            if kind == 7:
                canvas.rectangle((x, y), rng.float(20.0, 80.0), 40)
            else:
                canvas.line((x, y), (x + rng.float(20.0, 80.0), y + 30.0))
    elif kind == 14:
        canvas.disable_stroke()
        canvas.fill(Color(200, 60, 60, 192))
        for _ in range(SHAPES):
            var x = rng.float(-600.0, 600.0)
            var y = rng.float(-330.0, 330.0)
            var size = rng.float(5.0, 23.0)
            canvas.ellipse((x, y), size, size * 0.7)
    elif kind >= 15:
        canvas.fill(Color(200, 60, 60, 192))
        canvas.stroke(Color(240, 240, 240), 2)
        if kind == 15:
            for _ in range(20):
                var x = rng.float(-400.0, 400.0)
                var y = rng.float(-220.0, 220.0)
                canvas.ellipse((x, y), 400, 200)
        elif kind == 16:
            for _ in range(200):
                var x = rng.float(-600.0, 600.0)
                var y = rng.float(-330.0, 330.0)
                var s = rng.float(15.0, 40.0)
                canvas.polygon(
                    (x, y + s),
                    (x + s, y + s * 0.2),
                    (x + s * 0.6, y - s),
                    (x - s * 0.6, y - s),
                    (x - s, y + s * 0.2),
                    corner_radius=s * 0.25,
                )
        else:
            for _ in range(50):
                var x = rng.float(-560.0, 560.0)
                var y = rng.float(-300.0, 300.0)
                canvas.draw(blob(x, y, rng.float(20.0, 60.0)))
    else:
        canvas.fill(Color.WHITE)
        canvas.font_size(16)
        for i in range(60):
            canvas.text(
                "2000 shapes, two images and sixty lines of text, this one",
                (
                    -600.0 + Float64(i % 2) * 620.0,
                    340.0 - Float64(i // 2) * 22.0,
                ),
            )


def time_replay(
    mut canvas: Canvas, scale: Float64, mut pool: _Pool, rows: Int
) raises -> Tuple[Float64, Float64]:
    """What replaying `canvas`'s frame costs, in ms: on the calling thread
    alone, and in tiles of `rows` rows on `pool`. Both prepare the frame
    each time, as a replay does."""
    ref backend = canvas._state._backend[]
    var cmds = backend.buffer.commands.copy()
    var width = Int(canvas.width() * scale)
    var height = Int(canvas.height() * scale)
    var mem = MemorySurface(width, height)
    var scratch = _Scratch()
    var times = List[Float64]()
    for tiled in [False, True]:
        # Once untimed, so the glyph and shadow caches are warm.
        for rep in range(REPLAYS + 1):
            if rep == 1:
                times.append(Float64(perf_counter_ns()))
            var frame = backend.cpu._prepare(
                backend.resources,
                mem.surface(),
                cmds,
                backend.buffer.clips,
                backend.antialiasing,
                scale,
                Transform(),
                False,
                False,
            )
            if tiled:
                backend.cpu._draw_tiles(
                    pool,
                    backend.resources,
                    frame,
                    mem.surface(),
                    cmds,
                    scale,
                    Transform(),
                    rows,
                )
            else:
                backend.cpu._draw(
                    backend.resources,
                    frame,
                    scratch,
                    mem.surface(),
                    cmds,
                    scale,
                    Transform(),
                    0,
                    height,
                )
        times.append(Float64(perf_counter_ns()))
    var serial = (times[1] - times[0]) / 1.0e6 / Float64(REPLAYS)
    var tiles = (times[3] - times[2]) / 1.0e6 / Float64(REPLAYS)
    return (serial, tiles)


def pad(text: String, width: Int) -> String:
    var out = text
    while out.byte_length() < width:
        out += " "
    return out


def replay_bench(mut pool: _Pool, rows: Int) raises:
    for scale in [1.5, 2.0]:
        print(
            "\nreplay, "
            + String(Int(Float64(DESIGN_WIDTH) * scale))
            + "x"
            + String(Int(Float64(DESIGN_HEIGHT) * scale))
            + ", tiles of "
            + String(rows)
            + " rows:"
            + "  1 thread  "
            + String(pool.threads())
            + " threads"
        )
        var names = cases()
        for level in [Antialiasing.OFF, Antialiasing.MEDIUM]:
            for kind in range(len(names)):
                var canvas = Canvas(
                    DESIGN_WIDTH,
                    DESIGN_HEIGHT,
                    pixel_scale=scale,
                    antialiasing=level,
                )
                draw_case(canvas, kind)
                var t = time_replay(canvas, scale, pool, rows)
                print(
                    pad(names[kind] + ", " + String(level), 48)
                    + pad(three_decimals(t[0]) + " ms", 12)
                    + pad(three_decimals(t[1]) + " ms", 12)
                    + "x"
                    + String(Float64(Int(t[0] / t[1] * 10.0 + 0.5)) / 10.0)
                )


def record_bench() raises:
    """What recording each frame costs, in ms: `draw_case` on a canvas whose
    last frame has been dropped, which is where a frame starts."""
    print("\nrecording, pixel scale 1.5")
    var names = cases()
    for kind in range(len(names)):
        var canvas = Canvas(DESIGN_WIDTH, DESIGN_HEIGHT, pixel_scale=1.5)
        var total = 0
        # Once untimed, so the command buffer has grown.
        for rep in range(REPS + 1):
            canvas._state._backend[].buffer.commands.clear()
            with canvas.transform(), canvas.style():
                var t0 = perf_counter_ns()
                draw_case(canvas, kind)
                if rep > 0:
                    total += Int(perf_counter_ns() - t0)
        report(pad(names[kind], 48), 0, total)


def filter_bench() raises:
    """What a filter over the whole frame costs, in ms: the replay of a
    frame with `Scanlines` at its end, less the replay of the frame without
    it, each replayed whole as the window's present does, on the pool."""
    print("\nfilter over the whole frame, " + String(W) + "x" + String(H))
    var times = List[Float64]()
    for filtered in [False, True]:
        var canvas = Canvas(DESIGN_WIDTH, DESIGN_HEIGHT, pixel_scale=1.5)
        draw_case(canvas, 4)
        if filtered:
            canvas.filter(Scanlines())
        ref backend = canvas._state._backend[]
        var cmds = backend.buffer.commands.copy()
        var mem = MemorySurface(W, H)
        for rep in range(REPLAYS + 1):
            if rep == 1:
                times.append(Float64(perf_counter_ns()))
            backend.cpu.replay(
                backend.resources,
                mem.surface(),
                cmds,
                backend.buffer.clips,
                backend.antialiasing,
                1.5,
            )
        times.append(Float64(perf_counter_ns()))
    var plain = (times[1] - times[0]) / 1.0e6 / Float64(REPLAYS)
    var with_filter = (times[3] - times[2]) / 1.0e6 / Float64(REPLAYS)
    print(
        pad("20 stroked circles", 48)
        + pad(three_decimals(plain) + " ms", 12)
        + "with the filter "
        + three_decimals(with_filter)
        + " ms, the filter "
        + three_decimals(with_filter - plain)
        + " ms"
    )


def main() raises:
    print("primitives, " + String(W) + "x" + String(H) + ", 1 thread")
    fill_bench()
    image_bench()
    image_filter_bench()
    line_bench()
    var pool = _Pool(thread_count())
    replay_bench(pool, _TILE_ROWS)
    record_bench()
    filter_bench()
