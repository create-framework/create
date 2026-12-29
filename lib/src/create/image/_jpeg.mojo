"""Mends the harmless oddities of a JPEG's header before it is decoded."""


def mend_jpeg_header(mut data: List[UInt8]):
    """Rewrites, in place, what some programs and cameras get wrong in the
    header of a JPEG that is otherwise whole.

    The decoder carries on past each of these with a warning, but it reports
    only the first warning of a decode. One about the header would hide a later
    one about damaged pixels. With the header mended, any warning means damage.

    The header is everything up to the pixels of the first scan. Nothing after
    it is changed, and reading stops at the first part that makes no sense,
    which is left for the decoder to refuse.
    """
    var is_sequential = False
    var components = 0
    var adobe_transform = 0  # where Adobe's colour transform is, 0 for none
    var i = 2  # after the start marker
    while i + 1 < len(data):
        # Stray bytes before a marker become fill bytes, which JPEG allows.
        if data[i] != 0xFF or data[i + 1] == 0 or data[i + 1] == 0xFF:
            data[i] = 0xFF
            i += 1
            continue

        var marker = Int(data[i + 1])
        var start = i + 2
        if marker == 0x01 or 0xD0 <= marker <= 0xD7:  # markers with no length
            i = start
            continue
        if marker == 0xD8 or marker == 0xD9 or start + 2 > len(data):
            return
        # The length counts its own two bytes.
        var length = Int(data[start]) << 8 | Int(data[start + 1])
        var end = start + length
        if length < 2 or end > len(data):
            return

        if 0xC0 <= marker <= 0xC2 and length >= 8:  # the frame header
            is_sequential = marker != 0xC2
            components = Int(data[start + 7])
        elif marker == 0xE0 and length >= 16 and _has_name(data, start, "JFIF"):
            data[start + 7] = 1  # the major version, which changes nothing
        elif (
            marker == 0xEE and length >= 14 and _has_name(data, start, "Adobe")
        ):
            adobe_transform = start + 13
        elif marker == 0xDA:  # the scan header, followed by the pixels
            # Any transform but 0, none, can only be the one for the number of
            # components: YCCK for four, YCbCr for three. The decoder assumes
            # the same.
            if adobe_transform > 0 and data[adobe_transform] != 0:
                data[adobe_transform] = 2 if components == 4 else 1
            # A sequential scan always holds all 64 coefficients in full, so
            # the decoder ignores what these say.
            if is_sequential and length >= 8:
                data[end - 3] = 0
                data[end - 2] = 63
                data[end - 1] = 0
            return
        i = end


def _has_name(data: List[UInt8], start: Int, name: StaticString) -> Bool:
    """Whether the segment whose length is at `start` opens with `name`."""
    var bytes = name.as_bytes()
    for i in range(len(bytes)):
        if data[start + 2 + i] != bytes[i]:
            return False
    return True
