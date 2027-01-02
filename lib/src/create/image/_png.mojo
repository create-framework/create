"""Writing an RGBA buffer out as a PNG, to a file or as bytes.

The encoder half of what `Image._load_png` does for decoding: libpng's
*simplified* API, reached through `_DLHandle`, with the 104-byte `png_image`
control struct laid out by hand. Nothing here knows what the pixels mean: it
takes a buffer, its extent, and perhaps a path, which is what keeps it usable by
`Image.save`, by the design-size capture, and by a raw framebuffer screenshot
whose bytes were never a `MemorySurface`.

In `image`, beside the decoder, so that `Image` can write a PNG and `drawing`,
a layer further out, can still use it.
"""

from std.ffi import _DLHandle

from create._bytes import cstr
from create._library import load_library
from create._path import (
    _partial_file,
    _remove_if_there,
    _replace_with_partial,
    _sync_file,
)

comptime _PNG_IMAGE_VERSION = 1

comptime _PNG_FORMAT_RGBA = 3
"""`PNG_FORMAT_FLAG_COLOR | PNG_FORMAT_FLAG_ALPHA`: the same value
`Image._load_png` asks for on the way in."""

comptime _PNG_IMAGE_SIZE = 104
"""`sizeof(png_image)`: an opaque pointer, seven `png_uint_32` fields, then a
64-byte message buffer.

    0   opaque       8   version   12  width   16  height
    20  format      24  flags      28  colormap_entries
    32  warning_or_error           36  message[64]
"""

comptime _MESSAGE_OFFSET = 36


def _put_u32(mut buf: List[UInt8], off: Int, value: Int):
    """Write one `png_uint_32` field of the control struct, little-endian:
    the counterpart of `le_uint`, which is how the read path gets them back.
    """
    for i in range(4):
        buf[off + i] = UInt8((value >> (8 * i)) & 0xFF)


def _message(buf: List[UInt8]) -> String:
    """libpng's own explanation of a failure, out of the struct's tail."""
    var out = String()
    for i in range(64):
        var c = buf[_MESSAGE_OFFSET + i]
        if c == 0:
            break
        out += chr(Int(c))
    return out^


def _checked_library(
    pixels: List[UInt8], width: Int, height: Int
) raises -> _DLHandle:
    """libpng, for writing `width` x `height` RGBA `pixels`, once they are
    known to be that many."""
    if width <= 0 or height <= 0:
        raise Error("cannot write a PNG with no area")
    var need = width * height * 4
    if len(pixels) < need:
        raise Error(
            "cannot write the PNG (need ",
            need,
            " bytes, got ",
            len(pixels),
            ")",
        )
    try:
        return load_library("libpng16", 16)
    except:
        raise Error("cannot write the PNG (PNG library unavailable)")


def _control(width: Int, height: Int) -> List[UInt8]:
    """The control struct for a `width` x `height` RGBA image."""
    var img = List[UInt8](length=_PNG_IMAGE_SIZE, fill=0)
    _put_u32(img, 8, _PNG_IMAGE_VERSION)
    _put_u32(img, 12, width)
    _put_u32(img, 16, height)
    _put_u32(img, 20, _PNG_FORMAT_RGBA)
    return img^


def save_png(pixels: List[UInt8], width: Int, height: Int, path: String) raises:
    """Write `width` x `height` RGBA bytes to `path` as a PNG, whole or not
    at all, creating any missing folders on the way to it.

    It is written to a temporary file beside `path`, which is flushed to the
    disk and then renamed over it, as `_write_text_file` saves text. The
    error names `path` but not the call, as `write_png`'s does.
    """
    var partial = _partial_file(path)
    try:
        write_png(pixels, width, height, partial.path)
    except e:
        _remove_if_there(partial.path)
        raise Error(String(e).replace(partial.path, path))
    _sync_file(path, partial.path)
    _replace_with_partial(path, partial)


def write_png(
    pixels: List[UInt8],
    width: Int,
    height: Int,
    path: String,
) raises:
    """Write `width` x `height` RGBA bytes straight to `path` as a PNG:
    `save_png` without the temporary file.

    `pixels` is row-major with the top row first and four bytes per pixel:
    the layout every `Surface` in this library uses, and the one libpng's
    packed `row_stride=0` assumes.

    Raises rather than warning: a save is something the program asked for
    explicitly, so a silent no-op would be the worse failure. The error
    names `path` but not the call: the caller adds its own name.
    """
    var lib: _DLHandle
    try:
        lib = _checked_library(pixels, width, height)
    except e:
        raise Error(e, ": ", path)
    var img = _control(width, height)
    var cpath = cstr(path)

    var ok = lib.call["png_image_write_to_file", Int](
        img.unsafe_ptr(),
        cpath.unsafe_ptr(),
        Int(0),  # convert_to_8bit: the buffer is already 8-bit
        pixels.unsafe_ptr(),
        Int(0),  # row_stride: rows are packed
        Int(0),  # colormap: none
    )
    var why = _message(img)
    # FFI rule 1: every buffer whose pointer went to C must outlive the call,
    # and passing the pointer by value tells the optimizer nothing about that.
    _ = cpath^
    _ = pixels
    _ = img^
    if ok == 0:
        raise Error("cannot write the PNG (", why.lower(), "): ", path)


def encode_png(
    pixels: List[UInt8], width: Int, height: Int
) raises -> List[UInt8]:
    """The bytes of the PNG `write_png` writes for the same `pixels`, for an
    image inside another file."""
    var lib = _checked_library(pixels, width, height)
    # libpng compresses the image either way, so it is given room for one
    # that doesn't compress, `PNG_IMAGE_PNG_SIZE_MAX` in png.h, rather than
    # asked for the size first, which would compress it twice.
    var rows = (4 * width + 1) * height
    var most = (
        rows
        + (rows >> 12)
        + (rows >> 14)
        + (rows >> 25)
        + 13  # zlib's own overhead
        + 12 * (rows // 8192 + 1)  # one header for each chunk of pixels
        + 1024  # the signature and the other chunks
    )
    var bytes = List[UInt8](length=most, fill=0)
    var length = Array[UInt64, 1](fill=UInt64(most))
    var img = _control(width, height)
    var ok = lib.call["png_image_write_to_memory", Int](
        img.unsafe_ptr(),
        bytes.unsafe_ptr(),
        length.unsafe_ptr(),  # the room, then the bytes written
        Int(0),  # convert_to_8bit: the buffer is already 8-bit
        pixels.unsafe_ptr(),
        Int(0),  # row_stride: rows are packed
        Int(0),  # colormap: none
    )
    var why = _message(img)
    var written = Int(length[0])
    # FFI rule 1, as in `write_png`.
    _ = length^
    _ = pixels
    _ = img^
    if ok == 0:
        raise Error("cannot write the PNG (", why.lower(), ")")
    bytes.resize(written, 0)
    return bytes^
