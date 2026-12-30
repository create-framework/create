# The GIF writer behind canvas.start_recording, checked against the decoder in
# _gif_decode.mojo: LZW round trips at every code size (a full table cleared
# included), exact and quantised palettes, and a whole file's header,
# frames, delays, and trailer.

from std.os import makedirs, rmdir
from std.ffi import external_call
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)

from create import *
from _saves import partial_files, remove_saved
from _gif_decode import decode_gif, lzw_decode
from create.drawing._gif import DISPOSE_BACKGROUND, DISPOSE_KEEP, GifWriter
from create.drawing._gif_encoder import (
    EncodedFrame,
    GifEncoder,
    TRANSPARENT,
    changed_rect,
)


def lzw_encode(indices: List[UInt8], min_code_size: Int) -> List[UInt8]:
    """`indices` compressed by an encoder of their own."""
    var encoder = GifEncoder()
    encoder.indices = indices.copy()
    var size = encoder._compress(min_code_size)
    encoder._compressed.shrink(size)
    return encoder._compressed.copy()


struct _Quantised(Movable):
    """What an encoder quantises a frame to."""

    var palette: List[UInt8]
    var indices: List[UInt8]
    var bits: Int
    """log2 of the palette's length in colours, once padded."""
    var transparent: Optional[Int]

    def __init__(out self, encoder: GifEncoder, frame: EncodedFrame):
        self.palette = encoder.palette.copy()
        self.indices = encoder.indices.copy()
        self.bits = Int(frame.bytes[9] & 7) + 1
        self.transparent = frame.transparent


def quantise(
    pixels: List[UInt8],
    width: Int,
    height: Int,
    dither: Bool,
    transparent: Bool = False,
) -> _Quantised:
    var encoder = GifEncoder()
    var frame = encoder.encode(
        pixels, width, height, dither=dither, transparent=transparent
    )
    return _Quantised(encoder, frame)


def encode_frame(
    pixels: List[UInt8],
    width: Int,
    height: Int,
    dither: Bool,
    transparent: Bool = False,
    left: Int = 0,
    top: Int = 0,
) -> EncodedFrame:
    var encoder = GifEncoder()
    return encoder.encode(
        pixels,
        width,
        height,
        dither=dither,
        transparent=transparent,
        left=left,
        top=top,
    )


def _random_bytes(count: Int, symbols: Int, seed: UInt64) -> List[UInt8]:
    var random = Random(seed)
    var out = List[UInt8]()
    for _ in range(count):
        out.append(UInt8(random.int(0, symbols)))
    return out^


def test_lzw_round_trips_at_every_code_size() raises -> None:
    for min_code_size in range(2, 9):
        var symbols = 1 << min_code_size
        # Long enough to fill the 4096-code table and clear it, and short
        # runs that hit the code width's first steps.
        for count in [1, 2, 7, 300, 40000]:
            var data = _random_bytes(count, symbols, UInt64(count))
            var back = lzw_decode(
                lzw_encode(data, min_code_size), min_code_size
            )
            assert_equal(len(back), count)
            for i in range(count):
                assert_equal(back[i], data[i])


def test_lzw_round_trips_repetitive_data() raises -> None:
    # Long runs grow long table entries, the opposite case to noise.
    var data = List[UInt8]()
    for i in range(60000):
        data.append(UInt8((i // 97) % 3))
    var back = lzw_decode(lzw_encode(data, 2), 2)
    assert_equal(len(back), len(data))
    for i in range(len(data)):
        assert_equal(back[i], data[i])


def _rgba[
    colour: def(Int, Int) thin -> Color
](width: Int, height: Int) -> List[UInt8]:
    var out = List[UInt8]()
    for y in range(height):
        for x in range(width):
            var c = colour(x, y)
            out.append(c.red)
            out.append(c.green)
            out.append(c.blue)
            out.append(255)
    return out^


def _stripes(x: Int, y: Int) -> Color:
    var colors: List[Color] = [
        Color.RED,
        Color(12, 34, 56),
        Color.WHITE,
        Color(90, 170, 255),
        Color.BLACK,
    ]
    return colors[(x + 2 * y) % len(colors)]


def _ramp(x: Int, y: Int) -> Color:
    return Color(UInt8(x * 4), UInt8(y * 4), UInt8((x + y) * 2))


def test_few_colours_quantise_exactly() raises -> None:
    var pixels = _rgba[_stripes](20, 11)
    var q = quantise(pixels, 20, 11, dither=False)
    assert_equal(q.bits, 3)  # five colours, padded to eight
    for i in range(20 * 11):
        var index = Int(q.indices[i])
        for c in range(3):
            assert_equal(q.palette[index * 3 + c], pixels[i * 4 + c])


def _worst_error(
    pixels: List[UInt8],
    q_palette: List[UInt8],
    q_indices: List[UInt8],
    count: Int,
) -> Int:
    var worst = 0
    for i in range(count):
        var index = Int(q_indices[i])
        for c in range(3):
            var d = abs(Int(pixels[i * 4 + c]) - Int(q_palette[index * 3 + c]))
            worst = max(worst, d)
    return worst


def test_many_colours_quantise_closely() raises -> None:
    # 4096 distinct colours into 256: median cut keeps every pixel near.
    var pixels = _rgba[_ramp](64, 64)
    var q = quantise(pixels, 64, 64, dither=False)
    assert_equal(q.bits, 8)
    assert_true(_worst_error(pixels, q.palette, q.indices, 64 * 64) <= 24)


def test_dithering_keeps_the_average_colour() raises -> None:
    # Dithering trades a pixel's error for its neighbourhood's: a flat colour
    # between palette entries averages out to itself.
    var pixels = _rgba[_ramp](64, 64)
    var q = quantise(pixels, 64, 64, dither=True)
    var wanted = 0
    var got = 0
    for i in range(64 * 64):
        wanted += Int(pixels[i * 4])
        got += Int(q.palette[Int(q.indices[i]) * 3])
    assert_true(abs(wanted - got) <= 64 * 64)  # within a level on average


def test_a_written_gif_decodes_frame_by_frame() raises -> None:
    var path = String("/tmp/create_test_gif_frames.gif")
    var writer = GifWriter(path, 20, 11)
    writer.write_frame(encode_frame(_rgba[_stripes](20, 11), 20, 11, False), 3)
    writer.write_frame(encode_frame(_rgba[_ramp](20, 11), 20, 11, False), 7)
    writer.finish()

    var gif = decode_gif(path)
    assert_equal(gif.width, 20)
    assert_equal(gif.height, 11)
    assert_true(gif.loops)
    assert_equal(len(gif.frames), 2)
    assert_equal(gif.frames[0].delay, 3)
    assert_equal(gif.frames[1].delay, 7)
    var stripes = _rgba[_stripes](20, 11)
    for i in range(20 * 11):
        for c in range(3):
            assert_equal(gif.frames[0].pixels[i * 4 + c], stripes[i * 4 + c])


def _with_holes(var pixels: List[UInt8], width: Int) -> List[UInt8]:
    """`pixels` with every third pixel along a diagonal at alpha 0, and
    the pixels either side of those at 127 and 128, just under and at
    half."""
    for i in range(len(pixels) // 4):
        var k = (i % width + i // width) % 3
        pixels[i * 4 + 3] = UInt8(0 if k == 0 else (127 if k == 1 else 128))
    return pixels^


def _assert_transparency(
    pixels: List[UInt8],
    q_palette: List[UInt8],
    q_indices: List[UInt8],
    q_transparent: Optional[Int],
) raises:
    """Every pixel under half alpha takes the transparent index, and no
    other pixel does."""
    assert_true(Bool(q_transparent))
    var transparent = q_transparent.value()
    for i in range(len(q_indices)):
        var hidden = Int(pixels[i * 4 + 3]) < 128
        assert_equal(Int(q_indices[i]) == transparent, hidden)


def test_transparent_pixels_quantise_to_their_own_index() raises -> None:
    var pixels = _with_holes(_rgba[_stripes](20, 11), 20)
    var q = quantise(pixels, 20, 11, dither=False, transparent=True)
    _assert_transparency(pixels, q.palette, q.indices, q.transparent)
    for i in range(20 * 11):
        if Int(pixels[i * 4 + 3]) < 128:
            continue
        var index = Int(q.indices[i])
        for c in range(3):
            assert_equal(q.palette[index * 3 + c], pixels[i * 4 + c])
    # Without `transparent`, alpha is ignored as ever.
    var opaque = quantise(pixels, 20, 11, dither=False)
    assert_true(not opaque.transparent)


def test_transparent_pixels_survive_median_cut_and_dithering() raises -> None:
    var pixels = _with_holes(_rgba[_ramp](64, 64), 64)
    for dither in [False, True]:
        var q = quantise(pixels, 64, 64, dither=dither, transparent=True)
        assert_equal(q.bits, 8)
        _assert_transparency(pixels, q.palette, q.indices, q.transparent)
    var q = quantise(pixels, 64, 64, dither=False, transparent=True)
    var worst = 0
    for i in range(64 * 64):
        if Int(pixels[i * 4 + 3]) < 128:
            continue
        var index = Int(q.indices[i])
        for c in range(3):
            var d = abs(Int(pixels[i * 4 + c]) - Int(q.palette[index * 3 + c]))
            worst = max(worst, d)
    assert_true(worst <= 24)


def _solid(color: Color, width: Int, height: Int) -> List[UInt8]:
    var out = List[UInt8]()
    for _ in range(width * height):
        out.append(color.red)
        out.append(color.green)
        out.append(color.blue)
        out.append(color.alpha)
    return out^


def test_a_partial_frame_is_drawn_over_the_one_kept_before_it() raises -> None:
    var path = String("/tmp/create_test_gif_partial.gif")
    var writer = GifWriter(path, 20, 11)
    writer.write_frame(
        encode_frame(_rgba[_stripes](20, 11), 20, 11, False), 3, DISPOSE_KEEP
    )
    # A red 6x4 rectangle at (3, 2), with holes the stripes show through.
    var patch = _with_holes(_solid(Color.RED, 6, 4), 6)
    writer.write_frame(
        encode_frame(patch, 6, 4, False, transparent=True, left=3, top=2), 3
    )
    writer.finish()
    var gif = decode_gif(path)
    assert_equal(len(gif.frames), 2)
    assert_equal(gif.frames[1].left, 3)
    assert_equal(gif.frames[1].top, 2)
    assert_equal(gif.frames[1].width, 6)
    var stripes = _rgba[_stripes](20, 11)
    for y in range(11):
        for x in range(20):
            var o = (y * 20 + x) * 4
            var inside = x >= 3 and x < 9 and y >= 2 and y < 6
            var red = (
                inside and Int(patch[((y - 2) * 6 + x - 3) * 4 + 3]) >= 128
            )
            var want = Color.RED if red else Color(
                stripes[o], stripes[o + 1], stripes[o + 2]
            )
            assert_equal(gif.frames[1].pixels[o], want.red)
            assert_equal(gif.frames[1].pixels[o + 1], want.green)
            assert_equal(gif.frames[1].pixels[o + 2], want.blue)
            assert_equal(Int(gif.frames[1].pixels[o + 3]), 255)


def test_a_frame_disposed_to_the_background_is_cleared() raises -> None:
    var path = String("/tmp/create_test_gif_dispose.gif")
    var writer = GifWriter(path, 20, 11)
    var first = _with_holes(_rgba[_stripes](20, 11), 20)
    writer.write_frame(
        encode_frame(first, 20, 11, False, transparent=True),
        3,
        DISPOSE_BACKGROUND,
    )
    writer.write_frame(
        encode_frame(
            _solid(Color.BLUE, 2, 2),
            2,
            2,
            False,
            transparent=True,
            left=1,
            top=1,
        ),
        3,
        DISPOSE_BACKGROUND,
    )
    writer.finish()
    var gif = decode_gif(path)
    for i in range(20 * 11):
        var alpha = Int(gif.frames[0].pixels[i * 4 + 3])
        assert_equal(alpha, 0 if Int(first[i * 4 + 3]) < 128 else 255)
        var x = i % 20
        var y = i // 20
        var blue = x >= 1 and x < 3 and y >= 1 and y < 3
        assert_equal(Int(gif.frames[1].pixels[i * 4 + 3]), 255 if blue else 0)
    assert_equal(gif.frames[0].dispose, DISPOSE_BACKGROUND)


def test_a_failed_gif_write_raises_with_the_output_path() raises:
    comptime path = "/tmp/create_test_gif_write_failure.gif"
    var writer = GifWriter(path, 2, 2)
    # Make the partial file read-only after the header has been written.
    writer._file.take().close()
    writer._file = open(writer.partial.path, "r")
    with assert_raises(
        contains=String("Canvas.start_recording: cannot write the GIF: ", path)
    ):
        writer.write_frame(
            encode_frame(_solid(Color.RED, 2, 2), 2, 2, False), 1
        )
    writer.cancel()


def test_a_gif_whose_header_cannot_be_written_leaves_no_file() raises:
    var path = String("/tmp/create_test_gif_header_failure.gif")
    remove_saved(path)
    # Let no file grow, as on a full disk. The signal that would end the
    # program for trying is ignored. The numbers are the same on Linux and
    # macOS.
    comptime file_size = Int32(1)  # RLIMIT_FSIZE
    comptime too_large = Int32(25)  # SIGXFSZ
    comptime ignore = 1  # SIG_IGN
    var limit = List[UInt64](length=2, fill=0)  # what applies, and its most
    assert_equal(
        external_call["getrlimit", Int32](file_size, limit.unsafe_ptr()), 0
    )
    var usual = limit[0]
    var handler = external_call["signal", Int](too_large, ignore)
    limit[0] = 0
    _ = external_call["setrlimit", Int32](file_size, limit.unsafe_ptr())
    var message = String()
    try:
        _ = GifWriter(path, 2, 2)
    except e:
        message = String(e)
    limit[0] = usual
    _ = external_call["setrlimit", Int32](file_size, limit.unsafe_ptr())
    _ = external_call["signal", Int](too_large, handler)
    assert_equal(
        message,
        String("Canvas.start_recording: cannot write the GIF: ", path),
    )
    assert_equal(len(partial_files(path)), 0)


def test_two_gifs_written_to_one_path_at_once_stay_whole() raises:
    var path = String("/tmp/create_test_gif_two_writers.gif")
    remove_saved(path)
    var first = GifWriter(path, 2, 2)
    var second = GifWriter(path, 2, 2)
    first.write_frame(encode_frame(_solid(Color.RED, 2, 2), 2, 2, False), 1)
    second.write_frame(encode_frame(_solid(Color.BLUE, 2, 2), 2, 2, False), 1)
    first.finish()
    assert_equal(decode_gif(path).frames[0].pixels, _solid(Color.RED, 2, 2))
    second.finish()
    assert_equal(decode_gif(path).frames[0].pixels, _solid(Color.BLUE, 2, 2))
    assert_equal(len(partial_files(path)), 0)
    remove_saved(path)


def test_a_gif_whose_finish_failed_can_be_cancelled() raises:
    var path = String("/tmp/create_test_gif_finish_failure.gif")
    # A folder where the GIF should go fails the rename, after the close.
    makedirs(path, exist_ok=True)
    var writer = GifWriter(path, 2, 2)
    with assert_raises(contains="cannot move the finished recording"):
        writer.finish()
    writer.cancel()
    assert_equal(len(partial_files(path)), 0)
    with assert_raises(
        contains=String(
            "Canvas.cancel_recording: cannot discard the unfinished GIF: ", path
        )
    ):
        writer.cancel()  # nothing left to delete
    rmdir(path)


def test_a_frame_must_lie_inside_the_image() raises -> None:
    var writer = GifWriter("/tmp/create_test_gif_outside.gif", 20, 11)
    var raised = False
    try:
        writer.write_frame(
            encode_frame(_solid(Color.RED, 4, 4), 4, 4, False, left=18), 1
        )
    except:
        raised = True
    writer.cancel()
    assert_true(raised)


def test_a_gif_needs_an_area() raises -> None:
    var raised = False
    try:
        _ = GifWriter("/tmp/create_test_gif_empty.gif", 0, 10)
    except:
        raised = True
    assert_true(raised)


def test_a_delay_past_a_gifs_longest_repeats_the_frame() raises -> None:
    for dispose in [DISPOSE_KEEP, DISPOSE_BACKGROUND]:
        var path = String("/tmp/create_test_gif_long_delay.gif")
        var writer = GifWriter(path, 20, 11)
        var stripes = _rgba[_stripes](20, 11)
        writer.write_frame(
            encode_frame(stripes, 20, 11, False), 2 * 65535 + 10, dispose
        )
        writer.write_frame(encode_frame(stripes, 20, 11, False), 65535)
        assert_equal(writer.frames, 2)
        writer.finish()

        var gif = decode_gif(path)
        assert_equal(len(gif.frames), 4)
        var delays: List[Int] = [65535, 65535, 10, 65535]
        for i in range(4):
            assert_equal(gif.frames[i].delay, delays[i])
            for j in range(20 * 11 * 4):
                assert_equal(gif.frames[i].pixels[j], stripes[j])


def test_lzw_round_trips_runs_of_every_length() raises -> None:
    # Runs that end before, at, and past the longest one with a code, which
    # the table looks up whole, between symbols that open other phrases.
    var random = Random(3)
    for min_code_size in [2, 5, 8]:
        var data = List[UInt8]()
        var symbols = 1 << min_code_size
        for run in range(1500):
            var symbol = UInt8(random.int(0, symbols) if run % 3 else 0)
            for _ in range(random.int(1, 40 if run % 7 else 900)):
                data.append(symbol)
        var back = lzw_decode(lzw_encode(data, min_code_size), min_code_size)
        assert_true(back == data)


def _noise(width: Int, height: Int, seed: UInt64) -> List[UInt8]:
    """Random pixels, their alpha included."""
    return _random_bytes(width * height * 4, 256, seed)


def _dithered(
    pixels: List[UInt8],
    width: Int,
    height: Int,
    encoder: GifEncoder,
    transparent: Bool,
) -> List[UInt8]:
    """The indices Floyd-Steinberg gives `pixels` one pixel at a time, with
    the palette `encoder` chose and the bucket each colour looks up."""
    var out = List[UInt8](length=width * height, fill=0)
    # In sixteenths of a level, a row and a column wider on each side.
    var error = List[Int](length=(width + 2) * (height + 1) * 3, fill=0)
    for y in range(height):
        for x in range(width):
            var i = y * width + x
            if transparent and Int(pixels[i * 4 + 3]) < 128:
                out[i] = TRANSPARENT
                continue
            var wanted: List[Int] = [0, 0, 0]
            var at = (y * (width + 2) + x + 1) * 3
            for c in range(3):
                var level = Int(pixels[i * 4 + c]) * 16 + error[at + c]
                wanted[c] = (max(0, min(level, 255 * 16)) + 8) // 16
            var bucket = 0
            for c in range(3):
                bucket = bucket * 32 + wanted[c] // 8
            out[i] = UInt8(encoder._lookup[bucket])
            var below = at + (width + 2) * 3
            for c in range(3):
                var off = wanted[c] - Int(encoder.palette[Int(out[i]) * 3 + c])
                error[at + 3 + c] += off * 7
                error[below - 3 + c] += off * 3
                error[below + c] += off * 5
                error[below + 3 + c] += off
    return out^


def test_rows_dithered_together_match_a_pixel_at_a_time() raises -> None:
    # Sizes either side of the rows dithered at once and the pixels they lag.
    for size in [(1, 900), (3, 301), (6, 150), (7, 130), (64, 15), (300, 6)]:
        for transparent in [False, True]:
            var width = size[0]
            var height = size[1]
            var pixels = _noise(width, height, UInt64(width))
            var encoder = GifEncoder()
            _ = encoder.encode(
                pixels, width, height, dither=True, transparent=transparent
            )
            assert_true(
                encoder.indices
                == _dithered(pixels, width, height, encoder, transparent),
                String(width, "x", height),
            )


def test_the_changed_rectangle_is_the_smallest() raises -> None:
    var random = Random(5)
    for width in [1, 7, 8, 9, 40]:
        var height = 12
        var before = _noise(width, height, 1)
        assert_false(changed_rect(before, before, width, height))
        for changes in [1, 1, 2, 3, 20]:
            var after = before.copy()
            var left = width
            var right = -1
            var top = height
            var bottom = -1
            for _ in range(changes):
                var x = random.int(0, width)
                var y = random.int(0, height)
                var channel = random.int(0, 3)
                after[(y * width + x) * 4 + channel] = (
                    before[(y * width + x) * 4 + channel] ^ 1
                )
                left = min(left, x)
                right = max(right, x)
                top = min(top, y)
                bottom = max(bottom, y)
            # A change of alpha alone isn't one.
            after[3] ^= 1
            var rect = changed_rect(before, after, width, height).value()
            assert_equal(rect[0], left)
            assert_equal(rect[1], top)
            assert_equal(rect[2], right - left + 1)
            assert_equal(rect[3], bottom - top + 1)


def test_an_encoder_keeps_nothing_from_the_frame_before() raises -> None:
    var encoder = GifEncoder()
    var frames = [_noise(40, 30, 1), _rgba[_ramp](40, 30), _noise(40, 30, 2)]
    for dither in [False, True]:
        for i in range(len(frames)):
            var again = encoder.encode(frames[i], 40, 30, dither=dither)
            var fresh = encode_frame(frames[i], 40, 30, dither)
            assert_true(again.bytes == fresh.bytes)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
