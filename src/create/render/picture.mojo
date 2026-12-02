from create.geometry import Rectangle
from create.image.image import Image
from create.math.number import Number
from create.math.optional_number import OptionalNumber
from create.math.point import Point
from create.math.transform import Transform
from create.math.vector import Vector
from .canvas import Canvas
from .drawable import Drawable


struct Picture(Copyable, Drawable, Movable):
    """An `Image` placed in the world, to draw with `canvas.draw`.

    An `Image` is an asset: the pixels, loaded once and shared, with no place
    of its own. A `Picture` is one place to draw it, centred on `position`,
    stretched to `width` by `height` and turned by `rotation`, so
    `canvas.draw(picture)` draws what `canvas.image(image, position, width,
    height)` draws, turned about its centre, tinted and faded by the
    style's `tint` and `opacity`. As a value it can be kept in a
    field and be one part of a `Drawable` of your own:

    ```mojo
    @fieldwise_init
    struct Card(Drawable):
        var frame: Rectangle
        var portrait: Picture

        def draw_to(self, mut canvas: Canvas):
            canvas.draw(self.frame)
            canvas.draw(self.portrait)
    ```

    Copying a `Picture` shares its image's pixels, as copying the `Image`
    does, so several pictures of one image cost nothing more.
    """

    var image: Image
    """The image drawn."""
    var position: Point
    """Where its centre is."""
    var width: Float64
    """How wide it is drawn, in units."""
    var height: Float64
    """How tall it is drawn, in units."""
    var rotation: Float64
    """How far it is turned about `position`, in radians counter-clockwise;
    0 is upright."""

    def __init__(
        out self,
        image: Image,
        position: Point,
        *,
        rotation: OptionalNumber = 0.0,
    ):
        """The image at its own size: one unit per image pixel, as
        `canvas.image(image, position)` draws it, turned by `rotation`."""
        self.width = Float64(image.width())
        self.height = Float64(image.height())
        self.image = image
        self.position = position
        self.rotation = rotation.or_else(0.0)

    def __init__(
        out self,
        image: Image,
        position: Point,
        width: Number,
        height: Number,
        *,
        rotation: OptionalNumber = 0.0,
    ):
        """The image stretched to `width` by `height`, turned by
        `rotation`."""
        self.image = image
        self.position = position
        self.width = Float64(width)
        self.height = Float64(height)
        self.rotation = rotation.or_else(0.0)

    def bounds(self) -> Rectangle:
        """The rectangle it covers: `width` by `height`, centred on
        `position` and turned by `rotation`, as `Rectangle` turns."""
        return Rectangle(
            self.position, self.width, self.height, rotation=self.rotation
        )

    def move_to(self, position: Point) -> Self:
        """The picture centred on `position` instead; this one is
        unchanged."""
        var moved = self.copy()
        moved.position = position
        return moved^

    def translate(self, delta: Vector) -> Self:
        """The picture moved by `delta`; this one is unchanged."""
        var moved = self.copy()
        moved.position = moved.position + delta
        return moved^

    def draw_to(self, mut canvas: Canvas):
        if self.rotation == 0.0:
            canvas.image(self.image, self.position, self.width, self.height)
            return
        # Turned about its centre: the turn, then moved back so the centre
        # stays put.
        var centre = Vector(self.position)
        with canvas.transform(
            Transform(
                translation=centre - centre.rotate(self.rotation),
                rotation=self.rotation,
            )
        ):
            canvas.image(self.image, self.position, self.width, self.height)
