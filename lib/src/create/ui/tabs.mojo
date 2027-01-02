"""`Tabs`: a row of tabs, one selected, for switching between pages."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location
from create.app import App
from create.geometry import Line, Rectangle
from create.math import Point, Vector
from create.drawing.style import _ResolvedStyle
from create.drawing import Canvas, Style, Text
from ._frame import _Framed, _pointer_in, _upright
from ._pointer import _Clickable, _Pointer
from create.color.color_scheme import ColorScheme
from ._theme import _TabsLook, _Theme, _replace_look
from ._layout import _UNSIZED
from .text_field import _measure
from ._navigation import _Focus, _arrow_axis, _step_along
from .clickable import Clickable
from .widget import Widget
from ._tree_widget import _Changing, _TreeWidget
from ._kind import _Kind
from .column_align import ColumnAlign
from .container import Container
from ._standalone import (
    _blank_look_through_library,
    _look_through_library,
    _Looked,
    _update_through_library,
)


comptime _TAB_PADDING = 24.0
"""The room a tab leaves either side of its text."""


struct Tabs(
    Clickable,
    Container,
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
    """A row of tabs, one of them selected, for switching between pages of
    a menu: the selected one's text in the accent colour, with a line
    beneath it.

    In a `UI`, a widget added to the tabs with `page=` is the page of that
    tab, shown beneath them while it is selected:

    ```mojo
    # In `__init__`, building the `ui` field: a page for each tab.
    var tabs = ui.add(Tabs(["General", "Audio"]), column)
    var general = ui.add(Column(), tabs, page=0)
    var audio = ui.add(Column(), tabs, page=1)
    ```

    A click on a tab selects it. In a `UI`, the left and right arrows and
    a gamepad's push move the selection while it has focus. The tabs share
    its width equally, the first at the left.

    Each part is a shape drawn in a style of its own: `tab` is each tab, a
    rectangle with its text, with no fill or outline unless its style
    gives one; `selected_tab` is the selected one, taking what it leaves
    unset from `tab`; `indicator` is the line beneath the selected tab, so
    its stroke is its colour and thickness; and `divider` is a faint line
    beneath them all, which the indicator sits on.
    """

    comptime _KIND = 4
    """Its kind's number (see `_Kind`)."""
    comptime Align = ColumnAlign
    """What the `align` of a page added to it is."""

    var options: List[String]
    """The tabs' text, the first at the left."""
    var rect: Rectangle
    """Where it is: the tabs share its width. A turned `rect` turns it, its
    text included."""
    var selected: Int
    """Which tab is selected, counted from 0 at the left. Set it to select
    one from the program; outside the tabs, none is."""
    var tab: Style
    """Each tab, a rectangle with its text: no fill or outline unless
    given one."""
    var selected_tab: Style
    """The selected tab, taking what it leaves unset from `tab`."""
    var indicator: Style
    """The line beneath the selected tab: its stroke is its colour and
    thickness."""
    var divider: Style
    """The faint line beneath all the tabs, which the indicator sits on."""
    var enabled: Bool
    """Whether it reacts to the mouse. Disabled tabs are faded."""
    var _pointer: _Pointer
    var _pressed_tab: Int
    """The tab the mouse was pressed on, so a click selects only where it
    was both pressed and let go."""
    var _hovered_tab: Int
    """The tab under the pointer, or -1."""
    var _changed: Bool
    comptime _Look = _TabsLook
    var _look: ArcPointer[Self._Look]

    def __init__(
        out self,
        var options: List[String],
        rect: Rectangle = _UNSIZED,
        *,
        selected: Int = 0,
        tab: Style = Style(),
        selected_tab: Style = Style(),
        indicator: Style = Style(),
        divider: Style = Style(),
        enabled: Bool = True,
    ):
        self.options = options^
        self.rect = rect
        self.selected = selected
        self.tab = tab
        self.selected_tab = selected_tab
        self.indicator = indicator
        self.divider = divider
        self.enabled = enabled
        self._pointer = _Pointer()
        self._pressed_tab = -1
        self._hovered_tab = -1
        self._changed = False
        self._look = _blank_look_through_library[Self]()
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(
            _TabsLook(
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
            )
        )

    def _settle_look(mut self):
        self._look = ArcPointer(
            _Theme.default().tabs(
                self.tab,
                self.selected_tab,
                self.indicator,
                self.divider,
                hovered=False,
                pressed=False,
                disabled=not self.enabled,
            )
        )

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Read what the mouse did to it this frame, selecting the tab
        clicked, and work out its look: call it before drawing it.

        It is drawn in the canvas's colours,
        `canvas.color_scheme()`."""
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
        var pointer = _pointer_in(self.rect, app, canvas)
        self._pointer.update(
            app.input,
            self._hits(pointer),
            free=free,
            enabled=enabled,
        )
        var under = -1
        if self._pointer.hovered:
            under = self._tab_at(pointer)
        self._hovered_tab = under
        if self._pointer.just_pressed:
            self._pressed_tab = under
        var before = self.selected
        if (
            self._pointer.just_released
            and under >= 0
            and under == self._pressed_tab
        ):
            self.selected = under
        if enabled and self.options:
            # right selects the tab after, left the one before, turned
            # with its rect
            var by = _step_along(self._axis(), app, focus)
            if by != 0:
                var last = len(self.options) - 1
                if self.selected < 0 or self.selected > last:
                    self.selected = 0 if by > 0 else last
                else:
                    self.selected = min(max(self.selected + by, 0), last)
        self._changed = self.selected != before
        _replace_look(
            self._look,
            theme.tabs(
                self.tab,
                self.selected_tab,
                self.indicator,
                self.divider,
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
        """The size it prefers in `theme`: as many tabs as it has, each as
        wide as the widest tab's text with room either side, and
        `control_height` tall."""
        var look = theme.tabs(
            self.tab,
            self.selected_tab,
            self.indicator,
            self.divider,
            hovered=False,
            pressed=False,
            disabled=False,
        )
        var widest = 0.0
        for option in self.options:
            widest = max(widest, _measure(canvas, option, look.selected_text))
        return (
            (widest + 2 * _TAB_PADDING) * Float64(len(self.options)),
            theme.control_height,
        )

    def _axis(self) -> Vector:
        """The arrow that selects the next tab: right, turned with its
        rect."""
        return _arrow_axis(self.rect, Vector.RIGHT)

    def _hit_shapes(self) -> List[Rectangle]:
        """The shapes the pointer hits it in: each tab, rounded as it is
        drawn, in the frame where its rect is upright."""
        var shapes = List[Rectangle](capacity=len(self.options))
        for i in range(len(self.options)):
            shapes.append(self._tab_rect(i))
        return shapes^

    def _hits(self, point: Point) -> Bool:
        """Whether `point` is on one of its tabs."""
        for shape in self._hit_shapes():
            if shape.contains(point):
                return True
        return False

    def _tab_width(self) -> Float64:
        """How wide each tab is: an equal share of its width."""
        if not self.options:
            return 0.0
        return self.rect.width / Float64(len(self.options))

    def _tab_at(self, point: Point) -> Int:
        """The tab `point`, in the frame where its rect is upright, is on, by
        width, or -1 off them all. The rect's right edge, which counts as
        inside it, is the last tab's."""
        var width = self._tab_width()
        if width <= 0:
            return -1
        var rect = _upright(self.rect)
        if point.x < rect.left() or point.x > rect.right():
            return -1
        return min(Int((point.x - rect.left()) / width), len(self.options) - 1)

    def _tab_rect(self, tab: Int) -> Rectangle:
        """The rectangle of the tab counted `tab` from the left, in the frame
        where its rect is upright."""
        var rect = _upright(self.rect)
        var width = self._tab_width()
        return Rectangle(
            Point(rect.left() + (Float64(tab) + 0.5) * width, rect.position.y),
            width,
            rect.height,
            corner_radius=self._look[].tab.corner_radius,
        )

    def _ring(self) -> Rectangle:
        """The shape its focus ring goes round: the selected tab, or the
        first when none is selected."""
        var tab = 0
        if self.selected >= 0 and self.selected < len(self.options):
            tab = self.selected
        return self._tab_rect(tab)

    def selected_text(self) -> String:
        """The selected tab's text, or an empty string when none is."""
        if self.selected >= 0 and self.selected < len(self.options):
            return self.options[self.selected]
        return ""

    def just_changed(self) -> Bool:
        """Whether its last `update` selected another tab."""
        return self._changed

    def _pointer_state(self) -> _Pointer:
        return self._pointer

    def _frame(self) -> Rectangle:
        return self.rect

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        # the divider along the foot of them all, under the indicator
        ref divider = self._look[].divider
        if divider.stroke_enabled:
            var y = rect.bottom() + divider.stroke_thickness / 2
            with canvas._with_style(divider):
                canvas.draw(Line(Point(rect.left(), y), Point(rect.right(), y)))
        for i in range(len(self.options)):
            var area = self._tab_rect(i)
            var selected = i == self.selected
            with canvas._with_style(
                self._look[].selected_tab if selected else self._look[].tab
            ):
                canvas.draw(area)
            if i == self._hovered_tab:
                # a layer over the tab under the pointer
                with canvas._with_style(self._look[].layer):
                    canvas.draw(area)
            with canvas._with_style(
                self._look[].selected_text if selected else self._look[].text
            ):
                canvas.draw(Text(self.options[i], area.position))
            if selected:
                # the indicator along the tab's foot, inside it
                var inset = self._look[].indicator.stroke_thickness / 2
                var y = area.bottom() + inset
                with canvas._with_style(self._look[].indicator):
                    canvas.draw(
                        Line(
                            Point(area.left(), y),
                            Point(area.right(), y),
                        )
                    )
