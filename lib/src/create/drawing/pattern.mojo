from std.reflection import call_location

from create._stop import _stop
from create.image.image import Image
from create.math import OptionalNumber


struct Pattern(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """An image repeated across a shape's fill, or across the background: a
    brick wall, a wooden floor, a hatching.

    ```mojo
    # In `__init__`, building the `bricks` field from an image you loaded:
    var bricks = Pattern(brick, width=32)

    # In `update`:
    canvas.fill(self.bricks)
    canvas.polygon((-200, -100), (200, -100), (200, 100), (-200, 100))
    ```

    **One tile** is the whole image, drawn `width` by `height` world units.
    Leave both out and a tile is the image's own size, one unit for each of
    its pixels, as `canvas.image` draws it. Give one and the other keeps the
    image's proportions. Give both and the image is stretched to fit them.
    A width or height of 0 or less stops the program, and so does an image
    with no pixels.

    **Placed by the world, not the shape.** Tiles start at the origin,
    `(0, 0)`, and repeat every `width` and `height` from there, whatever
    shape they fill. So two walls drawn side by side line up, and a shape
    drawn under `translate` or `rotate` carries its tiles with it. A shape's
    own `rotation` turns its tiles with it, about its centre. This is where a
    pattern differs from a `Gradient`, which stretches over each shape's
    bounding box.

    `canvas.fill(image)` fills with one image instead, covering the shape's
    bounding box (see `Canvas.fill`).

    **Sampled smoothly.** Each pixel blends the four texels nearest to it,
    which softens a tile drawn larger than its size. The style's
    `image_scaling` set to `ImageScaling.SHARP` keeps its pixels as
    hard-edged blocks instead. A tile drawn much
    smaller than its size has no such help, and shimmers as it moves.

    Only fills take a pattern: strokes, text, and shadows keep their
    colours. Copying one is cheap: the image's pixels are shared.
    """

    var _image: Image
    var _width: Float64
    var _height: Float64
    var _cover: Bool
    """Lay one image over each shape's bounding box instead of tiling:
    `canvas.fill(image)`, which has no tile size."""

    @always_inline
    def __init__(
        out self,
        image: Image,
        width: OptionalNumber = None,
        height: OptionalNumber = None,
    ):
        """A pattern of `image`, each tile `width` by `height` world units:
        the image's own size if neither is given, and its proportions kept
        if only one is."""
        if image.width() == 0 or image.height() == 0:
            _stop(
                "Pattern",
                String(
                    "image must not be empty, got width=",
                    image.width(),
                    ", height=",
                    image.height(),
                ),
                call_location(),
            )
        var w = Float64(image.width())
        var h = Float64(image.height())
        if width and height:
            w = width.value()
            h = height.value()
        elif width:
            h = h * width.value() / w
            w = width.value()
        elif height:
            w = w * height.value() / h
            h = height.value()
        if not (w > 0.0 and h > 0.0):
            _stop(
                "Pattern",
                String(
                    "width and height must be more than 0, got width=",
                    w,
                    ", height=",
                    h,
                ),
                call_location(),
            )
        self._image = image
        self._width = w
        self._height = h
        self._cover = False

    def __init__(out self, *, _covering: Image):
        """One image over each shape's bounding box: `canvas.fill(image)`."""
        self._image = _covering
        self._width = Float64(_covering.width())
        self._height = Float64(_covering.height())
        self._cover = True

    def image(self) -> Image:
        """The image each tile shows."""
        return self._image

    def width(self) -> Float64:
        """A tile's width, in world units."""
        return self._width

    def height(self) -> Float64:
        """A tile's height, in world units."""
        return self._height

    def __eq__(self, other: Pattern) -> Bool:
        """Whether the two fill alike: the same image, tiled at the same
        size or both covering."""
        if self._image._id != other._image._id or self._cover != other._cover:
            return False
        return self._cover or (
            self._width == other._width and self._height == other._height
        )

    def __ne__(self, other: Pattern) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        # An image isn't printable, so its size stands in for it.
        writer.write(
            "Pattern(image=<",
            self._image.width(),
            "x",
            self._image.height(),
            " image>",
        )
        if self._cover:
            writer.write(", cover)")
        else:
            writer.write(
                ", width=", self._width, ", height=", self._height, ")"
            )
