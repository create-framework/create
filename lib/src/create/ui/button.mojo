"""`Button`: a widget with a line of text on it, which the mouse clicks."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location
from create.app import Context
from create.geometry import Rectangle
from create.drawing import Canvas, Style, Text
from create.drawing.style import _ResolvedStyle
from ._pointer import _Clickable, _Pointer
from create.color.color_scheme import ColorScheme
from ._theme import (
    _ButtonLook,
    _Theme,
    _BUTTON_FILLED,
    _BUTTON_TONAL,
    _BUTTON_OUTLINED,
    _BUTTON_TEXT,
    _replace_look,
)
from ._frame import _Framed, _upright
from ._layout import _UNSIZED
from .text_field import _measure
from ._navigation import _Focus
from .clickable import Clickable
from .widget import Widget
from ._tree_widget import _TreeWidget
from ._kind import _Kind
from ._standalone import (
    _Looked,
    _blank_look_through_library,
    _look_through_library,
    _update_through_library,
)


comptime _BUTTON_PADDING = 24.0
"""The room a button leaves either side of its text, at the size it
prefers."""


struct Button(
    Clickable,
    Copyable,
    Movable,
    Widget,
    _Clickable,
    _Framed,
    _Kind,
    _Looked,
    _TreeWidget,
):
    """A button with a line of text on it, which the mouse clicks.

    Keep it in a field, so it remembers being pressed from one frame to the
    next. Each frame, `update` it and then draw it, and ask it what
    happened:

    ```mojo
    # In `create`, building the `play` field:
    var play = Button("Play", Rectangle((0, 0), 160, 48))

    # In `update`:
    self.play.update(context, canvas)
    canvas.draw(self.play)
    if self.play.just_released():
        self.start()
    ```

    `just_released()` is the click: the button let go over it, after being
    pressed on it. `just_pressed()` is the press, `is_pressed()` whether it is held,
    and `is_hovered()` whether the pointer is over it.

    It is filled in the colours' `primary` unless its `style` says
    otherwise, and its style changes only what it sets:
    `Style(corner_radius=0)` squares its corners. Four ready-made styles
    give it a weight, from the main action to the quietest: `Button.FILLED`
    (the look it has unless styled), `Button.TONAL`, `Button.OUTLINED` and
    `Button.TEXT`. Each names its colours by `ColorRole`, so it follows the
    colours it is drawn in, and `with` changes one:
    `Button.OUTLINED.with(corner_radius=0)`. It
    steps lighter or darker while hovered and pressed, and fades while not
    `enabled`, when it reacts to nothing.
    """

    comptime _KIND = 0
    """Its kind's number (see `_Kind`)."""

    comptime FILLED = _BUTTON_FILLED
    """Filled in `primary`, with its text in `on_primary`: for the main
    action. A button looks like this unless styled."""
    comptime TONAL = _BUTTON_TONAL
    """Filled in `primary_container`, a paler tint of `primary`: for a
    secondary action."""
    comptime OUTLINED = _BUTTON_OUTLINED
    """Outlined, unfilled, with its text in `primary`: for a less important
    action."""
    comptime TEXT = _BUTTON_TEXT
    """Only its text, in `primary`: for the quietest actions, such as a
    list of choices."""

    var text: String
    """The text on it."""
    var rect: Rectangle
    """Where it is, and how big. A turned `rect` turns the button, its text
    included."""
    var style: Style
    """Its own style, over its default look."""
    var enabled: Bool
    """Whether it reacts to the mouse. A disabled button is faded."""
    var _pointer: _Pointer
    comptime _Look = _ButtonLook
    var _look: ArcPointer[Self._Look]

    def __init__(
        out self,
        text: String,
        rect: Rectangle = _UNSIZED,
        *,
        style: Style = Style(),
        enabled: Bool = True,
    ):
        self.text = text
        self.rect = rect
        self.style = style
        self.enabled = enabled
        self._pointer = _Pointer()
        self._look = _blank_look_through_library[Self]()
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(_ButtonLook(None, None, _ResolvedStyle(), 0.0))

    def _settle_look(mut self):
        self._look = ArcPointer(
            _Theme.default().button(
                self.style,
                self.rect.height,
                hovered=False,
                pressed=False,
                disabled=not self.enabled,
            )
        )

    @always_inline
    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        """Read what the mouse did to it this frame, and work out its look:
        call it before drawing it.

        It is drawn in the canvas's colours,
        `canvas.color_scheme()`."""
        _update_through_library(self, context, canvas, call_location())

    def _update(
        mut self,
        mut context: Context,
        mut canvas: Canvas,
        theme: _Theme,
        *,
        free: Bool,
        focus: _Focus = _Focus.standalone(),
        disabled: Bool = False,
        at: SourceLocation,
    ) raises:
        """`update` in `theme`, as a `UI` updates it; `free` is false when
        another widget is over it at the pointer, and `focus` is what the
        `UI`'s focus means for it, and `disabled` disables it as part of a
        disabled part of the `UI`, whatever its own `enabled`."""
        var enabled = self.enabled and not disabled
        self._pointer.update_over(
            self.rect,
            self._hit_shape(),
            context,
            canvas,
            free=free,
            enabled=enabled,
            activated=focus.activated,
        )
        _replace_look(
            self._look,
            theme.button(
                self.style,
                self.rect.height,
                hovered=self._pointer.hovered,
                pressed=self._pointer.looks_pressed(),
                disabled=not enabled,
            ),
        )

    def _place(mut self, rect: Rectangle):
        self.rect = rect

    def _measure(
        self, mut canvas: Canvas, theme: _Theme
    ) raises -> Tuple[Float64, Float64]:
        """The size it prefers in `theme`: its text with room either side,
        `control_height` tall."""
        var look = theme.button(
            self.style,
            theme.control_height,
            hovered=False,
            pressed=False,
            disabled=False,
        )
        var width = _measure(canvas, self.text, look.text)
        return (width + 2 * _BUTTON_PADDING, theme.control_height)

    def _pointer_state(self) -> _Pointer:
        return self._pointer

    def _hit_shape(self) -> Rectangle:
        """The shape the pointer hits it in: its rect, rounded as it was
        last drawn, so a rounded corner's empty space misses it."""
        return self._ring()

    def _ring(self) -> Rectangle:
        """The shape its focus ring goes round."""
        var shape = _upright(self.rect)
        shape.corner_radius = self._look[].corner_radius
        return shape^

    def _frame(self) -> Rectangle:
        return self.rect

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        var shape = rect.copy()
        shape.corner_radius = self._look[].corner_radius
        if self._look[].body:
            with canvas._with_style(self._look[].body.value()):
                canvas.draw(shape)
        if self._look[].layer:
            with canvas._with_style(self._look[].layer.value()):
                canvas.draw(shape)
        with canvas._with_style(self._look[].text):
            canvas.draw(Text(self.text, shape.position))
