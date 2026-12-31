"""`NumberField`: a number, typed or stepped with − and + buttons, kept
within a range."""

from std.math import isfinite
from std.reflection import SourceLocation, call_location
from create.app import App, Cursor
from create.geometry import Rectangle
from create.input import Action
from create.math import Number, OptionalNumber, Point
from create.drawing import Canvas, Style
from .button import Button
from create.color.color_scheme import ColorScheme
from ._frame import _turned, _upright
from ._theme import _Theme, _Styles
from ._layout import _UNSIZED
from ._navigation import _Focus, _keys
from .text_field import TextField
from ._pointer import _Clickable, _Pointer
from .clickable import Clickable
from .widget import Widget
from ._tree_widget import _Changing, _TreeWidget
from ._kind import _Kind
from ._standalone import _draw_through_library, _update_through_library


comptime _FIELD_WIDTH = 120.0
"""How wide a number field's text prefers to be, without its buttons."""

comptime _BUTTON_GAP = 8.0
"""The gap between a number field's text and its buttons, and between
the buttons."""


struct NumberField(
    Clickable,
    Copyable,
    Movable,
    Widget,
    _Changing,
    _Clickable,
    _Kind,
    _TreeWidget,
):
    """A number between `minimum` and `maximum`, typed into a field or
    stepped with the − and + buttons beside it, such as a count of players
    or a volume in whole percent.

    ```mojo
    # In `__init__`, building the `players` field:
    var players = NumberField(2, 1, 8, Rectangle((0, 0), 220, 40))

    # In `update`:
    self.players.update(app, canvas)
    canvas.draw(self.players)
    if self.players.just_changed():
        self.seats = Int(self.players.value)
    ```

    Typing works as in a `TextField`. What was typed becomes the value on
    Enter, or when the field loses focus: kept within the range and rounded
    to `decimals` places. Text that isn't a number puts the value back as
    it was, and a field nothing was typed into keeps the value, one the
    program set meanwhile included. The − and + buttons step the value by
    `step`, from the number typed so far, and so do the up and down arrows
    while the field has focus, and a gamepad's push left or right in a `UI`.
    `is_hovered()`, `just_pressed()`, `is_pressed()`, and `just_clicked()`
    answer for the field and both buttons together.

    Its parts: `container` and `text_style` are the field's, as a text
    field's are, and `buttons` is the style of both buttons, as a button's
    `style` is.
    """

    comptime _KIND = 9
    """Its kind's number (see `_Kind`)."""

    var value: Float64
    """The number. Set it to change it from the program; the field shows it
    while it doesn't have focus."""
    var minimum: Float64
    """The smallest value it takes."""
    var maximum: Float64
    """The largest value it takes."""
    var rect: Rectangle
    """Where it is: the field, then the − and + buttons at its right end. A
    turned `rect` turns all three, their text included."""
    var step: Float64
    """How far the buttons, the arrows, and a gamepad step the value."""
    var decimals: Int
    """How many places after the point the value is rounded to and shown
    with: whole numbers at 0."""
    var container: Style
    """Its field, as a text field's `container` is."""
    var text_style: Style
    """Its field's text, as a text field's `text_style` is."""
    var buttons: Style
    """The style of both its buttons, as a button's `style` is."""
    var enabled: Bool
    """Whether it reacts to the mouse and keyboard. A disabled field is
    faded."""
    var _field: TextField
    var _minus: Button
    var _plus: Button
    var _was_focused: Bool
    var _changed: Bool

    def __init__(
        out self,
        value: Number,
        minimum: Number,
        maximum: Number,
        rect: Rectangle = _UNSIZED,
        *,
        step: OptionalNumber = None,
        decimals: Int = 0,
        container: Style = Style(),
        text_style: Style = Style(),
        buttons: Style = Style(),
        enabled: Bool = True,
    ):
        self.minimum = min(Float64(minimum), Float64(maximum))
        self.maximum = max(Float64(minimum), Float64(maximum))
        self.decimals = max(decimals, 0)
        self.value = _kept(
            Float64(value), self.minimum, self.maximum, self.decimals
        )
        self.rect = rect
        self.step = step.or_else(1)
        self.container = container
        self.text_style = text_style
        self.buttons = buttons
        self.enabled = enabled
        self._field = TextField(_shown(self.value, self.decimals))
        # a letter or digit bound to step it isn't typed as well
        self._field._buffer.steps = True
        self._minus = Button("−", style=Button.TONAL)
        self._plus = Button("+", style=Button.TONAL)
        self._was_focused = False
        self._changed = False

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Read what the mouse and keyboard did to it this frame, and work
        out its look: call it before drawing it.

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
        var before = self.value
        self._place_parts()
        # its own styles, over the `UI`'s for number fields; the text
        # field's and buttons' kinds then sit beneath those
        ref kind = theme.styles[]
        self._field.container = self.container.over(
            kind[_Styles.NUMBER_FIELD_CONTAINER]
        )
        self._field.text_style = self.text_style.over(
            kind[_Styles.NUMBER_FIELD_TEXT_STYLE]
        )
        self._minus.style = self.buttons.over(
            kind[_Styles.NUMBER_FIELD_BUTTONS]
        ).over(Button.TONAL)
        self._plus.style = self._minus.style
        self._field._update(
            app,
            canvas,
            theme,
            free=free,
            focus=focus,
            disabled=not enabled,
            at=at,
        )
        var standalone = _Focus.standalone()
        self._minus._update(
            app,
            canvas,
            theme,
            free=free,
            focus=standalone,
            disabled=not enabled,
            at=at,
        )
        self._plus._update(
            app,
            canvas,
            theme,
            free=free,
            focus=standalone,
            disabled=not enabled,
            at=at,
        )
        var focused = self._field.is_focused()
        # each key that steps it counts from what was typed before it, and
        # what was typed after it goes in after the new number
        var stepped = False
        while self._field._step:
            var step = self._field._step.value()
            self._step_by(step.by)
            self._field._type(app, step.events_from)
            stepped = True
        # what was typed counts on Enter, or as focus leaves
        if self._field.just_submitted() or (self._was_focused and not focused):
            self._take_typed()
        self._was_focused = focused
        if enabled:
            var by = 0
            if self._minus.just_clicked():
                by = -1
            elif self._plus.just_clicked():
                by = 1
            elif focus.push.x != 0:
                by = 1 if focus.push.x > 0 else -1
            elif focused and not focus.arrived and not stepped:
                # a mouse button bound to step it, which isn't among the keys
                if _keys(app, Action.UI_UP).typed:
                    by = 1
                elif _keys(app, Action.UI_DOWN).typed:
                    by = -1
            if by != 0:
                self._step_by(by)
                stepped = True
        # the field shows the value, unless it is being typed into
        if not focused:
            var shown = _shown(self.value, self.decimals)
            if self._field.text() != shown:
                self._show_value()
        if stepped:
            self._field._follow_caret(app, canvas)  # its text changed since
        self._changed = self.value != before

    def _step_by(mut self, by: Int):
        """Step the value `by` steps, counting from what was typed so far."""
        self._take_typed()
        self.value = _kept(
            self.value + Float64(by) * self.step,
            self.minimum,
            self.maximum,
            self.decimals,
        )
        self._show_value()

    def _take_typed(mut self):
        """Make what was typed the value, kept within the range and rounded;
        text that isn't a finite number puts the value back. A field nothing
        was typed into leaves the value alone, since the program may have set
        it since it was shown."""
        if self._field._buffer.edited:
            try:
                var typed = atof(self._field.text().strip())
                if isfinite(typed):  # "nan" and "inf" parse too
                    self.value = _kept(
                        typed, self.minimum, self.maximum, self.decimals
                    )
            except:
                pass
        self._show_value()

    def _show_value(mut self):
        """Put the value in the field, with the caret after it, so typing
        carries on from its end."""
        self._field.set_text(_shown(self.value, self.decimals))
        self._field.move_to_end()

    def _place_parts(mut self):
        """Place the field and its two buttons in `rect`."""
        var parts = self._parts()
        self._field.rect = _turned(self.rect, parts[0])
        self._minus.rect = _turned(self.rect, parts[1])
        self._plus.rect = _turned(self.rect, parts[2])

    def _parts(self) -> Tuple[Rectangle, Rectangle, Rectangle]:
        """Where its field, minus button, and plus button go in `rect`: the
        buttons square, at its right end, in the frame where `rect` is
        upright."""
        var rect = _upright(self.rect)
        var side = rect.height
        var y = rect.position.y
        var right = rect.right()
        var plus = Rectangle(Point(right - side / 2, y), side, side)
        var minus = Rectangle(
            Point(right - side - _BUTTON_GAP - side / 2, y), side, side
        )
        var width = max(rect.width - 2 * (side + _BUTTON_GAP), 0.0)
        var field = Rectangle(Point(rect.left() + width / 2, y), width, side)
        return (field^, minus^, plus^)

    def _hit_shapes(self) -> List[Rectangle]:
        """The shapes the pointer hits it in: its field and its two buttons
        where `rect` places them, in the frame where `rect` is upright, each
        rounded as it was last drawn, so the gaps between them miss it."""
        var parts = self._parts()
        var field = parts[0].copy()
        field.corner_radius = self._field._hit_shape().corner_radius
        var minus = parts[1].copy()
        minus.corner_radius = self._minus._hit_shape().corner_radius
        var plus = parts[2].copy()
        plus.corner_radius = self._plus._hit_shape().corner_radius
        return [field^, minus^, plus^]

    def _place(mut self, rect: Rectangle):
        self.rect = rect

    def _measure(
        self, mut canvas: Canvas, theme: _Theme
    ) raises -> Tuple[Float64, Float64]:
        """The size it prefers in `theme`: `_FIELD_WIDTH` for the field and
        room for two square buttons, `control_height` tall."""
        var side = theme.control_height
        return (_FIELD_WIDTH + 2 * (side + _BUTTON_GAP), side)

    def is_focused(self) -> Bool:
        """Whether it has focus, so typing goes into it."""
        return self._field.is_focused()

    def just_changed(self) -> Bool:
        """Whether its last `update` changed `value`, by typing, a button,
        an arrow, or a gamepad."""
        return self._changed

    def _cursor(self) -> Optional[Cursor]:
        """The cursor it asks for in a `UI`: the I-beam over its field and
        the hand over its buttons, while hovered or held; nothing
        otherwise."""
        if self._field.is_hovered() or self._field.is_pressed():
            return Cursor.TEXT
        if (
            self._minus.is_hovered()
            or self._minus.is_pressed()
            or self._plus.is_hovered()
            or self._plus.is_pressed()
        ):
            return Cursor.HAND
        return None

    def _pointer_state(self) -> _Pointer:
        """Its field's and buttons' together: over, pressed, held, or
        clicked when any of them is."""
        var field = self._field._pointer
        var minus = self._minus._pointer
        var plus = self._plus._pointer
        var state = _Pointer()
        state.hovered = field.hovered or minus.hovered or plus.hovered
        state.just_pressed = (
            field.just_pressed or minus.just_pressed or plus.just_pressed
        )
        state.held = field.held or minus.held or plus.held
        state.just_released = (
            field.clicked() or minus.clicked() or plus.clicked()
        )
        return state

    @always_inline
    def draw(self, mut canvas: Canvas):
        _draw_through_library(self, canvas)

    def _draw_here(self, mut canvas: Canvas):
        """Draw its field and buttons: `draw`, in the library."""
        self._field._draw_framed(canvas)
        self._minus._draw_framed(canvas)
        self._plus._draw_framed(canvas)


def _kept(
    value: Float64, minimum: Float64, maximum: Float64, decimals: Int
) -> Float64:
    """`value` rounded to `decimals` places and kept between `minimum` and
    `maximum`."""
    var scale = 10.0**decimals
    var rounded = round(value * scale) / scale
    return min(max(rounded, minimum), maximum)


def _shown(value: Float64, decimals: Int) -> String:
    """`value` written with `decimals` places after the point, none at 0:
    `3`, `2.50`, `-0.5`."""
    var scale = 10.0**decimals
    var units = Int(round(abs(value) * scale))
    var sign = "-" if value < 0 and units != 0 else ""
    var places = 1
    for _ in range(decimals):
        places *= 10
    var whole = units // places
    if decimals == 0:
        return sign + String(whole)
    var fraction = String(units % places).ascii_rjust(decimals, "0")
    return sign + String(whole) + "." + fraction
