from std.atomic import Atomic
from std.ffi import _DLHandle, _Global
from std.memory import ArcPointer, unsafe_memcpy
from std.os import abort
from std.reflection import call_location

from create._bytes import le_uint, sign_extend_32
from create._library import load_library
from create._native import Slot, address, check, entry, layout_of
from create._path import (
    _caller_relative,
    _file_read_error,
    _open_file,
    _partial_file,
    _remove_if_there,
    _replace_with_partial,
    _sync_file,
)
from create._stop import _stop
from create.color.blend_mode import BlendMode
from create.color.color import Color
from create.math.number import Number
from create.math._transform32 import _Transform32
from create.math.point import Point, Point32
from create.math.transform import Transform
from create.math.vector import Vector
from ._blur import blur_rgba
from ._jpeg import mend_jpeg_header
from ._png import write_png
from ._filters import (
    blend_rgba,
    dilate_rgba,
    edges_rgba,
    erode_rgba,
    gray_rgba,
    invert_rgba,
    mask_rgba,
    posterize_rgba,
    threshold_rgba,
)
from .pixel_buffer import (
    PixelBuffer,
    _check_dimensions,
    _fits_rgba,
    _pixel_index,
)
from ._resample import resample_rgba
from .image_scaling import ImageScaling
from ._source import _Source
from .pixel import Pixel
from .shader import Shader, _check_fields


comptime _LoadImage = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_image_load`: the address of the resolved path, of the
`Optional[Image]` to load the image into, the program's
`layout_of[Image]()`, and the address of the error `String`; `False`,
having written the error, if the file can't be read or decoded or the
layouts differ."""


comptime _SaveImage = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_image_save`: the addresses of the `Image` and of the resolved
path, the program's `layout_of[Image]()`, and the address of the error
`String`; `False`, having written the error, if the file can't be written or
the layouts differ."""


def _new_image_ids() -> Atomic[Int64]:
    return Atomic[Int64](0)


comptime _IMAGE_IDS = _Global["create_image_ids", _new_image_ids]
"""Process-wide counter behind `Image._id`.

Global rather than per-`Image` because the point is uniqueness *between*
images, and global rather than per-backend because an image may be rendered
through more than one.
"""


def _next_image_id() -> Int:
    """The next never-yet-used image identity. Starts at 1, so 0 stays free
    to mean "no image"."""
    try:
        return Int(_IMAGE_IDS.get_or_create_ptr()[].fetch_add(1)) + 1
    except e:
        # The runtime could not allocate the process-wide counter.
        abort(
            String(
                "create: cannot allocate the image identity counter (", e, ")"
            )
        )


def _read_u16(data: List[UInt8], off: Int) -> Int:
    return le_uint(data.unsafe_ptr(), off, 2)


def _read_i32(data: List[UInt8], off: Int) -> Int:
    return sign_extend_32(_read_u32(data, off))


def _read_u32(data: List[UInt8], off: Int) -> Int:
    return le_uint(data.unsafe_ptr(), off, 4)


struct _BmpChannel(Copyable, ImplicitlyCopyable, Movable):
    """One channel of a BMP pixel, picked out by a bit mask, such as
    `0x00FF0000` for red in the usual 32-bit layout."""

    var mask: Int
    """Which bits of the pixel hold the channel; 0 if it has none."""
    var shift: Int
    """How far the mask's lowest bit is from the pixel's."""
    var top: Int
    """The channel's largest value, the mask shifted down to bit 0."""

    def __init__(out self, mask: Int):
        self.mask = mask
        self.shift = 0
        if mask != 0:
            while (mask >> self.shift) & 1 == 0:
                self.shift += 1
        self.top = mask >> self.shift

    def contiguous(self) -> Bool:
        """Whether the mask's bits sit side by side, as a channel's must."""
        return self.top & (self.top + 1) == 0

    def read(self, pixel: Int, absent: UInt8) -> UInt8:
        """The channel's value in `pixel`, scaled to 0–255, or `absent`
        if the mask is 0."""
        if self.mask == 0:
            return absent
        var value = (pixel & self.mask) >> self.shift
        if self.top == 255:
            return UInt8(value)
        return UInt8((value * 255 + self.top // 2) // self.top)


def _in_proportion(size: Int, side: Int, other: Int) -> Int:
    """The length of an image's `other` side once its `side` is resized to
    `size`: at least 1, unless there are no pixels to keep."""
    if size <= 0 or side == 0 or other == 0:
        return 0
    var length = Float64(other) * (Float64(size) / Float64(side))
    # Held where an `Int` can hold it: still far too large an image, which
    # the size check then refuses.
    return max(Int(min(length + 0.5, 1e18)), 1)


struct Image(Copyable, ImplicitlyCopyable, Movable):
    """A picture, loaded from a file or made by the program, and drawn with
    `canvas.image`: an asset, never changed once made. Each of its pixels is a
    `Color`, and copying an image is cheap, since copies share their pixels.

    - **Making one:** `Image.load` reads a PNG, JPEG, or BMP file,
      `Image.solid` and `Image.from_rgba` make one without a file,
      `Image(buffer^)` takes over the pixels of a `PixelBuffer`, built one by
      one, and `canvas.snapshot` gives what a canvas has drawn.
    - **Changing a copy:** `resize`, `crop`, `mask`, `blend`, and the filters
      (`blur`, `gray`, `erode`, and the rest, and `filter` with a `Shader` of
      your own) each return a new image and leave this one as it was.
      `PixelBuffer(image)` copies the pixels to change them one at a time.
    - **Reading one:** `pixel` reads one pixel, by its column and row or under
      a point where the image is drawn, and `pixel_index` gives the column
      and row under a point. `save` writes the image to a PNG file.

    ```mojo
    # In `__init__`, with a `hero: Image` field:
    self.hero = Image.load("hero.png").resize(width=128)
    # In `update`:
    canvas.image(self.hero, (0, 0))
    ```
    """

    var _pixels: ArcPointer[List[UInt8]]
    """RGBA, row-major from the top. Private so that nothing outside this
    package can change an image after it is made, which is what lets a copy
    of the image, and a backend's cache of it, share these rather than copy
    them."""
    var _width: Int
    var _height: Int
    var _id: Int
    """This image's identity, unique for the life of the process.

    A backend caches a copy or a GPU texture per image and needs a key that
    cannot collide. The pixel buffer's address cannot serve: free one image,
    allocate another, and the second inherits the first's cached image. A
    counter can only run out, and it never does at 63 bits.

    A resized image is a new image, with its own.
    """

    def __init__(out self, var pixels: PixelBuffer):
        """An image of `pixels`, which it takes over without copying."""
        self._width = pixels._width
        self._height = pixels._height
        self._pixels = ArcPointer(pixels^._take_data())
        self._id = _next_image_id()

    def width(self) -> Int:
        """The image's width in pixels."""
        return self._width

    def height(self) -> Int:
        """The image's height in pixels."""
        return self._height

    @staticmethod
    @always_inline
    def solid(width: Int, height: Int, color: Color) -> Image:
        """A `width` x `height` image every pixel of which is `color`.
        The same size rules as `PixelBuffer` apply."""
        _check_dimensions("Image.solid", width, height, call_location())
        return Image._solid(width, height, color)

    @staticmethod
    def _solid(width: Int, height: Int, color: Color) -> Image:
        var buffer = PixelBuffer(_width=width, _height=height)
        var ptr = buffer._data.unsafe_ptr()
        for i in range(width * height):
            var off = i * 4
            ptr[unsafe_offset=off] = color.red
            ptr[unsafe_offset=off + 1] = color.green
            ptr[unsafe_offset=off + 2] = color.blue
            ptr[unsafe_offset=off + 3] = color.alpha
        return Image(buffer^)

    @staticmethod
    @always_inline
    def from_rgba(width: Int, height: Int, data: List[UInt8]) -> Image:
        """A `width` x `height` image of `data` in RGBA bytes, row by row from
        the top-left corner. Bytes past `width * height * 4` are ignored.

        The same size rules as `PixelBuffer` apply. If `data` is shorter
        than the required byte count, the program stops.
        """
        _check_dimensions("Image.from_rgba", width, height, call_location())
        var count = width * height * 4
        if len(data) < count:
            _stop(
                "Image.from_rgba",
                String(
                    "data must hold at least ", count, " bytes, got ", len(data)
                ),
                call_location(),
            )
        return Image._from_rgba(width, height, data, count)

    @staticmethod
    def _from_rgba(
        width: Int, height: Int, data: List[UInt8], count: Int
    ) -> Image:
        var buffer = PixelBuffer(_width=width, _height=height)
        unsafe_memcpy(
            dest=buffer._data.unsafe_ptr(),
            src=data.unsafe_ptr(),
            count=count,
        )
        return Image(buffer^)

    def pixel(self, x: Int, y: Int) -> Color:
        """The pixel in column `x` of row `y`, counted from the top-left
        corner: image coordinates, unlike the canvas's. Outside the image
        it is `Color.TRANSPARENT`."""
        if x < 0 or y < 0 or x >= self._width or y >= self._height:
            return Color.TRANSPARENT
        var off = (y * self._width + x) * 4
        return Color(
            self._pixels[][off],
            self._pixels[][off + 1],
            self._pixels[][off + 2],
            self._pixels[][off + 3],
        )

    def pixel(self, point: Point, *, drawn_at: Point) -> Color:
        """The pixel under `point` when the image is drawn centred on
        `drawn_at` at its own size, as `canvas.image(image, drawn_at)` draws
        it. Outside the image it is `Color.TRANSPARENT`.

        `point` is in the units the image was drawn in: under a transform,
        pass `canvas.to_local(app.input.mouse_position)` rather than the
        mouse position itself."""
        return self.pixel(
            point,
            drawn_at=drawn_at,
            width=Float64(self._width),
            height=Float64(self._height),
        )

    def pixel(
        self, point: Point, *, drawn_at: Point, width: Number, height: Number
    ) -> Color:
        """The pixel under `point` when the image is drawn centred on
        `drawn_at`, stretched to `width` by `height`, as `canvas.image`
        draws it. Outside the image, or when the width or height is 0 or
        less, it is `Color.TRANSPARENT`.

        `point` is in the units the image was drawn in: under a transform,
        pass `canvas.to_local(app.input.mouse_position)` rather than the
        mouse position itself. Each pixel covers its left and top edges but
        not its right and bottom ones."""
        var column, row = self.pixel_index(
            point, drawn_at=drawn_at, width=width, height=height
        )
        return self.pixel(column, row)

    def pixel_index(self, point: Point, *, drawn_at: Point) -> Tuple[Int, Int]:
        """The column and row of the pixel under `point` when this image is drawn
        centred on `drawn_at` at its own size, as `canvas.image(image,
        drawn_at)` draws it: the `x` and `y` that `pixel` takes. A point
        outside the image gives a column or a row outside it too.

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
        """The column and row of the pixel under `point` when this image is drawn
        centred on `drawn_at`, stretched to `width` by `height`, as
        `canvas.image` draws it: the `x` and `y` that `pixel` takes.

        ```mojo
        # In `update`, with a `buffer: PixelBuffer` field drawn 400 by 400:
        var (x, y) = self.buffer.pixel_index(
            app.input.mouse_position, drawn_at=(0, 0), width=400, height=400
        )
        self.buffer.set_pixel(x, y, Color.RED)
        ```

        A point outside the image gives a column or a row outside it too,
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

    @always_inline
    def resize(
        self,
        width: Optional[Int] = None,
        height: Optional[Int] = None,
        *,
        scaling: ImageScaling = ImageScaling.SMOOTH,
    ) -> Image:
        """A copy of this image at `width` x `height`. Given only one of them,
        the other is kept in proportion, rounded to a whole pixel and at least
        1, as `canvas.draw` sizes a `Drawing`; given neither, the copy is this
        image's size.

        ```mojo
        # In `__init__`: a photo 400 pixels wide, as tall as its shape makes it.
        self.photo = Image.load("photo.jpg").resize(width=400)
        # A 16-pixel sprite 64 pixels wide, its pixels still hard-edged.
        var hero = Image.load("hero.png")
        self.hero = hero.resize(width=64, scaling=ImageScaling.SHARP)
        ```

        The copy is sampled as `canvas.image` samples it on an offscreen
        canvas. Made smaller, each pixel averages the ones it covers, so fine
        detail blends rather than being skipped, and a transparent pixel's
        colour doesn't tint its neighbours. Made larger, each pixel blends the
        ones around it, so a photo stays smooth; with
        `scaling=ImageScaling.SHARP` it takes the nearest one, so pixel art
        keeps its hard edges. This image is unchanged; the copy is a new image,
        with its own identity. The same size rules as `PixelBuffer` apply. An
        image with no pixels has no proportions, and stays empty when given one
        size."""
        var w, h = self._resized_dimensions(width, height)
        _check_dimensions("Image.resize", w, h, call_location())
        return self._resize(w, h, scaling)

    def _resized_dimensions(
        self, width: Optional[Int], height: Optional[Int]
    ) -> Tuple[Int, Int]:
        """The width and height `resize` gives, before they are checked."""
        if width and height:
            return (width.value(), height.value())
        if width:
            var w = width.value()
            return (w, _in_proportion(w, self._width, self._height))
        if height:
            var h = height.value()
            return (_in_proportion(h, self._height, self._width), h)
        return (self._width, self._height)

    def _resize(self, width: Int, height: Int, scaling: ImageScaling) -> Image:
        return Image(
            resample_rgba(
                self._pixels[].unsafe_ptr(),
                self._width,
                self._height,
                width,
                height,
                scaling,
            )
        )

    def filter[S: Shader](self, shader: S) -> Image:
        """A copy of this image with `shader` worked out for every pixel, at
        the same size. This image is unchanged; the copy is a new image, with
        its own identity.

        Each pixel's `Pixel` has the image's own coordinates as its
        `position`, as if the image were drawn centred on `(0, 0)` at its own
        size, and this image as its source, so `pixel.color` is the pixel
        being replaced and `pixel.sample` reads around it.

        ```mojo
        @fieldwise_init
        struct Swap(Shader):
            def color(self, pixel: Pixel) -> Color32:
                var c = pixel.color
                return Color32(c.blue, c.red, c.green, c.alpha)

        var swapped = picture.filter(Swap())
        ```
        """
        _check_fields[S]()
        var w = self._width
        var h = self._height
        var dst = PixelBuffer(_width=w, _height=h)
        if w == 0 or h == 0:
            return Image(dst^)
        var fw = Float32(w)
        var fh = Float32(h)
        # From the image's centred, y-up coordinates to its pixels: x across
        # and y down from the top-left corner.
        var source = _Source(
            self._pixels[]
            .unsafe_ptr()
            .unsafe_origin_cast[MutUntrackedOrigin](),
            w,
            h,
            _Transform32(
                Transform(
                    translation=Vector(Float64(w) / 2, Float64(h) / 2),
                    scale_x=1,
                    scale_y=-1,
                )
            ),
        )
        var out = dst._data.unsafe_ptr()
        for row in range(h):
            var y = fh / 2.0 - (Float32(row) + 0.5)
            var v = 1.0 - (Float32(row) + 0.5) / fh
            for column in range(w):
                var x = Float32(column) + 0.5 - fw / 2.0
                var u = (Float32(column) + 0.5) / fw
                var c = shader.color(
                    Pixel(
                        _position=Point32(x, y),
                        _local=Point32(u, v),
                        _column=column,
                        _row=row,
                        _source=source,
                    )
                )
                var off = (row * w + column) * 4
                out[unsafe_offset=off] = c.red
                out[unsafe_offset=off + 1] = c.green
                out[unsafe_offset=off + 2] = c.blue
                out[unsafe_offset=off + 3] = c.alpha
        return Image(dst^)

    @always_inline
    def crop(self, x: Int, y: Int, width: Int, height: Int) -> Image:
        """A copy of the region `width` x `height` pixels whose top-left
        corner is in column `x` of row `y`: image coordinates, as `pixel`
        counts them, from the image's top-left corner with rows going down.
        This image is unchanged; the copy is a new image, with its own
        identity.

        ```mojo
        # In `__init__`: the third tile of the second row of 32-pixel tiles.
        var tileset = Image.load("tiles.png")
        self.grass = tileset.crop(2 * 32, 1 * 32, 32, 32)
        ```

        A region that reaches past the image's edge is transparent there,
        as `pixel` is outside the image. A width or height below 0 stops
        the program. For a grid of equal frames, `Animation.from_sheet`
        cuts every cell at once.
        """
        _check_dimensions("Image.crop", width, height, call_location())
        return self._crop(x, y, width, height)

    def _crop(self, x: Int, y: Int, width: Int, height: Int) -> Image:
        var dst = PixelBuffer(_width=width, _height=height)
        # Wholly to the right or below, checked first so that `x + width`
        # can't overflow for an `x` near `Int.max`.
        if x >= self._width or y >= self._height:
            return Image(dst^)
        # The columns and rows the region shares with the image.
        var left = max(x, 0)
        var right = min(x + width, self._width)
        var top = max(y, 0)
        var bottom = min(y + height, self._height)
        if left >= right or top >= bottom:
            return Image(dst^)
        var src_ptr = self._pixels[].unsafe_ptr()
        var dst_ptr = dst._data.unsafe_ptr()
        var count = (right - left) * 4
        for row in range(top, bottom):
            unsafe_memcpy(
                dest=dst_ptr.unsafe_offset(
                    ((row - y) * width + (left - x)) * 4
                ),
                src=src_ptr.unsafe_offset((row * self._width + left) * 4),
                count=count,
            )
        return Image(dst^)

    def blur(self, radius: Number) -> Image:
        """A copy of this image blurred by `radius` pixels, at the same size.
        This image is unchanged; the copy is a new image, with its own
        identity.

        `radius` is in the image's own pixels and means what a shadow's
        `shadow_blur` means, so `image.blur(8)` is as soft as `shadow_blur=8`:
        a Gaussian blur of standard deviation `radius / 2`. Past the image's
        edge the blur reads the edge's own pixels, so the edges don't fade.
        A transparent pixel's colour doesn't tint its neighbours. A radius of
        0 or less blurs nothing, and one more than 1024 times the image's
        longer side blurs as that one does, since a wider blur changes no
        pixel.
        """
        var r = Float64(radius)
        # Written so that NaN blurs nothing too.
        var sigma = r / 2.0 if r > 0.0 else 0.0
        return Image(
            blur_rgba(
                self._pixels[].unsafe_ptr(), self._width, self._height, sigma
            )
        )

    def gray(self) -> Image:
        """A copy of this image in shades of gray. Each pixel becomes the gray
        of the same luminance (`Color.luminance`), so it looks as light as it
        did, and keeps its alpha. This image is unchanged; the copy is a new
        image, with its own identity."""
        return Image(
            gray_rgba(self._pixels[].unsafe_ptr(), self._width, self._height)
        )

    def invert(self) -> Image:
        """A copy of this image in its opposite colours, as on a photo's
        negative: each of red, green, and blue becomes 255 minus itself,
        and alpha is kept. This image is unchanged; the copy is a new image,
        with its own identity."""
        return Image(
            invert_rgba(self._pixels[].unsafe_ptr(), self._width, self._height)
        )

    def threshold(self, level: Number = 0.5) -> Image:
        """A copy of this image in black and white only, keeping each pixel's
        alpha. A pixel turns white when its gray, as `gray` makes it, is at
        least `level` on a scale from 0 (black) to 1 (white), and black when
        it is darker. `level` is clamped to 0..1, so 0 turns every pixel
        white. This image is unchanged; the copy is a new image, with its
        own identity."""
        var cut = Float64(level)
        # Written so that NaN clamps to 0 too.
        cut = min(cut, 1.0) if cut > 0.0 else 0.0
        return Image(
            threshold_rgba(
                self._pixels[].unsafe_ptr(), self._width, self._height, cut
            )
        )

    @always_inline
    def posterize(self, levels: Int) -> Image:
        """A copy of this image in fewer colours, as in a screen-printed
        poster: each of red, green, and blue is rounded to the nearest of
        `levels` evenly spaced values from 0 to 255, and alpha is kept.
        `posterize(2)` leaves each channel only 0 or 255, eight colours in
        all, and `posterize(256)` changes nothing.

        `levels` must be from 2 to 256. Otherwise the program stops. This
        image is unchanged; the copy is a new image, with its own identity.
        """
        if levels < 2 or levels > 256:
            _stop(
                "Image.posterize",
                String("levels must be from 2 to 256, got ", levels),
                call_location(),
            )
        return Image(
            posterize_rgba(
                self._pixels[].unsafe_ptr(), self._width, self._height, levels
            )
        )

    def erode(self, radius: Int = 1) -> Image:
        """A copy of this image with its light parts shrunk by `radius` pixels:
        each pixel becomes the darkest of those at most `radius` steps from
        it, a step being one pixel left, right, up, or down. So `erode(3)` is
        `erode()` three times over, and a radius of 0 or less changes nothing.

        Pixels are compared by their gray as `gray` makes it times their
        alpha, so a transparent pixel counts as dark whatever its colour. The
        darkest is taken whole, alpha included, so no new colour appears, and
        a sprite on a transparent background shrinks. This image is unchanged;
        the copy is a new image, with its own identity."""
        return Image(
            erode_rgba(
                self._pixels[].unsafe_ptr(), self._width, self._height, radius
            )
        )

    def dilate(self, radius: Int = 1) -> Image:
        """A copy of this image with its light parts grown by `radius` pixels:
        each pixel becomes the lightest of those at most `radius` steps from
        it, a step being one pixel left, right, up, or down. So `dilate(3)` is
        `dilate()` three times over, and a radius of 0 or less changes nothing.

        Pixels are compared by their gray as `gray` makes it times their
        alpha, so a transparent pixel counts as dark whatever its colour. The
        lightest is taken whole, alpha included, so no new colour appears, and
        a sprite on a transparent background grows. This image is unchanged;
        the copy is a new image, with its own identity."""
        return Image(
            dilate_rgba(
                self._pixels[].unsafe_ptr(), self._width, self._height, radius
            )
        )

    def mask(
        self, mask: Image, *, scaling: ImageScaling = ImageScaling.SMOOTH
    ) -> Image:
        """A copy of this image showing only where `mask` is white: each
        pixel keeps as much of its alpha as the pixel of `mask` at the same
        place is light and opaque. This image is unchanged; the copy is a
        new image, with its own identity.

        A white, opaque pixel of `mask` keeps the pixel as it is, and a
        black or transparent one removes it; a gray in between, or a white
        that is half transparent, keeps it partly, which is what gives a
        soft edge. So a mask can be either kind of file: a white shape on a
        transparent background, as a PNG often is, or white on black, as a
        grayscale JPEG is. Brightness is measured as `gray` measures it, and
        red, green, and blue are kept as they are. A `mask` of another size
        is stretched to this image's size first, as `resize` stretches it by
        `scaling`, which makes a mask that is enlarged soft or hard-edged.

        ```mojo
        # In `__init__`: a portrait cut to a soft-edged circle.
        var face = Image.load("face.jpg")
        self.portrait = face.mask(Image.load("soft-circle.png"))
        ```
        """
        if mask._width == self._width and mask._height == self._height:
            return self._mask(mask)
        return self._mask(mask._resize(self._width, self._height, scaling))

    def _mask(self, mask: Image) -> Image:
        """`mask`, with `mask` already this image's size."""
        return Image(
            mask_rgba(
                self._pixels[].unsafe_ptr(),
                mask._pixels[].unsafe_ptr(),
                self._width,
                self._height,
            )
        )

    def blend(
        self,
        other: Image,
        mode: BlendMode = BlendMode.NORMAL,
        opacity: Number = 1.0,
        position: Point = Point(0, 0),
    ) -> Image:
        """A copy of this image with `other` blended into it by `mode`, as
        drawing `other` over this image with that `blend_mode` would
        combine them. This image is unchanged; the copy is a new image, with
        its own identity.

        The copy is this image's size, with `other` centred on `position`, as
        `canvas.image(other, position)` places it on an offscreen canvas of
        this image's size: `(0, 0)` is this image's centre, which is where
        `other` goes if `position` is left out, and y increases upwards, in
        pixels. `other` lands on whole pixels, an edge halfway between two
        going right or down, so one that differs from this image's width by
        an odd number lies half a pixel right of the centre. A `position` of
        NaN blends nothing. Outside `other`, the pixels are this image's; what
        of `other` falls outside this image is cut off. Each pixel follows
        `BlendMode`'s formula, the one drawing uses, and `opacity` fades
        `other` as the style's `opacity` fades an image: 1 blends it fully,
        and 0, or NaN, leaves this image as it is.

        Where this image is transparent, `other` shows as it is in every
        mode, so an opaque `other` fills a sprite's transparent background.
        To keep the sprite's outline, mask the result with the sprite's own
        shape: `sprite.blend(paper, mode).mask(sprite.threshold(0))`.

        ```mojo
        # In `__init__`: a light leak screened over a photo.
        var photo = Image.load("photo.jpg")
        self.lit = photo.blend(Image.load("light-leak.png"), BlendMode.SCREEN)
        # A logo 100 pixels right of the centre and 50 above it.
        var logo = Image.load("logo.png")
        self.signed = photo.blend(logo, position=(100, 50))
        ```
        """
        # As the style's opacity reaches an image's texels (`_tinted`).
        # Written so that NaN gives 0 too.
        var alpha = 255.0 * Float64(opacity)
        var faded = UInt8(min(alpha, 255.0)) if alpha > 0.0 else UInt8(0)
        return Image(
            blend_rgba(
                self._pixels[].unsafe_ptr(),
                self._width,
                self._height,
                other._pixels[].unsafe_ptr(),
                other._width,
                other._height,
                position,
                mode,
                faded,
            )
        )

    def edges(self) -> Image:
        """A copy of this image showing its edges in gray: white where the
        brightness or the opacity changes sharply, such as at an outline or
        around a sprite, and black where both are even. Brightness is each
        pixel's gray as `gray` makes it times its alpha, so a transparent
        pixel's colour doesn't count. An edge from black to white or from
        clear to opaque, or any sharper one, is full white. Each pixel keeps
        its alpha. The image's own border is not an edge. This
        image is unchanged; the copy is a new image, with its own identity.
        """
        return Image(
            edges_rgba(self._pixels[].unsafe_ptr(), self._width, self._height)
        )

    @staticmethod
    def _stem_end(path: String) -> Int:
        """Index of the last `.` in `path`, or its length when it has none.

        Where the stem ends and any extension begins. Scans the whole path,
        not just the last segment, so `assets/v1.2/image` reports the dot in
        the directory: long-standing behaviour, pinned by test.
        """
        var bytes = path.as_bytes()
        var end = len(bytes)
        for i in range(len(bytes)):
            if bytes[i] == 46:  # '.'
                end = i
        return end

    @staticmethod
    def _extension(path: String) -> String:
        var bytes = path.as_bytes()
        var dot = Image._stem_end(path)
        if dot == len(bytes):
            return ""
        var ext = String()
        for i in range(dot + 1, len(bytes)):
            ext += String(chr(Int(bytes[i]) | 32))  # lowercase
        return ext

    @staticmethod
    def _supports_extension(ext: String) -> Bool:
        """Whether `load` has a decoder for this lowercase extension.

        The one list of formats the library reads. `from_folder` filters a
        directory with it; keep it in step with `load`'s dispatch below.
        """
        return ext == "png" or ext == "jpg" or ext == "jpeg" or ext == "bmp"

    @staticmethod
    def _png_can_hold(data: List[UInt8], width: Int, height: Int) -> Bool:
        """Whether a PNG of `data`'s length can hold `width` x `height`
        pixels, given that libpng has accepted its header.

        A PNG's compression, deflate, makes data at most 1032 times smaller.
        """
        # The header is always the first chunk, so its fields have fixed
        # places: the bits per channel, then the colour type.
        var channels: Int
        if data[25] == 2:  # RGB
            channels = 3
        elif data[25] == 4:  # gray and alpha
            channels = 2
        elif data[25] == 6:  # RGBA
            channels = 4
        else:  # gray, or an index into a palette
            channels = 1
        var bits = Int(data[24]) * channels
        return width * height <= len(data) * 1032 * 8 // bits

    @staticmethod
    def _load_png(data: List[UInt8]) raises -> Image:
        var lib: _DLHandle
        try:
            lib = load_library("libpng16", 16)
        except:
            raise Error("cannot decode the PNG (PNG library unavailable)")
        var img = Array[UInt8, 104](fill=0)
        img[8] = 1  # PNG_IMAGE_VERSION

        var ok = lib.call["png_image_begin_read_from_memory", Int](
            img.unsafe_ptr(), data.unsafe_ptr(), len(data)
        )
        if ok == 0:
            raise Error("cannot decode the PNG (corrupt data)")

        var w = le_uint(img.unsafe_ptr(), 12, 4)
        var h = le_uint(img.unsafe_ptr(), 16, 4)
        if w == 0 or h == 0 or not _fits_rgba(w, h):
            lib.call["png_image_free"](img.unsafe_ptr())
            raise Error("cannot decode the PNG (invalid dimensions)")
        # Checked before the pixels are allocated: a damaged file can claim
        # more of them than there is memory for, which would end the program.
        if not Image._png_can_hold(data, w, h):
            lib.call["png_image_free"](img.unsafe_ptr())
            raise Error("cannot decode the PNG (corrupt data)")
        img[20] = 3  # PNG_FORMAT_RGBA
        # A 16-bit PNG that doesn't say how its values are encoded holds sRGB,
        # as an 8-bit one does. libpng would otherwise take them as linear,
        # and brighten them. The flag is set here because beginning the read
        # clears the flags.
        img[24] = 4  # PNG_IMAGE_FLAG_16BIT_sRGB

        var buffer = PixelBuffer(_width=w, _height=h)
        var ok2 = lib.call["png_image_finish_read", Int](
            img.unsafe_ptr(), Int(0), buffer._data.unsafe_ptr(), Int(0), Int(0)
        )
        lib.call["png_image_free"](img.unsafe_ptr())

        if ok2 == 0:
            raise Error("cannot decode the PNG (corrupt data)")
        return Image(buffer^)

    @staticmethod
    def _load_jpeg(var data: List[UInt8]) raises -> Image:
        var lib: _DLHandle
        try:
            lib = load_library("libturbojpeg", 0)
        except:
            raise Error("cannot decode the JPEG (JPEG library unavailable)")
        var handle = lib.call["tjInitDecompress", Int]()
        if handle == 0:
            raise Error("cannot start the JPEG decoder")

        # The decoder reports a warning as a failure, and gives one for harmless
        # oddities as well as for damaged pixels. The harmless ones are mended
        # first, so any failure it still reports is damage.
        mend_jpeg_header(data)
        # Some programs leave out the end marker. With one added, a JPEG that
        # lacks only that decodes without a warning, while one cut short inside
        # a scan still gives one. A progressive JPEG cut exactly between two
        # scans gives none: it is a whole picture with less detail, and loads
        # as one. The decoder ignores anything after the first end marker.
        data.append(0xFF)
        data.append(0xD9)

        # The decoder reads the size itself, so every JPEG it can decode
        # has one: fill bytes before a marker, and markers without a
        # length, are its to skip.
        # A buffer for each value the call writes, as the other bindings do.
        var width = List[Int32](length=1, fill=0)
        var height = List[Int32](length=1, fill=0)
        var subsampling = List[Int32](length=1, fill=0)
        var colorspace = List[Int32](length=1, fill=0)
        var read = lib.call["tjDecompressHeader3", Int32](
            handle,
            data.unsafe_ptr(),
            len(data),
            width.unsafe_ptr(),
            height.unsafe_ptr(),
            subsampling.unsafe_ptr(),
            colorspace.unsafe_ptr(),
        )
        if read != 0:
            lib.call["tjDestroy"](handle)
            raise Error("cannot decode the JPEG (corrupt data)")
        if colorspace[0] == 3 or colorspace[0] == 4:  # TJCS_CMYK, TJCS_YCCK
            lib.call["tjDestroy"](handle)
            raise Error("cannot decode the JPEG (CMYK colours are unsupported)")
        var w = Int(width[0])
        var h = Int(height[0])
        # The decoder refuses a JPEG of width or height 0, and neither can
        # be more than 65535, so the pixels always fit.
        debug_assert(
            w > 0 and h > 0 and _fits_rgba(w, h),
            "the JPEG decoder gave a size outside 1 to 65535",
        )

        var buffer = PixelBuffer(_width=w, _height=h)
        var result = lib.call["tjDecompress2", Int32](
            handle,
            data.unsafe_ptr(),
            len(data),
            buffer._data.unsafe_ptr(),
            Int32(w),
            Int32(0),
            Int32(h),
            Int32(7),  # TJPF_RGBA
            Int32(0),
        )
        lib.call["tjDestroy"](handle)

        if result != 0:
            raise Error("cannot decode the JPEG (corrupt data)")
        return Image(buffer^)

    @staticmethod
    @always_inline
    def load(path: String) raises -> Image:
        """Load an image file. Supports BMP, PNG, and JPEG.

        A relative `path` is resolved against the directory of the calling
        source file, not the working directory, so
        `Image.load("assets/hero.png")` finds the file beside the program
        wherever it is run from. If the file cannot be read or decoded,
        the error names its absolute path.

        A BMP whose alpha is 0 in every pixel loads opaque: most programs
        write a 32-bit BMP's fourth byte as 0 without meaning it as
        transparency. A JPEG in CMYK, the colours of print, can't be loaded:
        save it as RGB first.
        """
        # The path is resolved here, where the program's line is known; the
        # library reads and decodes the file, which a program would
        # otherwise compile.
        var resolved = _caller_relative(path)
        var image = Slot(Optional[Image]())
        var error = Slot(String())
        try:
            var ok = entry[_LoadImage, "create_image_load"]()(
                address(resolved),
                image.address(),
                layout_of[Image](),
                error.address(),
            )
            _ = resolved^  # passed by address only: kept alive past the call
            check(ok, error^)
        except e:
            raise Error("Image.load: ", e)
        var loaded = image^.take()
        return loaded.take()

    @always_inline
    def save(self, path: String) raises:
        """Save the image to a PNG file, replacing anything there, with every
        pixel as it is, alpha included.

        ```mojo
        # In `__init__`: a texture made in code, kept as a file.
        var buffer = PixelBuffer(64, 64)
        for y in range(64):
            for x in range(64):
                buffer.set_pixel(x, y, Color.hsv(Float64(x + y) * 2.8, 0.6, 1.0))
        Image(buffer^).save("texture.png")
        ```

        The save happens whole or not at all, as `save_text`'s does: a crash
        or a power cut during the save leaves the old file as it was. A
        missing folder on the way is created. A relative `path` is resolved
        against the directory of the calling source file, as `load`'s is. A
        file that can't be written raises, naming the file, and so does an
        image with no pixels, since a PNG can't hold one.

        The program stops unless `path` ends in `.png`, in any case.
        """
        var resolved = _caller_relative(path)
        if Image._extension(resolved) != "png":
            _stop(
                "Image.save",
                String('path must end in ".png", got "', path, '"'),
                call_location(),
            )
        var error = Slot(String())
        try:
            var ok = entry[_SaveImage, "create_image_save"]()(
                address(self),
                address(resolved),
                layout_of[Image](),
                error.address(),
            )
            _ = resolved^  # passed by address only: kept alive past the call
            check(ok, error^)
        except e:
            raise Error("Image.save: ", e)

    def _save(self, path: String) raises:
        """`save`, to a path already resolved: the library's half."""
        var partial = _partial_file(path)
        try:
            write_png(self._pixels[], self._width, self._height, partial.path)
        except e:
            _remove_if_there(partial.path)
            raise Error(String(e).replace(partial.path, path))
        _sync_file(path, partial.path)
        _replace_with_partial(path, partial)

    @staticmethod
    def _load(path: String) raises -> Image:
        """`load`, from a path already resolved, without the call's subject."""
        var data: List[UInt8]
        with _open_file(path, "r") as file:
            try:
                data = file.read_bytes()
            except e:
                raise _file_read_error(path, e)

        var ext = Image._extension(path)
        try:
            if ext == "png":
                return Image._load_png(data)
            if ext == "jpg" or ext == "jpeg":
                return Image._load_jpeg(data^)
            if ext == "bmp":
                return Image._load_bmp(data)
            raise Error(
                "unsupported image extension, expected .bmp, .png, .jpg or"
                " .jpeg"
            )
        except e:
            raise Error(e, ": ", path)

    @staticmethod
    def _load_bmp(data: List[UInt8]) raises -> Image:
        if len(data) < 54:
            raise Error("cannot decode the BMP (truncated header)")
        if data[0] != 66 or data[1] != 77:  # "BM"
            raise Error("cannot decode the BMP (invalid signature)")

        var pixel_offset = _read_u32(data, 10)
        var dib_size = _read_u32(data, 14)
        if dib_size < 40:
            raise Error("cannot decode the BMP (unsupported DIB header)")

        var w = _read_i32(data, 18)
        var raw_h = _read_i32(data, 22)
        var top_down = raw_h < 0
        var h = -raw_h if top_down else raw_h
        var bpp = _read_u16(data, 28)
        var compression = _read_u32(data, 30)

        if bpp != 24 and bpp != 32:
            raise Error(
                "cannot decode the BMP (expected 24 or 32 bits per pixel, got ",
                bpp,
                ")",
            )
        # BI_RGB (0) stores the channels at fixed places; BI_BITFIELDS (3)
        # and BI_ALPHABITFIELDS (6) give a mask for each, which only a
        # 32-bit file may use here.
        var bitfields = compression == 3 or compression == 6
        if compression != 0 and not (bitfields and bpp == 32):
            raise Error("cannot decode the BMP (compression is unsupported)")

        # Rows are padded to a 4-byte boundary, which the stride formula
        # already gives as exactly `w * 4` at 32-bit.
        var bytes_per_px = bpp // 8
        var row_stride = ((w * bytes_per_px + 3) // 4) * 4
        if w <= 0 or h <= 0 or not _fits_rgba(w, h):
            raise Error("cannot decode the BMP (invalid dimensions)")

        # The masks sit at 54 whatever the header's size: inside a V2 or
        # later header, or just after a 40-byte one. A V3 or later header,
        # and BI_ALPHABITFIELDS, add the alpha mask after them.
        var has_alpha_mask = dib_size >= 56 or compression == 6
        var header_end = 14 + dib_size
        if bitfields:
            var masks_end = 66 + (4 if has_alpha_mask else 0)
            if len(data) < masks_end:
                raise Error("cannot decode the BMP (truncated header)")
            header_end = max(header_end, masks_end)
        if pixel_offset < header_end or pixel_offset > len(data):
            raise Error("cannot decode the BMP (invalid pixel offset)")
        if h > (len(data) - pixel_offset) // row_stride:
            raise Error("cannot decode the BMP (truncated pixel data)")

        var red = _BmpChannel(0x00FF0000)
        var green = _BmpChannel(0x0000FF00)
        var blue = _BmpChannel(0x000000FF)
        var alpha = _BmpChannel(0)
        if bitfields:
            red = _BmpChannel(_read_u32(data, 54))
            green = _BmpChannel(_read_u32(data, 58))
            blue = _BmpChannel(_read_u32(data, 62))
            if has_alpha_mask:
                alpha = _BmpChannel(_read_u32(data, 66))
            if not (
                red.contiguous()
                and green.contiguous()
                and blue.contiguous()
                and alpha.contiguous()
            ):
                raise Error("cannot decode the BMP (invalid bit masks)")
        elif bpp == 32:
            alpha = _BmpChannel(0xFF000000)
        # Many writers leave alpha 0 in every pixel: a BI_RGB file's fourth
        # byte is reserved, and some give an alpha mask they never fill.
        # Read as alpha, that would load the image invisible, so alpha
        # counts only when some pixel sets it, as browsers decide.
        if alpha.mask != 0 and not Image._bmp_has_alpha(
            data, pixel_offset, w, h, row_stride, alpha.mask
        ):
            alpha = _BmpChannel(0)

        # The usual layout, blue, green, red, and perhaps alpha a byte each,
        # copies bytes; any other goes through the masks.
        var bytewise = (
            red.mask == 0x00FF0000
            and green.mask == 0x0000FF00
            and blue.mask == 0x000000FF
            and (alpha.mask == 0 or alpha.mask == 0xFF000000)
        )
        var buffer = PixelBuffer(_width=w, _height=h)
        var dst = buffer._data.unsafe_ptr()
        var src_ptr = data.unsafe_ptr()
        for row in range(h):
            # Bottom-up is the BMP default; a negative height means the
            # rows were stored top-down instead.
            var src_row = (h - 1 - row) if not top_down else row
            var src_base = pixel_offset + src_row * row_stride
            var d = row * w * 4
            if bytewise:
                for col in range(w):
                    var src = src_base + col * bytes_per_px
                    dst[unsafe_offset=d] = data[src + 2]  # R
                    dst[unsafe_offset=d + 1] = data[src + 1]  # G
                    dst[unsafe_offset=d + 2] = data[src]  # B
                    dst[unsafe_offset=d + 3] = (
                        data[src + 3] if alpha.mask != 0 else 255
                    )
                    d += 4
            else:
                for col in range(w):
                    var px = le_uint(
                        src_ptr, src_base + col * bytes_per_px, bytes_per_px
                    )
                    dst[unsafe_offset=d] = red.read(px, 0)
                    dst[unsafe_offset=d + 1] = green.read(px, 0)
                    dst[unsafe_offset=d + 2] = blue.read(px, 0)
                    dst[unsafe_offset=d + 3] = alpha.read(px, 255)
                    d += 4

        return Image(buffer^)

    @staticmethod
    def _bmp_has_alpha(
        data: List[UInt8],
        pixel_offset: Int,
        w: Int,
        h: Int,
        row_stride: Int,
        mask: Int,
    ) -> Bool:
        """Whether any pixel of a 32-bit BMP has a bit of `mask`, its
        alpha, set."""
        var src = data.unsafe_ptr()
        for row in range(h):
            var base = pixel_offset + row * row_stride
            for col in range(w):
                if le_uint(src, base + col * 4, 4) & mask != 0:
                    return True
        return False
