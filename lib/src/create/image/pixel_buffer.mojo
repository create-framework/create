from std.reflection import SourceLocation, call_location

from create._stop import _stop
from create.color.color import Color
from create.math.functions import floor
from create.math.number import Number
from create.math.point import Point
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

    def pixel_index(self, point: Point, *, drawn_at: Point) -> Tuple[Int, Int]:
        """The column and row of the pixel under `point` when the buffer's image is drawn
        centred on `drawn_at` at its own size, as `canvas.image(image,
        drawn_at)` draws it: the `x` and `y` that `pixel` takes. A point
        outside the buffer gives a column or a row outside it too.

        `point` is in the units the image was drawn in: under a transform,
        pass `canvas.to_local(app.input.mouse_position)` rather than the
        mouse position itself."""
        return self.pixel_index(
            point,
            drawn_at=drawn_at,
            width=Float64(self._width),
            height=Float64(self._height),
        )

    def pixel_index(
        self, point: Point, *, drawn_at: Point, width: Number, height: Number
    ) -> Tuple[Int, Int]:
        """The column and row of the pixel under `point` when the buffer's image is drawn
        centred on `drawn_at`, stretched to `width` by `height`, as
        `canvas.image` draws it: the `x` and `y` that `pixel` takes.

        ```mojo
        # In `update`, with a `buffer: PixelBuffer` field drawn 400 by 400:
        var (x, y) = self.buffer.pixel_index(
            app.input.mouse_position, drawn_at=(0, 0), width=400, height=400
        )
        self.buffer.set_pixel(x, y, Color.RED)
        ```

        A point outside the buffer gives a column or a row outside it too,
        counted on in pixels of the same size, so a brush whose middle is off
        the edge still reaches the pixels it covers. When the width or height
        is 0 or less, or a number is NaN, nothing is drawn to be under the
        point, and it is `(-1, -1)`. Each pixel covers its left and top edges
        but not its right and bottom ones."""
        return _pixel_index(
            self._width,
            self._height,
            point,
            drawn_at,
            Float64(width),
            Float64(height),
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


def _pixel_index(
    columns: Int,
    rows: Int,
    point: Point,
    drawn_at: Point,
    width: Float64,
    height: Float64,
) -> Tuple[Int, Int]:
    """The column and row under `point` of `columns` x `rows` pixels drawn
    `width` by `height`, centred on `drawn_at`, or `(-1, -1)` when nothing is
    drawn or a number is NaN."""
    # How far across and down the pixels `point` is, from 0 at the top-left
    # corner to 1 at the bottom-right. The canvas's y is up, rows count down.
    var across = (point.x - drawn_at.x) / width + 0.5
    var down = (drawn_at.y - point.y) / height + 0.5
    # Written so that NaN fails too.
    if not (width > 0.0 and height > 0.0 and across == across and down == down):
        return (-1, -1)
    return (_index_at(across, columns), _index_at(down, rows))


def _index_at(along: Float64, count: Int) -> Int:
    """Which of `count` pixels side by side is `along` of the way from the
    first one's start, 0, to the last one's end, 1: below 0 before the start,
    and `count` or more from the end on."""
    # Held where an `Int` has room to spare, infinities included. `along` is
    # held first, since infinity times a `count` of 0 is NaN.
    comptime FAR = 1e15
    var held = min(max(along, -FAR), FAR)
    var index = Int(floor(min(max(held * Float64(count), -FAR), FAR)))
    # A value a rounding error from an end stays on its own side of it.
    if along < 0.0:
        return min(index, -1)
    if along < 1.0:
        return min(index, count - 1)
    return max(index, count)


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
