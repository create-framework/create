# Coverage the CPU-vs-GPU parity test and the GPU batching tests are both
# blind to: `save_screenshot` and `save_image` replay on the CPU under both
# backends, which lets a GPU frame be captured at a resolution the window never
# had. With the autoclear off they start from the frame target, read back.
# Skips with no GPU device, same as the other GPU tests.

from std.os import remove

from _gif_decode import DecodedGif, decode_gif

from create import *
from create.app.headless import run_headless
from create.drawing.render_backend import RenderBackend
from create.image.image import Image
from std.testing import TestSuite, assert_equal

comptime _SHOT = "/tmp/mojo_create_test_gpu_capture_shot.png"
comptime _SHOT_CPU = "/tmp/mojo_create_test_gpu_capture_shot_cpu.png"
comptime _IMG_CPU = "/tmp/mojo_create_test_gpu_capture_image_cpu.png"
comptime _IMG_GPU = "/tmp/mojo_create_test_gpu_capture_image_gpu.png"


def _saved(path: String) raises -> Image:
    """Read back a file one of these programs wrote, then delete it."""
    var back = Image.load(path)
    remove(path)
    return back^


def _scene(mut canvas: Canvas):
    """A black ground with a 20x20 red square on the origin — the same
    layout `test_canvas.mojo`'s capture tests use, so the sample points
    below are proven-safe coordinates rather than newly guessed ones."""
    canvas.background(Color.BLACK)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    canvas.rectangle((0.0, 0.0), 20.0, 20.0)


struct GPUScreenshot(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        canvas.save_screenshot(_SHOT)


struct CPUScreenshot(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        canvas.save_screenshot(_SHOT_CPU)


def test_gpu_screenshot_matches_cpu_screenshot_byte_for_byte() raises -> None:
    # Both replay the frame on the CPU, at the frame's own pixel size, bars
    # included, so the backend that presents it changes nothing.
    try:
        _ = run_headless[GPUScreenshot](
            width=200,
            height=100,
            frames=1,
            window_size=(640, 480),
            backend=RenderBackend.GPU,
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _ = run_headless[CPUScreenshot](
        width=200, height=100, frames=1, window_size=(640, 480)
    )

    var gpu = _saved(_SHOT)
    var cpu = _saved(_SHOT_CPU)
    assert_equal(gpu.width(), 640)
    assert_equal(gpu.height(), 480)
    assert_equal(gpu.pixel(320, 240), Color.RED)
    assert_equal(gpu.pixel(320, 5), Color.BLACK)
    var a = cpu._pixels[].unsafe_ptr()
    var b = gpu._pixels[].unsafe_ptr()
    for i in range(cpu.width() * cpu.height() * 4):
        assert_equal(Int(a[unsafe_offset=i]), Int(b[unsafe_offset=i]))


struct CaptureImageCPU(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        canvas.save_image(_IMG_CPU)


struct CaptureImageGPU(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        canvas.save_image(_IMG_GPU)


def test_gpu_save_image_matches_cpu_save_image_byte_for_byte() raises -> None:
    var gpu_m: Image
    try:
        gpu_m = run_headless[CaptureImageGPU](
            width=200,
            height=100,
            frames=1,
            window_size=(640, 480),
            backend=RenderBackend.GPU,
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _ = gpu_m^

    # The CPU backend runs unconditionally: it needs no GPU device, and the
    # comparison is meaningless without both files present.
    var cpu_m = run_headless[CaptureImageCPU](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    _ = cpu_m^

    var cpu = _saved(_IMG_CPU)
    var gpu = _saved(_IMG_GPU)
    assert_equal(cpu.width(), gpu.width())
    assert_equal(cpu.height(), gpu.height())
    var a = cpu._pixels[].unsafe_ptr()
    var b = gpu._pixels[].unsafe_ptr()
    for i in range(cpu.width() * cpu.height() * 4):
        assert_equal(Int(a[unsafe_offset=i]), Int(b[unsafe_offset=i]))


comptime _IMG_KEPT = "/tmp/mojo_create_test_gpu_capture_image_kept.png"


struct CaptureAutoclearOffGPU(Program):
    """With the autoclear off, draws a red square on frame 1 only, then a
    green one on frame 3, which it saves."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_stroke()
        if app.time.frame_count() == 1:
            canvas.disable_autoclear()
            canvas.background(Color.BLACK)
            canvas.fill(Color.RED)
            canvas.rectangle((-50.0, 0.0), 20.0, 20.0)
        elif app.time.frame_count() == 3:
            canvas.fill(Color.GREEN)
            canvas.rectangle((50.0, 0.0), 20.0, 20.0)
            canvas.save_image(_IMG_KEPT)


def test_gpu_save_image_with_the_autoclear_off_reads_the_kept_frame() raises:
    # The earlier frames' ink is only in the renderer's frame target, so the
    # save reads it back, multisampled at the default antialiasing.
    try:
        _ = run_headless[CaptureAutoclearOffGPU](
            width=200,
            height=100,
            frames=3,
            window_size=(640, 480),
            backend=RenderBackend.GPU,
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    var img = _saved(_IMG_KEPT)
    assert_equal(img.pixel(50, 50), Color.RED)
    assert_equal(img.pixel(150, 50), Color.GREEN)
    assert_equal(img.pixel(100, 50), Color.BLACK)


struct RecordFrames[path: StaticString, transparent: Bool = False](Program):
    """Records three frames of the scene, moving the square each frame."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        canvas.start_recording(
            String(Self.path), frames=3, transparent=Self.transparent
        )
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        with canvas.transform(
            Transform(translation=Vector(Float64(app.time.frame_count()), 0.0))
        ):
            _scene(canvas)


comptime _GIF_CPU = "/tmp/mojo_create_test_gpu_capture_record_cpu.gif"
comptime _GIF_GPU = "/tmp/mojo_create_test_gpu_capture_record_gpu.gif"


def test_gpu_recording_matches_cpu_recording_byte_for_byte() raises -> None:
    # A recording replays each frame on the CPU under either backend, as
    # save_image does, so the two files are the same bytes.
    try:
        _ = run_headless[RecordFrames[_GIF_GPU]](
            width=200,
            height=100,
            frames=8,
            window_size=(640, 480),
            backend=RenderBackend.GPU,
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _ = run_headless[RecordFrames[_GIF_CPU]](
        width=200, height=100, frames=8, window_size=(640, 480)
    )
    var cpu = open(_GIF_CPU, "r").read_bytes()
    var gpu = open(_GIF_GPU, "r").read_bytes()
    remove(_GIF_CPU)
    remove(_GIF_GPU)
    assert_equal(len(cpu), len(gpu))
    for i in range(len(cpu)):
        assert_equal(cpu[i], gpu[i])


def test_a_transparent_gpu_recording_matches_the_cpu_one() raises -> None:
    try:
        _ = run_headless[RecordFrames[_GIF_GPU, True]](
            width=200,
            height=100,
            frames=8,
            window_size=(640, 480),
            backend=RenderBackend.GPU,
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _ = run_headless[RecordFrames[_GIF_CPU, True]](
        width=200, height=100, frames=8, window_size=(640, 480)
    )
    var cpu = open(_GIF_CPU, "r").read_bytes()
    var gpu = open(_GIF_GPU, "r").read_bytes()
    remove(_GIF_CPU)
    remove(_GIF_GPU)
    assert_equal(len(cpu), len(gpu))
    for i in range(len(cpu)):
        assert_equal(cpu[i], gpu[i])


comptime _GIF_RESTART = "/tmp/mojo_create_test_gpu_capture_restart.gif"


struct PaintAcrossARestart(Program):
    """With the autoclear off, white and then a red square more each
    frame, recorded at 50 fps; the third frame changes the antialiasing,
    which on the GPU starts the kept picture over from transparent."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.background(Color.WHITE)
        PaintAcrossARestart._square(canvas, 0)
        canvas.start_recording(_GIF_RESTART, frames=4, fps=50)
        self._unused = 0

    @staticmethod
    def _square(mut canvas: Canvas, index: Int):
        with canvas.style(fill=Color.RED, stroke_enabled=False):
            canvas.rectangle(
                (canvas.left() + 6.5 + 8.0 * Float64(index), 0.0), 6, 6
            )

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 3:
            canvas.set_antialiasing(Antialiasing.OFF)
        PaintAcrossARestart._square(canvas, app.time.frame_count() - 1)


def _mid_rgb(gif: DecodedGif, frame: Int, x: Int) -> Int:
    """Pixel `x` of `frame`'s middle row, as 0xRRGGBB."""
    var o = ((gif.height // 2) * gif.width + x) * 4
    ref p = gif.frames[frame].pixels
    return (Int(p[o]) << 16) | (Int(p[o + 1]) << 8) | Int(p[o + 2])


def test_a_gpu_restart_starts_an_autoclear_off_recording_over() raises -> None:
    try:
        _ = run_headless[PaintAcrossARestart](
            width=64, height=48, frames=10, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    var gif = decode_gif(_GIF_RESTART)
    remove(_GIF_RESTART)
    assert_equal(len(gif.frames), 4)

    # Before the change (frame 1 at 0 ms): square 0 on white.
    assert_equal(_mid_rgb(gif, 0, 6), 0xFF0000)
    assert_equal(_mid_rgb(gif, 0, 6 + 8), 0xFFFFFF)
    # From the change (frame 3, at 32 ms) on: only what was drawn since,
    # on the transparent black the GPU's picture starts over from.
    assert_equal(_mid_rgb(gif, 1, 6 + 8 * 2), 0xFF0000)
    assert_equal(
        _mid_rgb(gif, 1, 6), 0x000000
    )  # square 0 and the white are gone
    assert_equal(_mid_rgb(gif, 1, 6 + 8 * 3), 0x000000)
    assert_equal(_mid_rgb(gif, 2, 6 + 8 * 2), 0xFF0000)
    assert_equal(_mid_rgb(gif, 2, 6 + 8 * 3), 0xFF0000)


comptime _GIF_SEED = "/tmp/mojo_create_test_gpu_capture_seed.gif"


struct PaintThenRecord(Program):
    """With the autoclear off, white and then a red square more each frame,
    recording two frames from the fourth on."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.background(Color.WHITE)
        PaintAcrossARestart._square(canvas, 0)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 4:
            canvas.start_recording(_GIF_SEED, frames=2, fps=50)
        PaintAcrossARestart._square(canvas, app.time.frame_count() - 1)


def test_a_gpu_autoclear_off_recording_starts_from_the_screen() raises -> None:
    # The first frame is read back from the GPU's drawable, twice the
    # design size, and sampled down to the recording's.
    try:
        _ = run_headless[PaintThenRecord](
            width=64,
            height=48,
            frames=10,
            window_size=(128, 96),
            backend=RenderBackend.GPU,
            antialiasing=Antialiasing.OFF,
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    var gif = decode_gif(_GIF_SEED)
    remove(_GIF_SEED)
    assert_equal(len(gif.frames), 2)
    # Frames 4 and 6, as in test_record: squares 0 to 3, then 0 to 5.
    for index in range(7):
        var want = 0xFF0000 if index <= 3 else 0xFFFFFF
        assert_equal(_mid_rgb(gif, 0, 6 + 8 * index), want)
        want = 0xFF0000 if index <= 5 else 0xFFFFFF
        assert_equal(_mid_rgb(gif, 1, 6 + 8 * index), want)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
