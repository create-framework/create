# canvas.start_recording, run headless: the synthetic clock (16 ms a frame) makes
# every recording deterministic, so frame counts and delays are exact. Each
# scenario is one parameter of the program; the GIF is read back with the
# decoder in _gif_decode.mojo.

from std.testing import TestSuite, assert_raises, assert_equal, assert_true

from std.collections import Set
from std.os import makedirs, remove, rmdir
from std.os.path import exists

from _saves import partial_files, remove_saved
from _gif_decode import DecodedGif, decode_gif
from create import *

comptime _WIDTH = 64
comptime _HEIGHT = 48


def _path(scenario: Int) -> String:
    return "/tmp/create_test_record_" + String(scenario) + ".gif"


struct Recorder[scenario: Int](Program):
    """Red in `__init__`, covered in every `update`, frame 1's included, by a
    shade of grey-blue, with a corner square green while a recording is in
    progress and blue once none is."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        if Self.scenario == 0:
            canvas.start_recording(_path(0), frames=5)
        elif Self.scenario == 1:
            canvas.start_recording(_path(1), seconds=0.5)
        elif Self.scenario == 2 or Self.scenario == 3:
            canvas.start_recording(_path(Self.scenario))
        elif Self.scenario == 4:
            canvas.start_recording(_path(4))
        elif Self.scenario == 5:
            canvas.start_recording(_path(5), frames=2, pixel_scale=0.5)
        elif Self.scenario == 6 or Self.scenario == 7:
            canvas.start_recording(_path(Self.scenario))
        elif Self.scenario == 10:
            canvas.start_recording("/dev/null/capture.gif")
        elif Self.scenario == 11:
            # The top-left corner, the green square in its top-left quarter.
            canvas.start_recording(
                Rectangle((canvas.left() + 8, canvas.top() - 8), 16, 16),
                _path(11),
                frames=2,
            )
        elif Self.scenario == 12:
            # Centred on the right edge, so half past the screen.
            canvas.start_recording(
                Rectangle((canvas.right(), 0), 16, 16), _path(12), frames=2
            )
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var frame = app.time.frame_count()
        if Self.scenario == 2 and frame == 10:
            canvas.stop_recording()
        if Self.scenario == 6 and frame == 3:
            # Mid-recording, the frames go to the .partial file only.
            if len(partial_files(_path(6))) == 0:
                raise Error("no .partial file while recording")
        if Self.scenario == 6 and frame == 5:
            canvas.cancel_recording()
        if Self.scenario == 4 and frame == 6:
            canvas.start_recording(_path(41), frames=3)
        canvas.background(Color(UInt8(frame * 8), UInt8(frame * 8), 100))
        with canvas.style(
            fill=Color.GREEN if canvas.is_recording() else Color.BLUE,
            stroke_enabled=False,
        ):
            canvas.rectangle((canvas.left() + 4, canvas.top() - 4), 8, 8)


def _square(mut canvas: Canvas, index: Int):
    """A black 6x6 square, the `index`th along the middle row from the
    left: its centre is pixel (6 + 8 * index, `_HEIGHT // 2`)."""
    with canvas.style(fill=Color.BLACK, stroke_enabled=False):
        canvas.rectangle(
            (canvas.left() + 6.5 + 8.0 * Float64(index), 0.0), 6, 6
        )


struct Painter[scenario: Int](Program):
    """With the autoclear off: white once, then a square more each frame,
    recorded at 50 fps: from `__init__` on in scenario 0, where a frame lasts
    16 ms, so the second frame shares the first's slot and is never
    captured itself; from the fourth frame on in scenario 1. Scenarios 2
    and 3 are 0 and 1 recorded with a transparent background."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.background(Color.WHITE)
        _square(canvas, 0)
        if Self.scenario == 0 or Self.scenario == 2:
            canvas.start_recording(
                _path(20 + Self.scenario),
                frames=4,
                fps=50,
                transparent=Self.scenario == 2,
            )
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if (
            Self.scenario == 1 or Self.scenario == 3
        ) and app.time.frame_count() == 4:
            canvas.start_recording(
                _path(20 + Self.scenario),
                frames=2,
                fps=50,
                transparent=Self.scenario == 3,
            )
        _square(canvas, app.time.frame_count() - 1)


def _rgb(gif: DecodedGif, frame: Int, x: Int, y: Int) -> Tuple[Int, Int, Int]:
    var o = (y * gif.width + x) * 4
    ref pixels = gif.frames[frame].pixels
    return (Int(pixels[o]), Int(pixels[o + 1]), Int(pixels[o + 2]))


def _painted(gif: DecodedGif, frame: Int, index: Int) raises -> Bool:
    """Whether square `index` is in `frame`, which must be black or white
    there."""
    var c = _rgb(gif, frame, 6 + 8 * index, _HEIGHT // 2)
    if c[0] == 0 and c[1] == 0 and c[2] == 0:
        return True
    assert_equal(c[0], 255)
    assert_equal(c[1], 255)
    assert_equal(c[2], 255)
    return False


def _alpha(gif: DecodedGif, frame: Int, x: Int, y: Int) -> Int:
    return Int(gif.frames[frame].pixels[(y * gif.width + x) * 4 + 3])


struct Mover(Program):
    """A square moving right a step each frame over a gray background,
    recorded with a transparent background and the autoclear on."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.GRAY)
        _square(canvas, 0)
        canvas.start_recording(_path(30), frames=3, transparent=True)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.GRAY)
        _square(canvas, app.time.frame_count() - 1)


struct Still(Program):
    """The same picture every frame, recorded for half a second."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        _square(canvas, 2)
        canvas.start_recording(_path(31), seconds=0.5)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        _square(canvas, 2)


struct GradientMover(Program):
    """A square moving over a picture of far more than 256 colours, so
    every frame is quantised by median cut, recorded until the run ends."""

    var sky: Gradient
    var glow: Gradient

    def draw(self, mut canvas: Canvas, index: Int):
        canvas.background(self.sky)
        with canvas.style(fill=self.glow, stroke_enabled=False):
            canvas.circle((0, 0), 30)
        _square(canvas, index)

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.sky = Gradient.linear(Color(20, 30, 80), Color(250, 150, 90))
        self.glow = Gradient.radial(Color(255, 255, 200), Color(255, 0, 120, 0))
        self.draw(canvas, 0)
        canvas.start_recording(_path(32), fps=50)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.draw(canvas, app.time.frame_count() - 1)


def _delays(gif: DecodedGif) -> Int:
    var total = 0
    for frame in gif.frames:
        total += frame.delay
    return total


def _no_partial(scenario: Int) raises:
    assert_true(
        len(partial_files(_path(scenario))) == 0,
        "a finished recording left its .partial file",
    )


def _write_text(path: String, text: String) raises:
    var f = open(path, "w")
    f.write(text)
    f^.close()


def _corner(image: Image) -> Color:
    return image.pixel(2, 2)


def test_a_frame_limit_records_that_many_frames() raises -> None:
    var last = run_headless[Recorder[0]](
        _WIDTH, _HEIGHT, 30, antialiasing=Antialiasing.OFF
    )
    var gif = decode_gif(_path(0))
    assert_equal(gif.width, _WIDTH)
    assert_equal(gif.height, _HEIGHT)
    assert_true(gif.loops)
    assert_equal(len(gif.frames), 5)
    # Five slots of a 30 fps recording: 16.7 hundredths, rounded once.
    assert_equal(_delays(gif), 17)
    for frame in gif.frames:
        assert_true(frame.delay == 3 or frame.delay == 4)
    # The first frame is the one record was called in: frame 1, which
    # create started and its update drew.
    var middle = ((_HEIGHT // 2) * _WIDTH + _WIDTH // 2) * 4
    assert_equal(Int(gif.frames[0].pixels[middle]), 8)
    assert_equal(Int(gif.frames[0].pixels[middle + 1]), 8)
    assert_equal(Int(gif.frames[0].pixels[middle + 2]), 100)
    # Finished at its fifth frame, long before the run ended.
    assert_equal(_corner(last), Color.BLUE)
    _no_partial(0)


def test_a_time_limit_records_that_much_of_the_run() raises -> None:
    _ = run_headless[Recorder[1]](_WIDTH, _HEIGHT, 60)
    var gif = decode_gif(_path(1))
    # Half a second exactly, however the frames fell into it.
    assert_equal(_delays(gif), 50)
    assert_equal(len(gif.frames), 15)


def test_stop_recording_finishes_the_file_at_once() raises -> None:
    var last = run_headless[Recorder[2]](_WIDTH, _HEIGHT, 20)
    assert_equal(_corner(last), Color.BLUE)
    var gif = decode_gif(_path(2))
    # Frames 1 to 9 at 16 ms each span 0.128 s: slots 0 to 3.
    assert_equal(len(gif.frames), 4)


def test_the_run_ending_finishes_the_file() raises -> None:
    var last = run_headless[Recorder[3]](_WIDTH, _HEIGHT, 20)
    assert_equal(_corner(last), Color.GREEN)
    var gif = decode_gif(_path(3))
    # 21 frames, the last at 0.32 s: slots 0 to 9.
    assert_equal(len(gif.frames), 10)
    _no_partial(3)


def test_cancelling_leaves_no_file_and_the_old_one_untouched() raises -> None:
    _write_text(_path(6), "an older take")
    var last = run_headless[Recorder[6]](_WIDTH, _HEIGHT, 20)
    assert_equal(_corner(last), Color.BLUE)
    _no_partial(6)
    assert_equal(open(_path(6), "r").read(), "an older take")
    remove(_path(6))


def test_a_finished_recording_replaces_an_older_file() raises -> None:
    _write_text(_path(7), "an older take")
    _ = run_headless[Recorder[7]](_WIDTH, _HEIGHT, 10)
    var gif = decode_gif(_path(7))
    assert_true(len(gif.frames) > 0)
    _no_partial(7)


def test_a_new_recording_finishes_the_one_before() raises -> None:
    _ = run_headless[Recorder[4]](_WIDTH, _HEIGHT, 30)
    var first = decode_gif(_path(4))
    # Frames 1 to 5, at 0 to 0.064 s: slots 0 to 1.
    assert_equal(len(first.frames), 2)
    var second = decode_gif(_path(41))
    assert_equal(len(second.frames), 3)


def test_scale_sets_the_recordings_size() raises -> None:
    _ = run_headless[Recorder[5]](_WIDTH, _HEIGHT, 10)
    var gif = decode_gif(_path(5))
    assert_equal(gif.width, _WIDTH // 2)
    assert_equal(gif.height, _HEIGHT // 2)


def test_a_region_recording_holds_only_the_region() raises -> None:
    _ = run_headless[Recorder[11]](_WIDTH, _HEIGHT, 10)
    var gif = decode_gif(_path(11))
    assert_equal(gif.width, 16)
    assert_equal(gif.height, 16)
    assert_equal(len(gif.frames), 2)
    assert_equal(_rgb(gif, 0, 2, 2), (0, 255, 0))
    assert_equal(_rgb(gif, 0, 12, 12)[2], 100)  # the background


def test_a_region_recording_is_black_past_the_screen() raises -> None:
    _ = run_headless[Recorder[12]](_WIDTH, _HEIGHT, 10)
    var gif = decode_gif(_path(12))
    assert_equal(_rgb(gif, 0, 4, 8)[2], 100)  # the background
    assert_equal(_rgb(gif, 0, 12, 8), (0, 0, 0))


def test_with_the_autoclear_off_a_recording_keeps_what_the_screen_keeps() raises -> (
    None
):
    _ = run_headless[Painter[0]](
        _WIDTH, _HEIGHT, 10, antialiasing=Antialiasing.OFF
    )
    var gif = decode_gif(_path(20))
    assert_equal(len(gif.frames), 4)
    # The frames at 0, 32, 48, and 64 ms: squares 0, 0 to 2, 0 to 3, and 0 to
    # 4. Square 1, drawn in the frame no slot captured, is kept all the same,
    # and the white from create stays under them all.
    var last = [0, 2, 3, 4]
    for frame in range(4):
        for index in range(6):
            assert_equal(
                _painted(gif, frame, index),
                index <= last[frame],
                String("frame ", frame, ", square ", index),
            )
    remove(_path(20))


def test_with_the_autoclear_off_a_recording_starts_from_the_screen() raises -> (
    None
):
    # The window is twice the design size, so the first frame is sampled
    # down from the window's pixels.
    _ = run_headless[Painter[1]](
        _WIDTH,
        _HEIGHT,
        10,
        window_size=(_WIDTH * 2, _HEIGHT * 2),
        antialiasing=Antialiasing.OFF,
    )
    var gif = decode_gif(_path(21))
    assert_equal(len(gif.frames), 2)
    # Started in the fourth frame (48 ms): squares 0 to 2 came from the
    # frames before it, which the recording never saw drawn. The fifth
    # shares its slot, so the second is the sixth, at 80 ms.
    for index in range(7):
        assert_equal(
            _painted(gif, 0, index), index <= 3, String("square ", index)
        )
        assert_equal(
            _painted(gif, 1, index), index <= 5, String("square ", index)
        )
    remove(_path(21))


def test_a_transparent_recording_leaves_the_background_out() raises -> None:
    # A 30 fps recording of 16 ms frames: frames 1, 4, and 6, at 0, 48, and
    # 80 ms, the first in each 33 ms slot.
    _ = run_headless[Mover](_WIDTH, _HEIGHT, 10, antialiasing=Antialiasing.OFF)
    var gif = decode_gif(_path(30))
    assert_equal(len(gif.frames), 3)
    var shown = [0, 3, 5]
    for frame in range(3):
        for index in range(6):
            # Only this frame's square: the gray is gone, and so is every
            # square before, which each frame replaces rather than covers.
            var want = 255 if index == shown[frame] else 0
            assert_equal(
                _alpha(gif, frame, 6 + 8 * index, _HEIGHT // 2),
                want,
                String("frame ", frame, ", square ", index),
            )
        assert_equal(_alpha(gif, frame, 2, 2), 0)
    var o = ((_HEIGHT // 2) * _WIDTH + 6) * 4
    assert_equal(Int(gif.frames[0].pixels[o]), 0)  # black
    remove(_path(30))


def test_a_transparent_recording_keeps_ink_with_the_autoclear_off() raises -> (
    None
):
    _ = run_headless[Painter[2]](
        _WIDTH, _HEIGHT, 10, antialiasing=Antialiasing.OFF
    )
    var gif = decode_gif(_path(22))
    assert_equal(len(gif.frames), 4)
    # As in the opaque recording, with the white left out.
    var last = [0, 2, 3, 4]
    for frame in range(4):
        for index in range(6):
            assert_equal(
                _alpha(gif, frame, 6 + 8 * index, _HEIGHT // 2),
                255 if index <= last[frame] else 0,
                String("frame ", frame, ", square ", index),
            )
    remove(_path(22))


def test_a_transparent_recording_starts_transparent() raises -> None:
    # Started in the fourth frame, it holds only what was drawn from then
    # on: the window's picture has the background in it, so it is not used.
    _ = run_headless[Painter[3]](
        _WIDTH, _HEIGHT, 10, antialiasing=Antialiasing.OFF
    )
    var gif = decode_gif(_path(23))
    assert_equal(len(gif.frames), 2)
    for index in range(7):
        assert_equal(
            _alpha(gif, 0, 6 + 8 * index, _HEIGHT // 2),
            255 if index == 3 else 0,
            String("square ", index),
        )
        assert_equal(
            _alpha(gif, 1, 6 + 8 * index, _HEIGHT // 2),
            255 if index >= 3 and index <= 5 else 0,
            String("square ", index),
        )
    remove(_path(23))


def test_a_frame_holds_only_what_changed() raises -> None:
    _ = run_headless[Painter[0]](
        _WIDTH, _HEIGHT, 10, antialiasing=Antialiasing.OFF
    )
    var gif = decode_gif(_path(20))
    assert_equal(gif.frames[0].width, _WIDTH)
    assert_equal(gif.frames[0].height, _HEIGHT)
    # Frame 2 adds squares 1 and 2, centred on x 14 and 22, 6 wide and tall.
    assert_equal(gif.frames[1].left, 11)
    assert_equal(gif.frames[1].width, 14)
    assert_equal(gif.frames[1].height, 6)
    for frame in range(2, 4):
        assert_equal(gif.frames[frame].width, 6)
        assert_equal(gif.frames[frame].height, 6)
    remove(_path(20))


def test_an_unchanged_frame_lengthens_the_one_before() raises -> None:
    _ = run_headless[Still](_WIDTH, _HEIGHT, 60)
    var gif = decode_gif(_path(31))
    assert_equal(len(gif.frames), 1)
    assert_equal(gif.frames[0].delay, 50)
    remove(_path(31))


def test_partial_frames_stay_close_to_a_many_coloured_picture() raises -> None:
    # 10 frames of 16 ms at 50 fps: the last, at 160 ms, is captured.
    var last = run_headless[GradientMover](
        _WIDTH, _HEIGHT, 10, antialiasing=Antialiasing.OFF
    )
    var colours = Set[Int]()
    for y in range(_HEIGHT):
        for x in range(_WIDTH):
            var c = last.pixel(x, y)
            colours.add((Int(c.red) << 16) | (Int(c.green) << 8) | Int(c.blue))
    assert_true(len(colours) > 256, "the picture must need median cut")
    var gif = decode_gif(_path(32))
    assert_true(gif.frames[1].width < _WIDTH, "a partial frame")
    ref shown = gif.frames[len(gif.frames) - 1].pixels
    for y in range(_HEIGHT):
        for x in range(_WIDTH):
            var c = last.pixel(x, y)
            var o = (y * _WIDTH + x) * 4
            assert_true(abs(Int(shown[o]) - Int(c.red)) <= 24)
            assert_true(abs(Int(shown[o + 1]) - Int(c.green)) <= 24)
            assert_true(abs(Int(shown[o + 2]) - Int(c.blue)) <= 24)
    remove(_path(32))


def test_a_gif_that_cannot_be_opened_raises() raises:
    with assert_raises(
        contains=(
            "Canvas.start_recording: cannot create the folder (file exists):"
            " /dev/null"
        )
    ):
        _ = run_headless[Recorder[10]](_WIDTH, _HEIGHT)


comptime _BLOCKED = "/tmp/create_test_record_blocked.gif"
"""A folder where a recording's file should go, so the rename that puts the
finished file in place fails, while its `.partial` file is there."""


struct BlockedRecorder[report: Bool](Program):
    """Records three frames to `_BLOCKED`, which fails as the third is
    presented, at frame 6. With `report`, starts another recording on
    frame 9 and
    catches the failure that raises. Paints green while that is as expected:
    the recording stopped, and the failure reported."""

    var stopped: Bool
    var reported: Bool

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.start_recording(_BLOCKED, frames=3)
        self.stopped = False
        self.reported = not Self.report

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var frame = app.time.frame_count()
        if frame == 8:
            self.stopped = not canvas.is_recording()
        if Self.report and frame == 9:
            try:
                canvas.start_recording(_path(50), frames=1)
            except e:
                self.reported = (
                    "cannot move the finished recording into place" in String(e)
                )
        var expected = self.stopped and self.reported
        canvas.background(Color.GREEN if expected else Color.RED)


def _block() raises:
    if not exists(_BLOCKED):
        makedirs(_BLOCKED)


def test_a_recording_that_fails_to_write_stops_and_reports_it() raises:
    _block()
    var m = run_headless[BlockedRecorder[True]](_WIDTH, _HEIGHT, frames=10)
    rmdir(_BLOCKED)
    assert_equal(m.pixel(_WIDTH // 2, _HEIGHT // 2), Color.GREEN)
    assert_true(len(partial_files(_BLOCKED)) == 0, "the partial file is gone")
    # The next recording, started once the failure was reported, isn't
    # blocked: it starts, and the run ending finishes it.
    assert_true(not exists(_path(50)), "reporting the failure starts nothing")


def test_a_recording_failure_no_call_reports_raises_as_the_run_ends() raises:
    _block()
    with assert_raises(
        contains=(
            "Canvas.start_recording: cannot move the finished recording into"
            " place"
        )
    ):
        _ = run_headless[BlockedRecorder[False]](_WIDTH, _HEIGHT, frames=10)
    rmdir(_BLOCKED)
    assert_true(len(partial_files(_BLOCKED)) == 0, "the partial file is gone")


struct BlockedRestarter(Program):
    """Starts a second recording while the first, to `_BLOCKED`, can't be
    finished."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.start_recording(_BLOCKED)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        if app.time.frame_count() == 5:
            canvas.start_recording(_path(51))


def test_a_recording_that_cannot_start_leaves_no_file() raises:
    remove_saved(_path(51))
    _block()
    with assert_raises(contains="cannot move the finished recording"):
        _ = run_headless[BlockedRestarter](_WIDTH, _HEIGHT, frames=10)
    rmdir(_BLOCKED)
    assert_equal(len(partial_files(_BLOCKED)), 0)
    assert_equal(len(partial_files(_path(51))), 0)


comptime _AGAIN = "/tmp/mojo_create_test_record_again.gif"


struct RecordsAgain(Program):
    """Starts a second recording to the path the first is still writing to:
    red until then, and blue from then on."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.start_recording(_AGAIN)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var again = app.time.frame_count() >= 10
        if app.time.frame_count() == 10:
            canvas.start_recording(_AGAIN)
        canvas.background(Color.BLUE if again else Color.RED)


def test_a_recording_can_start_over_on_the_path_it_writes_to() raises -> None:
    remove_saved(_AGAIN)
    _ = run_headless[RecordsAgain](_WIDTH, _HEIGHT, 20)
    var gif = decode_gif(_AGAIN)
    for i in range(len(gif.frames)):
        assert_equal(_rgb(gif, i, 10, 10)[0], 0)
        assert_equal(_rgb(gif, i, 10, 10)[2], 255)
    assert_equal(len(partial_files(_AGAIN)), 0)
    remove_saved(_AGAIN)


comptime _STILL = "/tmp/mojo_create_test_record_still.gif"


struct RecordsAStill(Program):
    """Red, with no `update` to draw it again."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        canvas.start_recording(_STILL, frames=3)


def test_a_still_program_records_its_picture_in_every_frame() raises -> None:
    _ = run_headless[RecordsAStill](20, 20, 20)
    var gif = decode_gif(_STILL)
    assert_true(len(gif.frames) > 0)
    for i in range(len(gif.frames)):
        assert_equal(_rgb(gif, i, 10, 10)[0], 255)
        assert_equal(_rgb(gif, i, 10, 10)[1], 0)


struct EnlargedRecording[sharp: Bool](Program):
    """With the autoclear off: black on the right half of white, then
    recorded from the second frame on at two pixels to the window's one."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.background(Color.WHITE)
        with canvas.style(fill=Color.BLACK, stroke_enabled=False):
            canvas.rectangle((_WIDTH / 4, 0), _WIDTH / 2, _HEIGHT)
        comptime if Self.sharp:
            canvas.image_scaling(ImageScaling.SHARP)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 2:
            canvas.start_recording(
                _path(31 if Self.sharp else 30), frames=1, pixel_scale=2
            )


def test_a_larger_recording_enlarges_the_last_frame_by_the_style() raises:
    _ = run_headless[EnlargedRecording[False]](
        _WIDTH, _HEIGHT, 4, antialiasing=Antialiasing.OFF
    )
    var smooth = decode_gif(_path(30))
    assert_equal(smooth.width, _WIDTH * 2)
    # A quarter of the way from a white pixel's centre to a black one's.
    var edge = _rgb(smooth, 0, _WIDTH - 1, _HEIGHT)[0]
    assert_true(edge > 150 and edge < 230, String(edge))
    remove(_path(30))
    _ = run_headless[EnlargedRecording[True]](
        _WIDTH, _HEIGHT, 4, antialiasing=Antialiasing.OFF
    )
    var sharp = decode_gif(_path(31))
    assert_equal(_rgb(sharp, 0, _WIDTH - 1, _HEIGHT)[0], 255)
    assert_equal(_rgb(sharp, 0, _WIDTH, _HEIGHT)[0], 0)
    remove(_path(31))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
