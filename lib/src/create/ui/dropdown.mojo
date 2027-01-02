"""`Dropdown`: a field showing the chosen option, which opens a list of
the options over everything else."""

from create.input import Mouse
from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location
from create.app import App
from create.geometry import Line, Rectangle
from std.math import clamp
from create.math import Point, Vector
from create.drawing.style import _ResolvedStyle
from create.drawing import Canvas, Style, Text
from ._frame import (
    _frame_transform,
    _sticks_out,
    _to_frame,
    _turned,
    _upright,
    _visible,
)
from ._pointer import _Clickable, _Pointer
from create.color.color_scheme import ColorScheme
from ._theme import _DropdownLook, _Theme, _replace_look
from ._layout import _UNSIZED
from .slider import _CONTROL_WIDTH
from ._text_size import _measure
from ._navigation import _Focus, _arrow_axis, _step_along
from .clickable import Clickable
from .widget import Widget
from ._tree_widget import _Changing, _TreeWidget
from ._kind import _Kind
from ._control_label import (
    _below_label,
    _draw_label,
    _label_height,
    _with_label,
)
from ._standalone import (
    _draw_through_library,
    _blank_look_through_library,
    _look_through_library,
    _Looked,
    _update_through_library,
)


comptime _TEXT_INSET = 12.0
"""The gap between the field's or an item's left edge and its text."""

comptime _CHEVRON_ROOM = 36.0
"""The room at the field's right end for the chevron."""

comptime _LIST_GAP = 4.0
"""The gap between the field and its open list, and round the items
inside the list."""


struct Dropdown(
    Clickable,
    Copyable,
    Movable,
    Widget,
    _Changing,
    _Clickable,
    _Kind,
    _Looked,
    _TreeWidget,
):
    """A field showing the chosen one of its options, which opens a list of
    them all when clicked, drawn over everything else. Use it to choose one
    of many options, such as a screen resolution, where a `ChoiceGroup`
    would take too much room.

    ```mojo
    # In `__init__`, building the `resolution` field:
    var resolution = Dropdown(
        ["1280 × 720", "1920 × 1080", "2560 × 1440"],
        Rectangle((0, 0), 220, 40),
    )

    # In `update`: drawn last, so its list is drawn over the rest.
    self.resolution.update(app, canvas)
    canvas.draw(self.resolution)
    if self.resolution.just_changed():
        self.apply(self.resolution.selected)
    ```

    A click on the field opens the list; a click on an item chooses it and
    closes the list, and a click anywhere else closes it without choosing.
    The list opens below the field, or above it where that leaves more
    room, and shows at most `max_items` at once: the mouse wheel scrolls
    the rest into view. While the list is open, it counts as part of the
    dropdown: `is_hovered()`, `just_pressed()`, `is_pressed()`, and `just_clicked()` answer
    for the field and the list together.

    In a `UI`, it works without a mouse too. While it has focus, Enter,
    Space, or a gamepad's south button opens its list; then the up and down
    arrows or the gamepad's push move the mark, Enter, Space, or the south
    button choose the marked item, and Escape or the east button close the
    list without choosing, keeping focus on it. Tab closes it and moves
    on.

    In a `UI`, its list is drawn after every other widget and outside any
    scroll area's window, and while it is open, a click anywhere reaches
    only the dropdown. On its own, draw it after everything else, and keep
    a click that closes it from reaching what is beneath.

    Each part is a shape drawn in a style of its own: `container`
    is the field, a rectangle, and `text_style` the chosen option's text in
    it; `list` is the open list, a rectangle, and `item_style` each item's
    text, the chosen one in the accent colour. A `label` is drawn above the
    field, at the top of `rect`, and a `UI` gives it the room that takes.
    """

    comptime _KIND = 10
    """Its kind's number (see `_Kind`)."""

    var options: List[String]
    """The options' text, in the order they are listed."""
    var rect: Rectangle
    """Where its field is, beneath its label if it has one. A turned `rect` turns the field, and the list
    opens below it in its own frame, turned with it."""
    var selected: Int
    """Which option is chosen, counted from 0. Set it to choose one from
    the program; outside the options, the field is empty."""
    var max_items: Int
    """The most items the open list shows at once."""
    var container: Style
    """The field, a rectangle."""
    var text_style: Style
    """The chosen option's text, in the field."""
    var list: Style
    """The open list, a rectangle."""
    var item_style: Style
    """Each item's text, the chosen one in the accent colour."""
    var label: String
    """Text drawn above it, at the top of `rect`: none when empty."""
    var label_style: Style
    """Its label's text, over what `ui.set_style(label=)` sets."""
    var enabled: Bool
    """Whether it reacts to the mouse. A disabled dropdown is faded and
    closed."""
    var _pointer: _Pointer
    """What the mouse did to the field and, while open, its list."""
    var _open: Bool
    var _pressed_item: Int
    var _hovered_item: Int
    var _highlight: Int
    """The item the open list marks: the one under the pointer, or the one
    the arrows or a gamepad moved to; Enter, Space, and the south button
    choose it."""
    var _scroll: Float64
    """How far down the items the open list shows."""
    var _list_rect: Rectangle
    """Where the open list is, as last worked out."""
    var _changed: Bool
    comptime _Look = _DropdownLook
    var _look: ArcPointer[Self._Look]
    var _label_room: Float64
    """The room its label takes at the top of `rect`, as last updated."""

    def __init__(
        out self,
        var options: List[String],
        rect: Rectangle = _UNSIZED,
        *,
        selected: Int = 0,
        max_items: Int = 6,
        container: Style = Style(),
        text_style: Style = Style(),
        list: Style = Style(),
        item_style: Style = Style(),
        label: String = "",
        label_style: Style = Style(),
        enabled: Bool = True,
    ):
        self.options = options^
        self.rect = rect
        self.selected = selected
        self.max_items = max(max_items, 1)
        self.container = container
        self.text_style = text_style
        self.list = list
        self.item_style = item_style
        self.label = label
        self.label_style = label_style
        self.enabled = enabled
        self._label_room = 0
        self._pointer = _Pointer()
        self._open = False
        self._pressed_item = -1
        self._hovered_item = -1
        self._highlight = -1
        self._scroll = 0
        self._list_rect = _UNSIZED
        self._changed = False
        self._look = _blank_look_through_library[Self]()
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(
            _DropdownLook(
                _ResolvedStyle(),
                _ResolvedStyle(),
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
            _Theme.default().dropdown(
                self.container,
                self.text_style,
                self.list,
                self.item_style,
                self.label_style,
                hovered=False,
                pressed=False,
                disabled=not self.enabled,
            )
        )

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Read what the mouse did to it this frame, opening, choosing, and
        closing, and work out its look: call it before drawing it.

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
        var before = self.selected
        self._label_room = _label_height(
            canvas,
            self.label,
            theme.label(self.label_style, None, disabled=False),
        )
        var pointer = canvas.to_local(app.input.mouse_position)
        if not enabled:
            self._open = False
        if self._open:
            self._list_rect = self._place_list(canvas, theme)
            # no further than the options go, which the program may change
            self._scroll_by(0)
        var in_field = self._ring().contains(_to_frame(self.rect, pointer))
        var in_list = self._open and self._list_rect.contains(pointer)
        self._pointer.update(
            app.input,
            in_field or in_list,
            free=free,
            enabled=enabled,
            activated=focus.activated,
        )
        var was_hovered = self._hovered_item
        self._hovered_item = -1
        if in_list and self._pointer.hovered:
            self._hovered_item = self._item_at(
                _to_frame(self._list_rect, pointer)
            )
        if self._hovered_item >= 0 and self._hovered_item != was_hovered:
            self._highlight = self._hovered_item  # the mouse marks it
        # in a tree, focus moving away, such as by Tab, closes it
        if self._open and focus.in_tree and not focus.focused:
            self._open = False
        if enabled and self._open:
            if app.input.just_pressed(Mouse.LEFT):
                self._pressed_item = self._hovered_item
            if self._pointer.just_released:
                if in_list and self._hovered_item == self._pressed_item:
                    if self._hovered_item >= 0:
                        self.selected = self._hovered_item
                        self._open = False
                elif in_field:
                    self._open = False  # a click on the field closes it
            elif (
                app.input.just_pressed(Mouse.LEFT)
                and not in_field
                and not in_list
            ):
                self._open = False  # a click anywhere else closes it
            if self._open and in_list and app.input.mouse_wheel.y != 0:
                self._scroll_by(-app.input.mouse_wheel.y * self._item_height())
            if self._open:
                self._keys_while_open(app, focus)
        elif enabled and (
            (self._pointer.just_released and in_field) or focus.activated
        ):
            self._open_list(canvas, theme)
        self._changed = self.selected != before
        _replace_look(
            self._look,
            theme.dropdown(
                self.container,
                self.text_style,
                self.list,
                self.item_style,
                self.label_style,
                hovered=self._pointer.hovered and in_field,
                pressed=self._pointer.looks_pressed() and in_field,
                disabled=not enabled,
            ),
        )

    def _keys_while_open(mut self, app: App, focus: _Focus):
        """Move the mark with the arrows or a gamepad's push, choose the
        marked item with Enter, Space, or the south button, and close the
        list without choosing on Escape or the east button."""
        if focus.back:
            self._open = False
            return
        if focus.activated:
            if self._highlight >= 0 and self._highlight < len(self.options):
                self.selected = self._highlight
            self._open = False
            return
        # down marks the item below, up the one above, turned with its rect
        var by = _step_along(_arrow_axis(self.rect, Vector.DOWN), app, focus)
        if by != 0 and self.options:
            var last = len(self.options) - 1
            if self._highlight < 0:
                self._highlight = 0 if by > 0 else last
            else:
                self._highlight = min(max(self._highlight + by, 0), last)
            self._show_item(self._highlight)

    def _open_list(mut self, mut canvas: Canvas, theme: _Theme):
        """Open the list, scrolled to show the chosen item, which it marks."""
        self._open = True
        self._highlight = self.selected
        self._pressed_item = -1
        self._list_rect = self._place_list(canvas, theme)
        self._scroll = 0
        if self.selected >= 0 and self.selected < len(self.options):
            self._show_item(self.selected)

    def _item_height(self) -> Float64:
        """How tall each item in the list is: as tall as the field."""
        return self._control().height

    def _shown_items(self) -> Int:
        """How many items the open list shows at once."""
        return min(len(self.options), self.max_items)

    def _room(self) -> Float64:
        """How far the open list can scroll."""
        return max(
            Float64(len(self.options) - self._shown_items())
            * self._item_height(),
            0.0,
        )

    def _scroll_by(mut self, amount: Float64):
        """Scroll the open list down by `amount`, as far as its items go."""
        self._scroll = clamp(self._scroll + amount, 0.0, self._room())

    def _show_item(mut self, item: Int):
        """Scroll the open list by the least that shows `item`."""
        var height = self._item_height()
        var top = Float64(item) * height
        var shown = Float64(self._shown_items()) * height
        if top < self._scroll:
            self._scroll = top
        elif top + height > self._scroll + shown:
            self._scroll = top + height - shown
        self._scroll = clamp(self._scroll, 0.0, self._room())

    def _place_list(self, mut canvas: Canvas, theme: _Theme) -> Rectangle:
        """Where the open list goes: below the field in the field's own
        frame, turned with it, or above it when that sticks out of the
        canvas less; as wide as the field."""
        var field = self._control()
        var height = (
            Float64(self._shown_items()) * self._item_height() + 2 * _LIST_GAP
        )
        var below = _turned(
            self.rect,
            Rectangle(
                Point(
                    field.position.x, field.bottom() - _LIST_GAP - height / 2
                ),
                field.width,
                height,
                corner_radius=self._look[].list.corner_radius,
            ),
        )
        var above = _turned(
            self.rect,
            Rectangle(
                Point(field.position.x, field.top() + _LIST_GAP + height / 2),
                field.width,
                height,
                corner_radius=self._look[].list.corner_radius,
            ),
        )
        var visible = _visible(canvas)
        var below_out = _sticks_out(below, visible)
        if below_out > 0 and _sticks_out(above, visible) < below_out:
            return above^
        return below^

    def _items_area(self) -> Rectangle:
        """The part of the open list its items are drawn in, in the frame
        where the list is upright."""
        return _upright(self._list_rect).inset(_LIST_GAP)

    def _item_at(self, point: Point) -> Int:
        """The item `point`, in the frame where the open list is upright, is
        on, or -1."""
        var area = self._items_area()
        if not area.contains(point):
            return -1
        var i = Int((area.top() - point.y + self._scroll) / self._item_height())
        if i < 0 or i >= len(self.options):
            return -1
        return i

    def _place(mut self, rect: Rectangle):
        self.rect = rect

    def _measure(
        self, mut canvas: Canvas, theme: _Theme
    ) raises -> Tuple[Float64, Float64]:
        """The size it prefers in `theme`: as wide as its widest option with
        room for the chevron, at least `_CONTROL_WIDTH`, and
        `control_height` tall beneath its label."""
        var look = theme.dropdown(
            self.container,
            self.text_style,
            self.list,
            self.item_style,
            self.label_style,
            hovered=False,
            pressed=False,
            disabled=False,
        )
        var widest = 0.0
        for option in self.options:
            widest = max(widest, _measure(canvas, option, look.text))
        return _with_label(
            canvas,
            self.label,
            look.label,
            (
                max(widest + _TEXT_INSET + _CHEVRON_ROOM, _CONTROL_WIDTH),
                theme.control_height,
            ),
        )

    def _control(self) -> Rectangle:
        """Where it is beneath its label, in the frame where its rect is
        upright: the whole rect when it has no label."""
        return _below_label(self.rect, self._label_room)

    def _ring(self) -> Rectangle:
        """The shape its focus ring goes round, and the pointer hits its
        field in: its field, rounded as its field was last drawn."""
        var field = self._control()
        field.corner_radius = self._look[].container.corner_radius
        return field

    def _popup(self) -> Optional[Rectangle]:
        """Where its open list is, or `None` while it is closed."""
        if self._open:
            return self._list_rect
        return None

    def is_open(self) -> Bool:
        """Whether its list is open."""
        return self._open

    def selected_text(self) -> String:
        """The chosen option's text, or an empty string when none is."""
        if self.selected >= 0 and self.selected < len(self.options):
            return self.options[self.selected]
        return ""

    def just_changed(self) -> Bool:
        """Whether its last `update` chose another option."""
        return self._changed

    def _pointer_state(self) -> _Pointer:
        return self._pointer

    @always_inline
    def draw(self, mut canvas: Canvas):
        _draw_through_library(self, canvas)

    def _draw_field(self, mut canvas: Canvas):
        """Draw the label, and the field: its box, the chosen option, and
        the chevron, in its rect's frame."""
        var field = self._control()
        field.corner_radius = self._look[].container.corner_radius
        # a chevron pointing down while closed, up while open
        var tip = Point(field.right() - _CHEVRON_ROOM / 2, field.position.y)
        var lean = 3.0 if self._open else -3.0
        with canvas.transform(_frame_transform(self.rect)):
            _draw_label(
                canvas,
                _upright(self.rect),
                self.label,
                self._label_room,
                self._look[].label,
            )
            with canvas._with_style(self._look[].container):
                canvas.draw(field)
            with canvas._with_style(self._look[].text):
                canvas.draw(
                    Text(
                        self.selected_text(),
                        Point(field.left() + _TEXT_INSET, field.position.y),
                    )
                )
            with canvas._with_style(self._look[].chevron):
                canvas.draw(
                    Line(tip + Vector(-5, -lean), tip + Vector(0, lean))
                )
                canvas.draw(Line(tip + Vector(0, lean), tip + Vector(5, -lean)))

    def _draw_list(self, mut canvas: Canvas):
        """Draw the open list, if it is open: its box, its items and, when
        there are more than fit, a thumb showing where it is scrolled to,
        in the list's own frame."""
        if not self._open:
            return
        with canvas.transform(_frame_transform(self._list_rect)):
            self._draw_list_upright(canvas)

    def _draw_list_upright(self, mut canvas: Canvas):
        """Draw the open list as if it were upright."""
        with canvas._with_style(self._look[].list):
            canvas.draw(_upright(self._list_rect))
        var area = self._items_area()
        var height = self._item_height()
        with canvas.clip(area):
            for i in range(len(self.options)):
                var middle = (
                    area.top() + self._scroll - (Float64(i) + 0.5) * height
                )
                if middle + height / 2 < area.bottom():
                    break
                if middle - height / 2 > area.top():
                    continue
                var row = Rectangle(
                    Point(area.position.x, middle),
                    area.width,
                    height,
                    corner_radius=self._look[].list.corner_radius / 2,
                )
                if i == self._highlight:
                    with canvas._with_style(self._look[].layer):
                        canvas.draw(row)
                with canvas._with_style(
                    self._look[].selected_text if i
                    == self.selected else self._look[].item_text
                ):
                    canvas.draw(
                        Text(
                            self.options[i],
                            Point(area.left() + _TEXT_INSET, middle),
                        )
                    )
        var room = self._room()
        if room > 0:
            # a thumb as long as the share of the items shown, where the
            # list is scrolled to
            var span = area.height
            var length = span * (span / (span + room))
            var top = area.top() - (self._scroll / room) * (span - length)
            var x = area.right() - 3
            with canvas._with_style(self._look[].thumb):
                canvas.draw(Line(Point(x, top), Point(x, top - length)))
