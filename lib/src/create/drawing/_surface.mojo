from std.memory import unsafe_memcpy

from create.color.blend_mode import BlendMode
from create.color.color import Color
from ._blur import BlurredMask, PlacedMask
from ._clip import _ClipRows
from create.image._png import save_png


def _force_opaque(mut pixels: List[UInt8]):
    """Set every alpha byte in an RGBA buffer to 255, in place.

    The one owner of that rule. A framebuffer's alpha byte is frequently 0
    (it is the unused channel of an opaque window), so a capture written out
    verbatim opens fully transparent, which is the obvious trap. Both capture
    paths force it: `MemorySurface.save` on a copy, the GPU readback on the
    buffer it already owns.
    """
    var px = pixels.unsafe_ptr()
    for i in range(len(pixels) // 4):
        px[unsafe_offset=i * 4 + 3] = 255


struct Surface[origin: Origin[mut=True]](Copyable, ImplicitlyCopyable, Movable):
    """A borrowed RGBA framebuffer: a pixel pointer plus its dimensions.

    Deliberately a plain value rather than a trait. Every raster loop needs
    exactly these three things, and nothing here knows where the memory came
    from: an SDL window, an owned `MemorySurface`, or anything else that can
    hand out a row-major RGBA buffer.

    It also carries the `BlendMode` the raster loops composite with, so the
    replay sets it once per command and no loop between there and `blend` or
    `fill_span` has to thread it through, and the command's clip, for the
    same reason.
    """

    var px: Pointer[UInt8, Self.origin]
    var width: Int
    var height: Int
    var _blend_mode: BlendMode
    var _clip: Optional[Pointer[_ClipRows, MutUntrackedOrigin]]
    """The runs `blend` and `fill_span` may write, or none for the whole
    surface. Untracked: the replay owns the rows and keeps them alive while
    any surface carrying them is in use."""
    var _recording: Optional[Pointer[List[Int], MutUntrackedOrigin]]
    """When set, `fill_span` writes no pixels and appends each run it is
    handed as a `(row, lo, hi, key)` quadruple instead, `key` naming its
    paint (`_color_key`, or `GRADIENT_KEY`): how the replay turns a clip
    region into `_ClipRows`, and an antialiased shape into coverage, with the
    shape's own rasteriser."""
    var _row_lo: Int
    var _row_hi: Int
    """The rows `[_row_lo, _row_hi)` that `blend` and `fill_span` may
    write, the whole surface unless `_within_rows` narrows them: how a
    replay draws one band of rows of the frame, in the frame's own
    coordinates."""

    def __init__(
        out self, px: Pointer[UInt8, Self.origin], width: Int, height: Int
    ):
        self.px = px
        self.width = width
        self.height = height
        self._blend_mode = BlendMode.NORMAL
        self._clip = None
        self._recording = None
        self._row_lo = 0
        self._row_hi = height

    def _with_blend_mode(self, mode: BlendMode) -> Self:
        """The same pixels, composited with `mode`."""
        var out = self
        out._blend_mode = mode
        return out

    def _with_clip(
        self, clip: Optional[Pointer[_ClipRows, MutUntrackedOrigin]]
    ) -> Self:
        """The same pixels, written only inside `clip`'s runs."""
        var out = self
        out._clip = clip
        return out

    def _within_rows(self, lo: Int, hi: Int) -> Self:
        """The same pixels, written only in rows `[lo, hi)`, cut to the
        surface. Every pixel outside them is left as it is, whatever is
        drawn: `blend` and `fill_span` drop it, and nothing else writes
        pixels."""
        var out = self
        out._row_lo = min(max(lo, 0), self.height)
        out._row_hi = max(min(hi, self.height), out._row_lo)
        return out

    def _recording_into(
        self, runs: Pointer[List[Int], MutUntrackedOrigin]
    ) -> Self:
        """A surface of the same size whose `fill_span` records into `runs`
        rather than painting."""
        var out = self
        out._clip = None
        out._recording = runs
        return out

    def offset(self, x: Int, y: Int) -> Int:
        """Byte offset of pixel `(x, y)`: row-major, four bytes per pixel."""
        return (y * self.width + x) * 4


struct MemorySurface(Movable):
    """An RGBA framebuffer backed by owned memory, for rendering without a
    window.

    Holds the pixels so a `Surface` can borrow them; `pixel` reads one back so
    a test can assert on what was rendered.
    """

    var data: List[UInt8]
    var width: Int
    var height: Int

    def __init__(out self, width: Int, height: Int):
        self.width = width
        self.height = height
        self.data = List[UInt8](length=width * height * 4, fill=0)

    def _take_data(deinit self) -> List[UInt8]:
        """The pixels, handed over without a copy."""
        return self.data^

    def surface(mut self) -> Surface[origin_of(self.data[0])]:
        """Borrow this buffer as a `Surface` for the raster primitives."""
        return Surface(self.data.unsafe_ptr(), self.width, self.height)

    def alpha(self) -> List[UInt8]:
        """The alpha channel alone, one byte per pixel, row-major: what a
        mask rasterised here in white covers."""
        var n = self.width * self.height
        var out = List[UInt8](length=n, fill=0)
        for i in range(n):
            out[i] = self.data[i * 4 + 3]
        return out^

    def save(
        self,
        path: String,
        opaque: Bool = True,
        *,
        subject: StaticString = "Canvas.save_image",
    ) raises:
        """Write this buffer to `path` as a PNG, whole or not at all,
        creating any missing folders on the way to it.

        `opaque` runs `_force_opaque` over a copy first, which is the right
        default for anything that came off a framebuffer. Pass `opaque=False`
        only when the alpha channel is meant: a capture that deliberately
        left its background clear.
        """
        try:
            if not opaque:
                save_png(self.data, self.width, self.height, path)
                return
            var n = self.width * self.height
            var out = List[UInt8](length=n * 4, fill=0)
            unsafe_memcpy(
                dest=out.unsafe_ptr(), src=self.data.unsafe_ptr(), count=n * 4
            )
            _force_opaque(out)
            save_png(out, self.width, self.height, path)
        except e:
            raise Error(subject, ": ", e)

    def pixel(self, x: Int, y: Int) -> Color:
        var off = (y * self.width + x) * 4
        return Color(
            self.data[off],
            self.data[off + 1],
            self.data[off + 2],
            self.data[off + 3],
        )


struct PlacedSurface(Movable):
    """Pixels drawn off the device, and where their top-left one lands on
    it: a command drawn on its own, to be composited as one."""

    var pixels: MemorySurface
    var x: Int
    var y: Int

    def __init__(out self, var pixels: MemorySurface, x: Int, y: Int):
        self.pixels = pixels^
        self.x = x
        self.y = y

    @staticmethod
    def empty() -> PlacedSurface:
        """No pixels, which paint nothing."""
        return PlacedSurface(MemorySurface(0, 0), 0, 0)

    def mask(self) -> PlacedMask:
        """The alpha alone, placed where the pixels are."""
        return PlacedMask(
            BlurredMask(
                self.pixels.alpha(), self.pixels.width, self.pixels.height, 0
            ),
            self.x,
            self.y,
        )
