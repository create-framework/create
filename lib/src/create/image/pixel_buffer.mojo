from std.reflection import SourceLocation, call_location

from create._stop import _stop
from create.color.color import Color
from .image import Image


struct PixelBuffer(Movable):
    """Pixels to change one at a time, and to show as an `Image`.

    The mutable half of an image: `set_pixel` writes a pixel and `pixel` reads
    one back. An `Image` never changes, so this is where one is built pixel by
    pixel, and `PixelBuffer(image)` is where one is changed, in a copy of its
    pixels. `snapshot` gives the pixels so far as an `Image` and leaves the
    buffer to be changed further. `Image(buffer^)` takes the pixels over
    without copying them, for a buffer that is finished with.

    ```mojo
    # In `__init__`: a picture with its top-left pixel turned red.
    var pixels = PixelBuffer(Image.load("hero.png"))
    pixels.set_pixel(0, 0, Color.RED)
    self.hero = Image(pixels^)
    ```

    Image coordinates, as `Image.pixel`: column `x` of row `y`, counted from
    the top-left corner, y down, not the canvas's screen space. Off the
    buffer, reads are transparent and writes do nothing. A new buffer is
    transparent.
    """

    var _data: List[UInt8]
    """RGBA, row-major from the top, 8 bits per channel. `Image` takes it
    over as its own pixels; the decoders fill it straight through its
    pointer."""
    var _width: Int
    var _height: Int

    @always_inline
    def __init__(out self, width: Int, height: Int):
        """A transparent buffer. Both dimensions must be 0 or more and their
        RGBA byte count must fit in an Int. Otherwise the program stops."""
        _check_dimensions("PixelBuffer", width, height, call_location())
        self = Self(_width=width, _height=height)

    def __init__(out self, image: Image):
        """A copy of `image`'s pixels, to change. `image` stays as it is."""
        self._width = image._width
        self._height = image._height
        self._data = image._pixels[].copy()

    def __init__(out self, *, _width: Int, _height: Int):
        self._width = _width
        self._height = _height
        self._data = List[UInt8](length=_width * _height * 4, fill=0)

    def __init__(out self, *, _copying: Self):
        self._width = _copying._width
        self._height = _copying._height
        self._data = _copying._data.copy()

    def width(self) -> Int:
        """The buffer's width in pixels."""
        return self._width

    def height(self) -> Int:
        """The buffer's height in pixels."""
        return self._height

    def snapshot(self) -> Image:
        """The pixels so far as an `Image`, as `canvas.snapshot` gives what is
        drawn so far. The image has a copy of the pixels, so the buffer can be
        changed further without changing the image.

        ```mojo
        # In `update`, with a `pixels: PixelBuffer` and a `picture: Image`
        # field: Space adds a pixel, shown at once.
        if app.input.just_pressed(Key.SPACE):
            self.pixels.set_pixel(8, 8, Color.RED)
            self.picture = self.pixels.snapshot()
        canvas.image(self.picture, (0, 0))
        ```

        Each snapshot copies every pixel. Take one when the pixels have
        changed, and keep it in a field, rather than one every frame."""
        return Image(PixelBuffer(_copying=self))

    def _take_data(deinit self) -> List[UInt8]:
        """The pixels, consuming the buffer: how `Image` takes them over
        without a copy."""
        return self._data^

    def pixel(self, x: Int, y: Int) -> Color:
        """The pixel in column `x` of row `y`, counted from the top-left
        corner. Outside the buffer it is `Color.TRANSPARENT`."""
        if x < 0 or y < 0 or x >= self._width or y >= self._height:
            return Color.TRANSPARENT
        var off = (y * self._width + x) * 4
        return Color(
            self._data[off],
            self._data[off + 1],
            self._data[off + 2],
            self._data[off + 3],
        )

    def set_pixel(mut self, x: Int, y: Int, color: Color):
        """Replace the pixel in column `x` of row `y`, counted from the
        top-left corner. Outside the buffer it does nothing."""
        if x < 0 or y < 0 or x >= self._width or y >= self._height:
            return
        var off = (y * self._width + x) * 4
        self._data[off] = color.red
        self._data[off + 1] = color.green
        self._data[off + 2] = color.blue
        self._data[off + 3] = color.alpha


def _fits_rgba(width: Int, height: Int) -> Bool:
    return height == 0 or width <= Int.max // 4 // height


@always_inline
def _check_dimensions(
    subject: StaticString, width: Int, height: Int, at: SourceLocation
):
    if width < 0 or height < 0:
        _stop(
            subject,
            String(
                "width and height must be 0 or more, got width=",
                width,
                ", height=",
                height,
            ),
            at,
        )
    if not _fits_rgba(width, height):
        _stop(
            subject,
            String(
                "the RGBA byte count must fit in an Int, got width=",
                width,
                ", height=",
                height,
            ),
            at,
        )
