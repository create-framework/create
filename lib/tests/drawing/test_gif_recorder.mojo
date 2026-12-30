"""The thread a recording's frames are encoded and written on: that it makes
the file the calling thread would, and how it ends early."""

from std.os import getenv, setenv
from std.os.path import exists
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)

from _saves import partial_files, remove_saved
from create import *
from create.drawing._gif import GifWriter
from create.drawing._gif_recorder import GifRecorder

comptime _WIDTH = 160
comptime _HEIGHT = 90
comptime _FRAMES = 24
"""Several times what may wait for the thread, so the queue fills."""


def _path(name: String) -> String:
    return String("/tmp/create_test_gif_recorder_", name, ".gif")


def _frame(index: Int) -> List[UInt8]:
    """Noise, the slowest picture to encode, over the left of a frame whose
    right only changes every fourth one. A quarter of it is transparent."""
    var random = Random(UInt64(index + 1))
    var out = List[UInt8](capacity=_WIDTH * _HEIGHT * 4)
    for y in range(_HEIGHT):
        for x in range(_WIDTH):
            var noise = x < _WIDTH // 2
            for _ in range(3):
                out.append(
                    UInt8(random.int(0, 256) if noise else index // 4 * 40)
                )
            out.append(UInt8(0 if y < _HEIGHT // 4 else 255))
    return out^


def _recorder(path: String, transparent: Bool = False) raises -> GifRecorder:
    remove_saved(path)
    return GifRecorder(
        GifWriter(path, _WIDTH, _HEIGHT),
        fps=30,
        dither=True,
        transparent=transparent,
    )


def _record(path: String, transparent: Bool, *, threaded: Bool) raises:
    """Record every frame to `path`, on a thread or without one."""
    var threads = getenv("CREATE_THREADS")
    _ = setenv("CREATE_THREADS", "2" if threaded else "1")
    var recorder = _recorder(path, transparent)
    _ = setenv("CREATE_THREADS", threads)
    assert_equal(Bool(recorder._thread), threaded)
    for i in range(_FRAMES):
        recorder.add(_frame(i), i)
    recorder.finish(_FRAMES)


def _bytes(path: String) raises -> List[UInt8]:
    with open(path, "r") as file:
        return file.read_bytes()


def test_a_thread_records_the_file_the_caller_would() raises -> None:
    for transparent in [False, True]:
        _record(_path("caller"), transparent, threaded=False)
        var expected = _bytes(_path("caller"))
        assert_true(len(expected) > 100_000)
        for _ in range(3):
            _record(_path("thread"), transparent, threaded=True)
            assert_true(_bytes(_path("thread")) == expected)
    remove_saved(_path("caller"))
    remove_saved(_path("thread"))


def test_cancelling_drops_the_frames_waiting() raises -> None:
    var recorder = _recorder(_path("cancelled"))
    for i in range(4):
        recorder.add(_frame(i), i)
    recorder.cancel()
    assert_false(exists(_path("cancelled")))
    assert_equal(len(partial_files(_path("cancelled"))), 0)


def _fail_writes(mut recorder: GifRecorder) raises:
    """Make every write from here on fail. The thread has no frame yet, so it
    isn't using the file."""
    ref writer = recorder._shared[].stream.writer
    writer._file.take().close()
    writer._file = open(writer.partial.path, "r")


def test_a_failed_write_reaches_a_later_frame() raises -> None:
    var recorder = _recorder(_path("failed"))
    _fail_writes(recorder)
    # The second frame writes the first, so one of those after it raises: at
    # the latest, the one that would wait for a thread that has ended.
    with assert_raises(contains="Canvas.start_recording: cannot write the GIF"):
        for i in range(_FRAMES):
            recorder.add(_frame(i), i)
    recorder.discard()
    assert_equal(len(partial_files(_path("failed"))), 0)


def test_a_failed_write_reaches_finish() raises -> None:
    var recorder = _recorder(_path("unfinished"))
    _fail_writes(recorder)
    recorder.add(_frame(0), 0)
    with assert_raises(contains="Canvas.start_recording: cannot write the GIF"):
        recorder.finish(1)
    assert_false(exists(_path("unfinished")))
    assert_equal(len(partial_files(_path("unfinished"))), 0)


def test_a_failed_write_reaches_cancel() raises -> None:
    var recorder = _recorder(_path("cancel_failed"))
    _fail_writes(recorder)
    recorder.add(_frame(0), 0)
    recorder.add(_frame(1), 1)
    # The thread ends at the write that fails, so nothing is lost by joining
    # it here, before `cancel` would drop the frames still waiting.
    recorder._join(drop=False)
    with assert_raises(contains="Canvas.start_recording: cannot write the GIF"):
        recorder.cancel()
    assert_equal(len(partial_files(_path("cancel_failed"))), 0)


def test_dropping_a_recorder_ends_its_thread() raises -> None:
    # As when the program raises while recording: nothing is saved, and the
    # unfinished file stays.
    for _ in range(20):
        var recorder = _recorder(_path("dropped"))
        recorder.add(_frame(0), 0)
        recorder.add(_frame(1), 1)
        _ = recorder^
    assert_false(exists(_path("dropped")))
    assert_equal(len(partial_files(_path("dropped"))), 1)
    remove_saved(_path("dropped"))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
