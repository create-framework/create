"""Writing animated GIFs, frame by frame: what `canvas.start_recording` saves.

`GifEncoder` (`_gif_encoder.mojo`) encodes the frames. `GifWriter` writes
each with its display time and its disposal, which says what the next frame
is drawn over: this one left in place (`DISPOSE_KEEP`), so a frame need hold
only what changed, or this one's rectangle cleared to transparent
(`DISPOSE_BACKGROUND`), so a transparent frame doesn't show the one before
through its holes.

The file is streamed: `GifWriter` writes the header when opened, each frame
as it is added, and the trailer at `finish`, so a recording takes no more
memory the longer it runs. It streams to a `.partial` file of its own
beside the target and renames it into place at `finish`, so the target is
only ever a whole GIF, even when two recordings write to it at once, an older
file there survives a `cancel`, and a crash leaves a `.partial` behind rather
than a broken GIF under the real name.
"""

from std.os import remove

from create._path import (
    _move_partial,
    _partial_file,
    _PartialFile,
    _remove_if_there,
)
from ._gif_encoder import EncodedFrame

comptime DISPOSE_KEEP = 1
"""Leave the frame in place: the next one is drawn over it."""
comptime DISPOSE_BACKGROUND = 2
"""Clear the frame's rectangle to transparent before the next one."""


def _u16(mut bytes: List[UInt8], value: Int):
    bytes.append(UInt8(value & 0xFF))
    bytes.append(UInt8((value >> 8) & 0xFF))


comptime _MAX_DELAY = 65535
"""The longest a GIF frame can be shown, in hundredths of a second: 16 bits,
about 11 minutes."""


struct GifWriter(Movable):
    """An animated GIF being written, looping forever when played."""

    var _file: Optional[FileHandle]
    """Open until `finish`, `discard`, or `cancel` closes it. Writing a frame
    or finishing needs it open; `discard` and `cancel` don't."""
    var path: String
    """Where the GIF ends up; it is written to `partial` until `finish`."""
    var partial: _PartialFile
    """The temporary file, which no other recording shares."""
    var width: Int
    var height: Int
    var frames: Int
    """Frames written so far, one written again for its delay counted once."""

    def __init__(out self, path: String, width: Int, height: Int) raises:
        if width <= 0 or height <= 0:
            raise Error(
                "Canvas.start_recording: cannot record a GIF with no area: "
                + path
            )
        if width > 65535 or height > 65535:
            raise Error(
                "Canvas.start_recording: a GIF is at most 65535 pixels a side: "
                + path
            )
        try:
            self.partial = _partial_file(path)
        except e:
            raise Error("Canvas.start_recording: ", e)
        try:
            self._file = open(self.partial.path, "w")
        except:
            _remove_if_there(self.partial.path)
            raise Error(
                "Canvas.start_recording: cannot open the GIF for writing: ",
                path,
            )
        self.path = path
        self.width = width
        self.height = height
        self.frames = 0
        var header = List[UInt8]()
        for c in "GIF89a".as_bytes():
            header.append(c)
        _u16(header, width)
        _u16(header, height)
        header.append(0)  # no global colour table: each frame has its own
        header.append(0)  # background colour
        header.append(0)  # pixel aspect ratio
        # The NETSCAPE2.0 extension: loop forever.
        header.append(0x21)
        header.append(0xFF)
        header.append(11)
        for c in "NETSCAPE2.0".as_bytes():
            header.append(c)
        header.append(3)
        header.append(1)
        _u16(header, 0)
        header.append(0)
        try:
            self._write(header)
        except e:
            self.discard()
            raise e^

    def _write(mut self, bytes: List[UInt8]) raises:
        try:
            self._file.value().write_all(Span(bytes))
        except:
            raise Error(
                "Canvas.start_recording: cannot write the GIF: ", self.path
            )

    def write_frame(
        mut self, frame: EncodedFrame, delay: Int, dispose: Int = DISPOSE_KEEP
    ) raises:
        """Write a frame from `GifEncoder`, shown for `delay` hundredths of
        a second, then disposed of as `dispose` says (`DISPOSE_KEEP` or
        `DISPOSE_BACKGROUND`).

        A GIF frame's delay is at most `_MAX_DELAY`, so a frame shown for
        longer is written again for the rest of it: drawn over itself, or
        once more after it is cleared, it looks the same."""
        if (
            frame.left < 0
            or frame.top < 0
            or frame.left + frame.width > self.width
            or frame.top + frame.height > self.height
        ):
            raise Error(
                "Canvas.start_recording: a GIF frame must lie inside the"
                " image: "
                + self.path
            )
        var left = max(delay, 0)
        while True:
            var shown = min(left, _MAX_DELAY)
            self._write_control(frame, shown, dispose)
            self._write(frame.bytes)
            left -= shown
            if left == 0:
                break
        self.frames += 1

    def _write_control(
        mut self, frame: EncodedFrame, delay: Int, dispose: Int
    ) raises:
        """Write the graphic control extension that goes before `frame`."""
        var control = List[UInt8]()
        control.append(0x21)  # graphic control extension
        control.append(0xF9)
        control.append(4)
        var flags = dispose << 2
        if frame.transparent:
            flags |= 1
        control.append(UInt8(flags))
        _u16(control, delay)
        control.append(
            UInt8(frame.transparent.value()) if frame.transparent else 0
        )
        control.append(0)
        self._write(control)

    def finish(mut self) raises:
        """Write the trailer, close the file, and move it to `path`, replacing
        any file there."""
        var trailer: List[UInt8] = [0x3B]
        self._write(trailer)
        try:
            self._file.take().close()
        except:
            raise Error(
                "Canvas.start_recording: cannot finish writing the GIF: ",
                self.path,
            )
        try:
            _move_partial(self.partial)
        except e:
            raise Error(
                (
                    "Canvas.start_recording: cannot move the finished recording"
                    " into place ("
                ),
                e,
                "): ",
                self.path,
            )

    def discard(mut self):
        """Close and delete the file after a failure to write it, leaving
        `path` as it was. Never raises: the file may already be closed, or
        gone with its folder, and the failure that led here is the one to
        report."""
        if self._file:
            try:
                self._file.take().close()
            except:
                pass
        _remove_if_there(self.partial.path)

    def cancel(mut self) raises:
        """Close and delete the file, leaving `path` as it was. The file may
        already be closed, by a `finish` that failed."""
        try:
            if self._file:
                self._file.take().close()
            remove(self.partial.path)
        except:
            raise Error(
                "Canvas.cancel_recording: cannot discard the unfinished GIF: ",
                self.path,
            )
