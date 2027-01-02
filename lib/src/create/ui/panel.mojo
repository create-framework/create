"""`Panel`: a surface for widgets to sit on."""

from std.memory import ArcPointer
from std.reflection import call_location

from create.color import Color
from create.app import App
from create.geometry import Anchor, Rectangle
from create.math import OptionalNumber
from create.drawing.style import _ResolvedStyle
from create.drawing import Canvas, Style
from create.color.color_scheme import ColorScheme
from ._theme import _PanelLook, _Theme, _replace_look
from ._frame import _Framed
from ._layout import _UNSIZED
from .orientation import Orientation
from .widget import Widget
from ._kind import _Kind
from ._standalone import (
    _blank_look_through_library,
    _look_through_library,
    _Looked,
    _update_through_library,
)


struct Panel(Copyable, Movable, Widget, _Framed, _Kind, _Looked):
    """A surface filling a rectangle, for widgets to sit on: a rounded card
    in its colours' `surface_container`, unless its `style` says
    otherwise. It reacts to nothing.

    ```mojo
    # In `__init__`, building the `card` field:
    var card = Panel(Rectangle((0, 0), 320, 200))

    # In `update`: the card, then what sits on it.
    self.card.update(app, canvas)
    canvas.draw(self.card)
    ```

    `content_color()` is the colour for text on it: its style's
    `text_color`, or the partner of its fill, so text on a dark panel can be
    drawn light.

    In a `UI`, it lays out what is added inside it as a `Column` does: one
    under the other from the top of its inside, `padding` short of each
    edge, `gap` apart, and across by `align`. With
    `orientation=Orientation.HORIZONTAL` it lays them out as a `Row` does
    instead, side by side from the left of its inside. A column or row added
    inside it is one of those widgets; give it `grow=1` to fill the panel's
    height, or its width when it is horizontal. With no `rect` of its own,
    it fits round them.
    """

    comptime _KIND = 6
    """Its kind's number (see `_Kind`)."""

    var rect: Rectangle
    """Where it is, and how big. A turned `rect` turns it, and in a `UI`
    the widgets it places turn with it."""
    var style: Style
    """Its own style, over the default card."""
    var orientation: Orientation
    """Which way a `UI` lays out the widgets in it: one under the other, or
    side by side."""
    var padding: OptionalNumber
    """How far inside its edges a `UI` places the widgets in it: twice the
    `UI`'s `spacing` when `None`."""
    var gap: OptionalNumber
    """What a `UI` leaves between each widget in it and the next: the
    `UI`'s `spacing` when `None`."""
    var align: Optional[Anchor]
    """Where a `UI` sets the widgets in it across it: at the left, centre,
    or right, each as wide as it prefers, or, when it is horizontal, at the
    top, centre, or bottom, each as tall as it prefers. Each stretches
    across it when `None`."""
    comptime _Look = _PanelLook
    var _look: ArcPointer[Self._Look]

    def __init__(
        out self,
        rect: Rectangle = _UNSIZED,
        *,
        style: Style = Style(),
        orientation: Orientation = Orientation.VERTICAL,
        padding: OptionalNumber = None,
        gap: OptionalNumber = None,
        align: Optional[Anchor] = None,
    ):
        self.rect = rect
        self.style = style
        self.orientation = orientation
        self.padding = padding._value
        self.gap = gap._value
        self.align = align
        self._look = _blank_look_through_library[Self]()
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(
            _PanelLook(_ResolvedStyle(), Color(0, 0, 0), Color(0, 0, 0))
        )

    def _settle_look(mut self):
        self._look = ArcPointer(_Theme.default().panel(self.style))

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Work out its look from its fields: call it before drawing it.

        It is drawn in the canvas's colours,
        `canvas.color_scheme()`."""
        _update_through_library(self, app, canvas, call_location())

    def _update(
        mut self, mut app: App, mut canvas: Canvas, theme: _Theme
    ) raises:
        """`update` in `theme`, as a `UI` updates it."""
        _replace_look(self._look, theme.panel(self.style))

    def surface_color(self) -> Color:
        """The colour the widgets on it sit on: its fill, or, with its fill
        switched off, what is beneath it."""
        return self._look[].surface

    def content_color(self) -> Color:
        """The colour for text on it."""
        return self._look[].content

    def _frame(self) -> Rectangle:
        return self.rect

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        var shape = rect.copy()
        shape.corner_radius = self._look[].style.corner_radius
        with canvas._with_style(self._look[].style):
            canvas.draw(shape)
