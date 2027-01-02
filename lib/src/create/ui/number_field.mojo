"""`NumberField`: a number, typed or stepped with − and + buttons, kept
within a range."""

from std.math import isfinite, isnan
from std.reflection import SourceLocation, call_location
from create._stop import _stop
from create.app import App, Cursor
from create.geometry import Rectangle
from create.input import Action
from create.math import Number, OptionalNumber, Point
from create.drawing import Canvas, Style
from .button import Button
from create.color.color_scheme import ColorScheme
from ._frame import _frame_transform, _turned, _upright
from ._theme import _Theme, _Styles
from ._layout import _UNSIZED
from ._navigation import _Focus, _keys
from .text_field import TextField
from ._pointer import _Clickable, _Pointer
from .clickable import Clickable
from .slider import _check_step
from .widget import Widget
from ._tree_widget import _Changing, _TreeWidget
from ._kind import _Kind
from ._control_label import (
    _below_label,
    _draw_label,
    _label_height,
    _with_label,
)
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
    to its decimal places. Text that isn't a number puts the value back as
    it was, and a field nothing was typed into keeps the value, one the
    program set meanwhile included. The − and + buttons step the value by
    `step`, from the number typed so far, and so do the up and down arrows
    while the field has focus, and a gamepad's push left or right in a `UI`.
    `is_hovered()`, `just_pressed()`, `is_pressed()`, and `just_clicked()`
    answer for the field and both buttons together.

    It is rounded to as many decimal places as `step` has, so a `step` of
    0.25 shows `0.50`, unless `decimals` says otherwise. `minimum` and
    `maximum` may be given either way round, and either may be infinite, for
    a number with no limit on that side. Updating it stops the program when
    `step` isn't finite and more than 0, when it is too small to change the
    last of the places `decimals` gives, or when an end of the range is NaN.

    `focus()`, `clear_focus()`, and `is_focused()` work as a `TextField`'s
    do, and `placeholder` shows while the field is empty, once its number has
    been deleted: what to type, such as `1 to 8`.

    Its parts: `container` and `text_style` are the field's, as a text
    field's are, and `buttons` is the style of both buttons, as a button's
    `style` is. A `label` is drawn above the field, at the top of `rect`, and
    a `UI` gives it the room that takes.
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
    """Where it is: the field, then the − and + buttons at its right end,
    all beneath its label if it has one. A
    turned `rect` turns all three, their text included."""
    var step: Float64
    """How far the buttons, the arrows, and a gamepad step the value."""
    var decimals: Optional[Int]
    """How many places after the point the value is rounded to and shown
    with: whole numbers at 0, and as many places as `step` has when
    `None`."""
    var placeholder: String
    """Shown in a fainter colour while the field is empty: once its number
    has been deleted, before another is typed."""
    var container: Style
    """Its field, as a text field's `container` is."""
    var text_style: Style
    """Its field's text, as a text field's `text_style` is."""
    var buttons: Style
    """The style of both its buttons, as a button's `style` is."""
    var label: String
    """Text drawn above it, at the top of `rect`: none when empty."""
    var label_style: Style
    """Its label's text, over what `ui.set_style(label=)` sets."""
    var enabled: Bool
    """Whether it reacts to the mouse and keyboard. A disabled field is
    faded."""
    var _field: TextField
    var _minus: Button
    var _plus: Button
    var _was_focused: Bool
    var _changed: Bool
    var _label_room: Float64
    """The room its label takes at the top of `rect`, as last updated."""

    def __init__(
        out self,
        value: Number,
        minimum: Number,
        maximum: Number,
        rect: Rectangle = _UNSIZED,
        *,
        step: OptionalNumber = None,
        decimals: Optional[Int] = None,
        placeholder: String = "",
        container: Style = Style(),
        text_style: Style = Style(),
        buttons: Style = Style(),
        label: String = "",
        label_style: Style = Style(),
        enabled: Bool = True,
    ):
        self.minimum = Float64(minimum)
        self.maximum = Float64(maximum)
        self.decimals = decimals
        self.step = step.or_else(1)
        var places = _places(self.step, decimals)
        self.value = _kept(Float64(value), self.minimum, self.maximum, places)
        self.rect = rect
        self.placeholder = placeholder
        self.container = container
        self.text_style = text_style
        self.buttons = buttons
        self.label = label
        self.label_style = label_style
        self.enabled = enabled
        self._label_room = 0
        self._field = TextField(_shown(self.value, places))
        # a letter or digit bound to step it isn't typed as well
        self._field._buffer.steps = True
        self._minus = Button("−", style=Button.TONAL)
        self._plus = Button("+", style=Button.TONAL)
        self._was_focused = False
        self._changed = False

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Read what the mouse and keyboard did to it this frame, and work
        out its look: call it before drawing it. A `step` or a range it can't
        use stops the program.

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
        self._check(at)
        var enabled = self.enabled and not disabled
        var before = self.value
        self._label_room = _label_height(
            canvas,
            self.label,
            theme.label(self.label_style, None, disabled=False),
        )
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
        self._field.placeholder = self.placeholder
        # its look resolves the label's style with the field's
        self._field.label_style = self.label_style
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
            if self._field.text() != self._value_text():
                self._show_value()
        if stepped:
            self._field._follow_caret(app, canvas)  # its text changed since
        self._changed = self.value != before

    def _check(self, at: SourceLocation):
        """Stop the program on a step or a range it can't use."""
        _check_step("NumberField", self.step, at)
        if isnan(self.minimum) or isnan(self.maximum):
            _stop(
                "NumberField",
                String(
                    "minimum and maximum must be numbers, got minimum=",
                    self.minimum,
                    ", maximum=",
                    self.maximum,
                ),
                at,
            )
        if self.decimals:
            var places = max(self.decimals.value(), 0)
            # a hair of room, since 0.01 times 100 may miss 1
            if self.step * 10.0**places < 1 - 1e-9:
                _stop(
                    "NumberField",
                    String(
                        "step must be at least 1 in the last decimal place, ",
                        "got step=",
                        self.step,
                        ", decimals=",
                        places,
                    ),
                    at,
                )

    def _keep(self, value: Float64) -> Float64:
        """`value` rounded to its places and kept within its range."""
        return _kept(
            value,
            self.minimum,
            self.maximum,
            _places(self.step, self.decimals),
        )

    def _value_text(self) -> String:
        """Its value as the field shows it."""
        return _shown(self.value, _places(self.step, self.decimals))

    def _step_by(mut self, by: Int):
        """Step the value `by` steps, counting from what was typed so far."""
        self._take_typed()
        self.value = self._keep(self.value + Float64(by) * self.step)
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
                    self.value = self._keep(typed)
            except:
                pass
        self._show_value()

    def _show_value(mut self):
        """Put the value in the field, with the caret after it, so typing
        carries on from its end."""
        self._field.set_text(self._value_text())
        self._field.move_to_end()

    def _place_parts(mut self):
        """Place the field and its two buttons in `rect`."""
        var parts = self._parts()
        self._field.rect = _turned(self.rect, parts[0])
        self._minus.rect = _turned(self.rect, parts[1])
        self._plus.rect = _turned(self.rect, parts[2])

    def _parts(self) -> Tuple[Rectangle, Rectangle, Rectangle]:
        """Where its field, minus button, and plus button go in `rect`: the
        buttons square, at its right end beneath its label, in the frame where `rect` is
        upright."""
        var rect = _below_label(self.rect, self._label_room)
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
        room for two square buttons, `control_height` tall beneath its
        label."""
        var side = theme.control_height
        return _with_label(
            canvas,
            self.label,
            theme.label(self.label_style, None, disabled=False),
            (_FIELD_WIDTH + 2 * (side + _BUTTON_GAP), side),
        )

    def is_focused(self) -> Bool:
        """Whether it has focus, so typing goes into it."""
        return self._field.is_focused()

    def focus(mut self):
        """Give it focus, as a click on its field would, from its next
        `update`. A disabled field takes none.

        In a `UI`, `ui[number].focus()` does what `ui.focus(number)` does, at
        the `UI`'s next `update`."""
        self.set_focused(True)

    def clear_focus(mut self):
        """Take focus away from it, as a click elsewhere would: what was
        typed becomes the value at its next `update`.

        In a `UI`, `ui[number].clear_focus()` takes focus away from it at the
        `UI`'s next `update`."""
        self.set_focused(False)

    def set_focused(mut self, focused: Bool):
        """Give it focus, or take it away, as `focused` says: for a
        condition. For a fixed choice, `focus()` and `clear_focus()` read
        better."""
        self._field.set_focused(focused)
        # its own `enabled`, since its field's is always on
        self._field._focused = focused and self.enabled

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
        """Draw its label, field, and buttons: `draw`, in the library."""
        with canvas.transform(_frame_transform(self.rect)):
            _draw_label(
                canvas,
                _upright(self.rect),
                self.label,
                self._label_room,
                self._field._look[].label,
            )
        self._field._draw_framed(canvas)
        self._minus._draw_framed(canvas)
        self._plus._draw_framed(canvas)


def _kept(
    value: Float64, minimum: Float64, maximum: Float64, decimals: Int
) -> Float64:
    """`value` rounded to `decimals` places and kept between `minimum` and
    `maximum`, whichever is the larger."""
    var scale = 10.0**decimals
    var rounded = round(value * scale) / scale
    return min(
        max(rounded, min(minimum, maximum)),
        max(minimum, maximum),
    )


comptime _MOST_PLACES = 15
"""The most places worked out from a step: a `Float64` holds no more."""


def _places(step: Float64, decimals: Optional[Int]) -> Int:
    """How many places after the point a number field rounds to: `decimals`
    when given, or else as many as `step` is written with, such as 2 for
    0.25. A step that no number of places writes exactly, such as a third,
    gets as many as tell it apart."""
    if decimals:
        return max(decimals.value(), 0)
    if not (step > 0 and isfinite(step)):
        return 0  # the next update stops on it
    for places in range(_MOST_PLACES):
        var units = step * 10.0**places
        if abs(units - round(units)) <= units * 1e-6:
            return places
    return _MOST_PLACES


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
