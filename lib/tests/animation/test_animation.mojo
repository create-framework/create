from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)
from create.image import Image
from create.animation import Animation
from create.animation.animation import _LoadFolder
from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    entry,
    layout_of,
)
from create.color import Color


def _sheet(cols: Int, rows: Int, cell: Int) raises -> Image:
    """A cols x rows sheet of `cell`-sized cells, each a distinct solid red.

    Cell n is filled with R = n + 1, so a frame's identity is readable from any
    one of its pixels.
    """
    var w = cols * cell
    var h = rows * cell
    var data = List[UInt8](length=w * h * 4, fill=0)
    var ptr = data.unsafe_ptr()
    for y in range(h):
        for x in range(w):
            var index = (y // cell) * cols + (x // cell)
            var off = (y * w + x) * 4
            ptr[unsafe_offset=off] = UInt8(index + 1)
            ptr[unsafe_offset=off + 3] = 255
    return Image.from_rgba(w, h, data)


def _red(s: Image, x: Int, y: Int) -> Int:
    return Int(s._pixels[].unsafe_ptr()[unsafe_offset=(y * s.width() + x) * 4])


def _green(s: Image, x: Int, y: Int) -> Int:
    return Int(
        s._pixels[].unsafe_ptr()[unsafe_offset=(y * s.width() + x) * 4 + 1]
    )


def _blue(s: Image, x: Int, y: Int) -> Int:
    return Int(
        s._pixels[].unsafe_ptr()[unsafe_offset=(y * s.width() + x) * 4 + 2]
    )


def test_duration_is_every_frame_once() raises -> None:
    var anim = Animation.from_sheet(_sheet(2, 2, 3), 3, 3, fps=8)
    assert_equal(anim.duration(), 0.5)
    assert_equal(anim.with(fps=16).duration(), 0.25)


def test_from_sheet_cuts_every_cell() raises -> None:
    var anim = Animation.from_sheet(_sheet(2, 2, 3), 3, 3)
    assert_equal(anim.frame_count(), 4)
    for i in range(4):
        assert_equal(anim.frame(i).width(), 3)
        assert_equal(anim.frame(i).height(), 3)


def test_from_sheet_is_row_major() raises -> None:
    var anim = Animation.from_sheet(_sheet(2, 2, 3), 3, 3)
    for i in range(4):
        # Every pixel of frame i carries that cell's marker.
        assert_equal(_red(anim.frame(i), 0, 0), i + 1)
        assert_equal(_red(anim.frame(i), 2, 2), i + 1)


def test_from_sheet_window() raises -> None:
    var anim = Animation.from_sheet(_sheet(2, 2, 3), 3, 3, start=2, count=2)
    assert_equal(anim.frame_count(), 2)
    assert_equal(_red(anim.frame(0), 0, 0), 3)
    assert_equal(_red(anim.frame(1), 0, 0), 4)


def test_from_sheet_count_zero_takes_the_rest() raises -> None:
    var anim = Animation.from_sheet(_sheet(2, 2, 3), 3, 3, start=1)
    assert_equal(anim.frame_count(), 3)
    assert_equal(_red(anim.frame(0), 0, 0), 2)


def test_frame_duration_is_the_inverse_of_fps() raises -> None:
    var anim = Animation.from_sheet(_sheet(2, 1, 2), 2, 2, fps=10.0)
    assert_equal(anim.frame_duration(), 0.1)


def test_default_fps() raises -> None:
    var anim = Animation.from_sheet(_sheet(2, 1, 2), 2, 2)
    assert_equal(anim.fps(), 12.0)


def test_indivisible_sheet_raises() raises -> None:
    with assert_raises(
        contains=(
            "Animation.from_sheet: the sheet must be a whole number of frames,"
            " got a 6 by 6 sheet of 4 by 4 frames"
        )
    ):
        _ = Animation.from_sheet(_sheet(2, 2, 3), 4, 4)


def test_start_past_the_end_raises() raises -> None:
    with assert_raises(
        contains=(
            "Animation.from_sheet: the frames must be on the sheet, got"
            " start=4, count=0 on a sheet of 4 frames"
        )
    ):
        _ = Animation.from_sheet(_sheet(2, 2, 3), 3, 3, start=4)


def test_count_past_the_end_raises() raises -> None:
    with assert_raises(
        contains=(
            "Animation.from_sheet: the frames must be on the sheet, got"
            " start=2, count=3 on a sheet of 4 frames"
        )
    ):
        _ = Animation.from_sheet(_sheet(2, 2, 3), 3, 3, start=2, count=3)


def test_count_that_would_overflow_the_end_raises() raises -> None:
    with assert_raises(
        contains="Animation.from_sheet: the frames must be on the sheet"
    ):
        _ = Animation.from_sheet(_sheet(2, 1, 1), 1, 1, start=1, count=Int.max)


def test_with_fps_shares_the_frames_at_another_rate() raises -> None:
    var anim = Animation.from_sheet(_sheet(2, 2, 3), 3, 3)
    var fast = anim.with(fps=24)
    assert_equal(fast.fps(), 24.0)
    assert_equal(anim.fps(), 12.0)
    assert_true(fast._frames.ptr() == anim._frames.ptr())
    assert_equal(fast.with().fps(), 24.0)


def test_from_folder_frame_count() raises -> None:
    var anim = Animation.from_folder("../fixtures/anim")
    # notes.txt in the same directory is skipped.
    assert_equal(anim.frame_count(), 3)


def test_from_folder_orders_naturally() raises -> None:
    # frame_1 is red, frame_2 green, frame_10 blue -- so the order is readable
    # from the pixels. Lexicographic order would put frame_10 second.
    var anim = Animation.from_folder("../fixtures/anim")
    assert_equal(_red(anim.frame(0), 0, 0), 255)
    assert_equal(_green(anim.frame(1), 0, 0), 255)
    assert_equal(_blue(anim.frame(2), 0, 0), 255)


def test_from_folder_fps() raises -> None:
    var anim = Animation.from_folder("../fixtures/anim", fps=24.0)
    assert_equal(anim.fps(), 24.0)


def test_from_folder_without_images_raises() raises -> None:
    with assert_raises(
        contains=(
            "Animation.from_folder: the folder has no BMP, PNG or JPEG files: /"
        )
    ):
        _ = Animation.from_folder("../fixtures/anim_no_images")


def test_from_folder_missing_directory_raises() raises -> None:
    var folder = "/tmp/create_test_animation_does_not_exist"
    var message = String()
    try:
        _ = Animation.from_folder(folder)
    except e:
        message = String(e)
    assert_equal(
        message, "Animation.from_folder: the folder doesn't exist: " + folder
    )


def test_a_folder_from_another_layout_is_refused() raises -> None:
    # The library loads the frames, and refuses a program whose `Animation`
    # is laid out differently from its own rather than write one.
    var path = String("/nonexistent")
    var animation = Slot(Optional[Animation]())
    var error = Slot(String())
    var ok = entry[_LoadFolder, "create_animation_from_folder"]()(
        address(path),
        12.0,
        animation.address(),
        layout_of[Animation]() + 1,
        error.address(),
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    assert_false(Bool(animation^.take()))
    _ = path^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
