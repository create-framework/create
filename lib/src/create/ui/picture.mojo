"""`Picture`: an image filling a rectangle."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location
from create.app import App
from create.geometry import Rectangle
from create.drawing import Canvas, Style
from create.drawing.style import _ResolvedStyle
from create.image import Image
from ._theme import _Theme, _replace_look
from ._frame import _Framed
from ._layout import _UNSIZED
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
    """An image in a user interface, stretched to fill its rectangle, such as
    a logo above a menu or a portrait beside a form. It reacts to nothing.

    ```mojo
    # In `__init__`, building the `ui` field, with a `logo: Image`:
    var ui = UI()
    var menu = ui.add(Column(Rectangle((0, 0), 300, 400)))
    _ = ui.add(Picture(logo), menu)  # at the logo's own size
    _ = ui.add(Picture(logo, Rectangle((0, 250), 120, 40)))  # placed by hand
    ```

    The image fills `rect`, so a rect of another shape than the image's
    stretches it. A turned `rect` turns the image with it. Added to a `UI`
    with no rect, it takes its image's own size. Its `style`'s `tint` and
    `opacity` tint and fade it, and a disabled picture is faded.

    A picture is a widget, for a `UI`. To draw an image in a game's world,
    such as a sprite, keep the `Image` and a position of your own and draw
    it with `canvas.image`.
    """

    comptime _KIND = 11
    """Its kind's number (see `_Kind`)."""

    var image: Image
    """The image drawn."""
    var rect: Rectangle
    """Where the image is drawn: it is stretched to fill it, and turned with
    it."""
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
        var style: Style = Style(),
    ):
        self.image = image
        self.rect = rect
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
        with canvas._with_style(self._look[]):
            canvas.image(self.image, rect.position, rect.width, rect.height)
