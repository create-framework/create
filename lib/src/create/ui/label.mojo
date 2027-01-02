"""`Label`: text placed in a rectangle."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location
from create.app import App
from create.geometry import Align, Rectangle
from create.math import Point
from create.drawing import Canvas, Style, Text
from create.drawing.style import _ResolvedStyle
from create.color.color_scheme import ColorScheme
from ._theme import _Theme, _replace_look
from ._frame import _Framed
from ._layout import _UNSIZED
from .text_field import _measure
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


struct Label(Copyable, Movable, Widget, _Framed, _Kind, _Looked, _TreeWidget):
    """Text placed in a rectangle, by an alignment: against its left edge
    unless told otherwise, as text in a form reads, in its centre with
    `Align.CENTER`, and so on. It reacts to nothing.

    ```mojo
    # In `__init__`, building the `title` field:
    var title = Label("Settings", Rectangle((0, 200), 300, 40), Align.CENTER)

    # In `update`:
    self.title.update(app, canvas)
    canvas.draw(self.title)
    ```

    Its text is drawn in its colours' text colour, in its own `style`
    over that; `Style(font_size=22)` makes a heading of it. The text is not
    wrapped or cut to the rectangle: the rectangle only places it.
    """

    comptime _KIND = 5
    """Its kind's number (see `_Kind`)."""

    var text: String
    """The text drawn."""
    var rect: Rectangle
    """Where the text is placed. A turned `rect` turns the text with it."""
    var alignment: Optional[Align]
    """Which point of `rect` the text is anchored to: the style's
    `text_alignment` when `None`, and its left edge when that is unset
    too."""
    var style: Style
    """Its own style, over the default text style."""
    comptime _Look = _ResolvedStyle
    var _look: ArcPointer[Self._Look]

    def __init__(
        out self,
        text: String,
        rect: Rectangle = _UNSIZED,
        alignment: Optional[Align] = None,
        *,
        var style: Style = Style(),
    ):
        self.text = text
        self.rect = rect
        self.alignment = alignment
        self.style = style^
        self._look = _blank_look_through_library[Self]()
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(_ResolvedStyle())

    def _settle_look(mut self):
        self._look = ArcPointer(
            _Theme.default().label(self.style, self.alignment, disabled=False)
        )

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Work out its look from its fields: call it before drawing it.

        It is drawn in the canvas's colours,
        `canvas.color_scheme()`, its text in the canvas's font."""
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
        _replace_look(
            self._look,
            theme.label(self.style, self.alignment, disabled=disabled),
        )

    def _place(mut self, rect: Rectangle):
        self.rect = rect

    def _measure(
        self, mut canvas: Canvas, theme: _Theme
    ) raises -> Tuple[Float64, Float64]:
        """The size it prefers in `theme`: its text's width, and one and a
        half times its text's size tall."""
        var look = theme.label(self.style, self.alignment, disabled=False)
        var width = _measure(canvas, self.text, look)
        return (width, look.font_size * 1.5)

    def _frame(self) -> Rectangle:
        return self.rect

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        with canvas._with_style(self._look[]):
            canvas.draw(
                Text(self.text, _anchor(rect, self._look[].text_alignment))
            )


def _anchor(rect: Rectangle, alignment: Align) -> Point:
    """The point of `rect` that text placed by `alignment` is anchored to:
    its centre, or the middle of the edge or the corner `alignment` names."""
    var x = rect.position.x
    var y = rect.position.y
    if (
        alignment == Align.LEFT
        or alignment == Align.TOP_LEFT
        or alignment == Align.BOTTOM_LEFT
    ):
        x -= rect.width / 2
    elif (
        alignment == Align.RIGHT
        or alignment == Align.TOP_RIGHT
        or alignment == Align.BOTTOM_RIGHT
    ):
        x += rect.width / 2
    if (
        alignment == Align.TOP
        or alignment == Align.TOP_LEFT
        or alignment == Align.TOP_RIGHT
    ):
        y += rect.height / 2
    elif (
        alignment == Align.BOTTOM
        or alignment == Align.BOTTOM_LEFT
        or alignment == Align.BOTTOM_RIGHT
    ):
        y -= rect.height / 2
    return Point(x, y)
