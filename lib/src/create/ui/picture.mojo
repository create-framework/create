"""`Picture`: an image placed in a rectangle."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location
from create.app import App
from create.geometry import Align, Rectangle
from create.drawing import Canvas, Style
from create.drawing.style import _ResolvedStyle
from create.image import Image
from create.math import Vector
from ._theme import _Theme, _replace_look
from ._frame import _Framed
from ._layout import _UNSIZED
from ._text_size import _anchor
from .scaling import Scaling
from .widget import Widget
from ._tree_widget import _TreeWidget
from ._navigation import _Focus
from ._kind import _Kind
from ._standalone import (
    _Looked,
    _blank_look_through_library,
    _look_through_library,
    _update_through_library,
)


struct Picture(Copyable, Movable, Widget, _Framed, _Kind, _Looked, _TreeWidget):
    """An image in a user interface, fitted into its rectangle, such as a
    logo above a menu or a portrait beside a form. It reacts to nothing.

    ```mojo
    # In `__init__`, building the `ui` field, with a `logo: Image`:
    var ui = UI()
    var menu = ui.add(Column(Rectangle((0, 0), 300, 400)))
    _ = ui.add(Picture(logo), menu)  # at the logo's own size
    _ = ui.add(Picture(logo, Rectangle((0, 250), 120, 40)))  # placed by hand
    ```

    The image is scaled evenly to fit `rect` and centred in it, so a rect
    of another shape than the image's leaves room on one side. `scaling`
    chooses another way to size it, such as `Scaling.COVER` to fill the
    rect and cut off the rest, and `alignment` places it in the room left,
    such as `Align.LEFT` against the rect's left edge. A turned `rect` turns
    the image with it. Added to a `UI` with no rect, it takes its image's
    own size. Its `style`'s `tint` and `opacity` tint and fade it, and a
    disabled picture is faded.

    A picture is a widget, for a `UI`. To draw an image in a game's world,
    such as a sprite, keep the `Image` and a position of your own and draw
    it with `canvas.image`.
    """

    comptime _KIND = 11
    """Its kind's number (see `_Kind`)."""

    var image: Image
    """The image drawn."""
    var rect: Rectangle
    """Where the image is drawn: it is sized by `scaling` and placed by
    `alignment` in it, cut off at its edges, and turned with it."""
    var scaling: Scaling
    """How the image is sized in `rect`: fitted, covering it, stretched to
    fill it, or at its own size."""
    var alignment: Align
    """Which point of `rect` the image is placed at, when it doesn't fill
    `rect` exactly: its centre unless told otherwise, or the middle of the
    edge or the corner `alignment` names."""
    var style: Style
    """Its own style, over what `ui.set_style(picture=)` sets; its `tint`
    and `opacity` are what change how it is drawn."""
    comptime _Look = _ResolvedStyle
    var _look: ArcPointer[Self._Look]

    def __init__(
        out self,
        image: Image,
        rect: Rectangle = _UNSIZED,
        *,
        scaling: Scaling = Scaling.FIT,
        alignment: Align = Align.CENTER,
        var style: Style = Style(),
    ):
        self.image = image
        self.rect = rect
        self.scaling = scaling
        self.alignment = alignment
        self.style = style^
        self._look = _blank_look_through_library[Self]()
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(_ResolvedStyle())

    def _settle_look(mut self):
        self._look = ArcPointer(
            _Theme.default().picture(self.style, disabled=False)
        )

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Work out its look from its fields: call it before drawing it."""
        _update_through_library(self, app, canvas, call_location())

    def _update(
        mut self,
        mut app: App,
        mut canvas: Canvas,
        theme: _Theme,
        *,
        free: Bool,
        focus: _Focus = _Focus.standalone(),
        disabled: Bool = False,
        at: SourceLocation,
    ) raises:
        """`update` in `theme`, as a `UI` updates it; `disabled` fades it, as
        a disabled part of a `UI` does. It takes no input, so `free`,
        `focus`, and `at` go unused."""
        _replace_look(self._look, theme.picture(self.style, disabled=disabled))

    def _place(mut self, rect: Rectangle):
        self.rect = rect

    def _measure(
        self, mut canvas: Canvas, theme: _Theme
    ) raises -> Tuple[Float64, Float64]:
        """The size it prefers: its image's own."""
        return (Float64(self.image.width()), Float64(self.image.height()))

    def _frame(self) -> Rectangle:
        return self.rect

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        var size = _scaled_size(self.image, rect, self.scaling)
        var width = size[0]
        var height = size[1]
        # The image's point named by `alignment` goes on the rect's.
        var centre = _anchor(rect, self.alignment) - Vector(
            _anchor(Rectangle((0, 0), width, height), self.alignment)
        )
        with canvas._with_style(self._look[]):
            if width > rect.width or height > rect.height:
                with canvas.clip(rect):
                    canvas.image(self.image, centre, width, height)
            else:
                canvas.image(self.image, centre, width, height)


def _scaled_size(
    image: Image, rect: Rectangle, scaling: Scaling
) -> Tuple[Float64, Float64]:
    """The width and height `image` is drawn at in `rect` by `scaling`."""
    var width = Float64(image.width())
    var height = Float64(image.height())
    if scaling == Scaling.STRETCH or width <= 0.0 or height <= 0.0:
        return (rect.width, rect.height)
    if scaling == Scaling.OFF:
        return (width, height)
    # Scaled evenly, by the factor that makes one side meet the rect's: the
    # smaller for `FIT`, the larger for `COVER`. That side is the rect's own,
    # so no rounding takes it past the rect's edge.
    var across = rect.width / width
    var up = rect.height / height
    if (across <= up) == (scaling == Scaling.FIT):
        return (rect.width, height * across)
    return (width * up, rect.height)
