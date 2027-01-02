"""`Checkbox`: a box the mouse ticks and unticks, with text beside it."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location
from create.app import App
from create.geometry import Align, Circle, Line, Rectangle
from create.math import Point, Vector
from create.drawing.style import _ResolvedStyle
from create.drawing import Canvas, Style, Text
from ._frame import _Framed, _upright
from ._pointer import _Clickable, _Pointer
from create.color.color_scheme import ColorScheme
from ._theme import _CheckboxLook, _Theme, _replace_look
from ._layout import _UNSIZED
from ._text_size import _measure
from ._navigation import _Focus
from .clickable import Clickable
from .widget import Widget
from ._tree_widget import _Changing, _TreeWidget
from ._kind import _Kind
from ._standalone import (
    _blank_look_through_library,
    _look_through_library,
    _Looked,
    _update_through_library,
)


comptime _BOX_SIZE = 18.0
"""How wide and tall a checkbox's box is."""

comptime _HALO_RADIUS = 20.0
"""How far the halo behind a hovered checkbox's box reaches: as far as a
choice group's option's."""

comptime _TEXT_GAP = 12.0
"""The gap between a checkbox's box and its text."""


struct Checkbox(
    Clickable,
    Copyable,
    Movable,
    Widget,
    _Changing,
    _Clickable,
    _Framed,
    _Kind,
    _Looked,
    _TreeWidget,
):
    """A box against the left edge of a rectangle, ticked while `checked`,
    with text beside it. A click anywhere in the rectangle ticks or unticks
    it.

    ```mojo
    # In `__init__`, building the `music` field:
    var music = Checkbox("Music", Rectangle((0, 0), 200, 32), checked=True)

    # In `update`:
    self.music.update(app, canvas)
    canvas.draw(self.music)
    if self.music.just_changed():
        self.audio.set_volume(1.0 if self.music.checked else 0.0)
    ```

    Each part is a shape drawn in a style of its own: `box` is the empty
    box, an outline unless its style fills it; `checked_box` is the ticked
    box, filled, taking what it leaves unset from `box`; `tick` is the lines
    of the tick, so its stroke is their colour and width; and `text_style`
    is the text's.
    """

    comptime _KIND = 1
    """Its kind's number (see `_Kind`)."""

    var text: String
    """The text beside the box."""
    var rect: Rectangle
    """Where it is: the box against its left edge, and the area a click
    ticks it in. A turned `rect` turns it, its text included."""
    var checked: Bool
    """Whether it is ticked. Set it to tick it from the program."""
    var box: Style
    """The empty box, a rectangle: an outline unless its style fills it."""
    var checked_box: Style
    """The ticked box, filled, taking what it leaves unset from `box`."""
    var tick: Style
    """The tick's two lines: its stroke is their colour and width."""
    var text_style: Style
    """The text beside the box."""
    var enabled: Bool
    """Whether it reacts to the mouse. A disabled checkbox is faded."""
    var _pointer: _Pointer
    var _changed: Bool
    comptime _Look = _CheckboxLook
    var _look: ArcPointer[Self._Look]

    def __init__(
        out self,
        text: String,
        rect: Rectangle = _UNSIZED,
        *,
        checked: Bool = False,
        box: Style = Style(),
        checked_box: Style = Style(),
        tick: Style = Style(),
        text_style: Style = Style(),
        enabled: Bool = True,
    ):
        self.text = text
        self.rect = rect
        self.checked = checked
        self.box = box
        self.checked_box = checked_box
        self.tick = tick
        self.text_style = text_style
        self.enabled = enabled
        self._pointer = _Pointer()
        self._changed = False
        self._look = _blank_look_through_library[Self]()
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(
            _CheckboxLook(
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
            )
        )

    def _settle_look(mut self):
        self._look = ArcPointer(
            _Theme.default().checkbox(
                self.box,
                self.checked_box,
                self.tick,
                self.text_style,
                checked=self.checked,
                hovered=False,
                pressed=False,
                disabled=not self.enabled,
            )
        )

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Read what the mouse did to it this frame, ticking or unticking it
        on a click, and work out its look: call it before drawing it.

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
        """`update` in `theme`, as a `UI` updates it; `free` is false when
        another widget is over it at the pointer, and `focus` is what the
        `UI`'s focus means for it, and `disabled` disables it as part of a
        disabled part of the `UI`, whatever its own `enabled`."""
        var enabled = self.enabled and not disabled
        self._pointer.update_over(
            self.rect,
            _upright(self.rect),
            app,
            canvas,
            free=free,
            enabled=enabled,
            activated=focus.activated,
        )
        self._changed = self._pointer.clicked()
        if self._changed:
            self.checked = not self.checked
        _replace_look(
            self._look,
            theme.checkbox(
                self.box,
                self.checked_box,
                self.tick,
                self.text_style,
                checked=self.checked,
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
        """The size it prefers in `theme`: its box, the gap, and its text,
        `control_height` tall."""
        var look = theme.checkbox(
            self.box,
            self.checked_box,
            self.tick,
            self.text_style,
            checked=self.checked,
            hovered=False,
            pressed=False,
            disabled=False,
        )
        var width = _measure(canvas, self.text, look.text)
        return (_BOX_SIZE + _TEXT_GAP + width, theme.control_height)

    def _ring(self) -> Rectangle:
        """The shape its focus ring goes round: its box."""
        return _checkbox_box(
            _upright(self.rect), self._look[].box.corner_radius
        )

    def just_changed(self) -> Bool:
        """Whether its last `update` ticked or unticked it."""
        return self._changed

    def _pointer_state(self) -> _Pointer:
        return self._pointer

    def _frame(self) -> Rectangle:
        return self.rect

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        var box = _checkbox_box(rect, self._look[].box.corner_radius)
        if self._look[].halo.fill_color.alpha > 0:
            with canvas._with_style(self._look[].halo):
                canvas.draw(Circle(box.position, _HALO_RADIUS))
        with canvas._with_style(self._look[].box):
            canvas.draw(box)
        if self.checked:
            var lines = _tick_lines(box.position)
            with canvas._with_style(self._look[].tick):
                canvas.draw(lines[0])
                canvas.draw(lines[1])
        with canvas._with_style(self._look[].text):
            canvas.draw(Text(self.text, _checkbox_text_at(rect)))


def _checkbox_box(rect: Rectangle, corner_radius: Float64) -> Rectangle:
    """A checkbox's box: against the left edge of `rect`, centred on it
    from top to bottom."""
    var left = rect.position.x - rect.width / 2
    return Rectangle(
        Point(left + _BOX_SIZE / 2, rect.position.y),
        _BOX_SIZE,
        _BOX_SIZE,
        corner_radius=corner_radius,
    )


def _tick_lines(centre: Point) -> Tuple[Line, Line]:
    """The two strokes of a tick in a box centred on `centre`."""
    var corner = centre + Vector(-1.5, -4.0)
    return (
        Line(centre + Vector(-5.0, 0.5), corner),
        Line(corner, centre + Vector(5.0, 5.0)),
    )


def _checkbox_text_at(rect: Rectangle) -> Point:
    """Where a checkbox's text starts, aligned left: a gap after its box."""
    var left = rect.position.x - rect.width / 2
    return Point(left + _BOX_SIZE + _TEXT_GAP, rect.position.y)
