"""`TextField`, a field the keyboard types into, and the text measuring it
places its caret by."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location
from create.app import App
from create.geometry import Align, Line, Rectangle
from create.input import Action, Key, Mouse
from create.math import Point
from create.drawing import Canvas, Style, Text
from create.drawing.style import _ResolvedStyle
from create.math import OptionalNumber
from ._frame import _Framed, _pointer_in, _upright
from ._pointer import _Clickable, _Pointer
from ._text_buffer import _Step, _TextBuffer
from create.color.color_scheme import ColorScheme
from ._theme import _TextFieldLook, _Theme, _fills, _text_look, _replace_look
from ._layout import _UNSIZED
from .slider import _CONTROL_WIDTH
from ._navigation import _Focus, _keys
from .clickable import Clickable
from .widget import Widget
from ._tree_widget import _Changing, _TreeWidget
from ._kind import _Kind
from ._text_size import _measure
from ._control_label import (
    _below_label,
    _draw_label,
    _label_height,
    _with_label,
)
from ._standalone import (
    _blank_look_through_library,
    _look_through_library,
    _Looked,
    _update_through_library,
)


comptime _PADDING = 12.0
"""The gap between a text field's sides and its text, unless given."""


struct TextField(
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
    """A field to type a line of text into.

    A click gives it focus and places the caret under the pointer; while it
    has focus, typing and the editing keys change its text, Enter submits
    it, and a click elsewhere or Escape (`Action.UI_BACK`) takes its focus
    away. While it has focus it takes typed text, whatever
    `app.input.set_text_input_enabled` last set; when it loses focus, text
    input goes back to that setting.

    ```mojo
    # In `__init__`, building the `name` field:
    var name = TextField(
        rect=Rectangle((0, 0), 320, 40), placeholder="Your name"
    )

    # In `update`:
    self.name.update(app, canvas)
    canvas.draw(self.name)
    if self.name.just_submitted():
        self.start_game(self.name.text())
    ```

    `text()` is what has been typed, and `set_text` replaces it. The editing
    methods (`insert`, `delete_backward`, `select_all`, `copy_selection`,
    `paste`, and the rest) edit it as the keys do, so a program can drive it from
    buttons of its own; `just_changed()` reports their edits at the next
    `update`, as it does typing.

    Each part is drawn in a style of its own: `container` is the field, a
    rectangle, and `focused_container` is layered over it while it has
    focus (by default its outline turns `primary` and twice as thick);
    `text_style` is the typed text and `placeholder_style` the placeholder,
    which takes what it leaves unset from `text_style`; `caret` is a line,
    so its stroke is the caret's colour and width; and `selection` is the
    rectangle behind selected text.

    A `label` is drawn above the field, at the top of `rect`, and a `UI` gives
    it the room that takes: `TextField(label="Name")`.
    """

    comptime _KIND = 8
    """Its kind's number (see `_Kind`)."""

    var rect: Rectangle
    """Where it is, and how big. A turned `rect` turns it, its text and
    caret included; the arrows still move the caret along the text."""
    var placeholder: String
    """Shown in a fainter colour while the field is empty."""
    var padding: Float64
    """The gap between the field's sides and its text."""
    var container: Style
    """The field, a rectangle."""
    var focused_container: Style
    """Layered over `container` while it has focus: by default its
    outline turns `primary` and twice as thick."""
    var text_style: Style
    """The typed text."""
    var placeholder_style: Style
    """The placeholder, taking what it leaves unset from `text_style`."""
    var caret: Style
    """The caret, a line: its stroke is its colour and width."""
    var selection: Style
    """The rectangle behind selected text."""
    var label: String
    """Text drawn above it, at the top of `rect`: none when empty."""
    var label_style: Style
    """Its label's text, over what `ui.set_style(label=)` sets."""
    var enabled: Bool
    """Whether it reacts to the mouse and keyboard. A disabled field is
    faded, and loses focus."""
    var _buffer: _TextBuffer
    var _pointer: _Pointer
    var _focused: Bool
    var _focus_request: Optional[Bool]
    """What `focus` last asked for, until the next `update`: in a `UI`,
    the tree gives or takes focus for it."""
    var _last_text: String
    var _changed: Bool
    var _submitted: Bool
    var _step: Optional[_Step]
    """In a `NumberField`, the step its typing stopped at, for the number
    field to take; `None` otherwise."""
    comptime _Look = _TextFieldLook
    var _look: ArcPointer[Self._Look]
    var _caret_x: Float64
    """Where the caret is, measured from the start of the text."""
    var _selection_start: Float64
    var _selection_width: Float64
    var _caret_shown: Bool
    var _label_room: Float64
    """The room its label takes at the top of `rect`, as last updated."""

    def __init__(
        out self,
        text: String = "",
        rect: Rectangle = _UNSIZED,
        *,
        placeholder: String = "",
        max_length: Optional[Int] = None,
        padding: OptionalNumber = None,
        container: Style = Style(),
        focused_container: Style = Style(),
        text_style: Style = Style(),
        placeholder_style: Style = Style(),
        caret: Style = Style(),
        selection: Style = Style(),
        label: String = "",
        label_style: Style = Style(),
        enabled: Bool = True,
    ):
        self.rect = rect
        self.placeholder = placeholder
        self.padding = padding.or_else(_PADDING)
        self.container = container
        self.focused_container = focused_container
        self.text_style = text_style
        self.placeholder_style = placeholder_style
        self.caret = caret
        self.selection = selection
        self.label = label
        self.label_style = label_style
        self.enabled = enabled
        self._label_room = 0
        self._buffer = _TextBuffer(text, max_length=max_length)
        self._pointer = _Pointer()
        self._focused = False
        self._focus_request = None
        self._last_text = text
        self._step = None
        self._changed = False
        self._submitted = False
        self._look = _blank_look_through_library[Self]()
        self._caret_x = 0
        self._selection_start = 0
        self._selection_width = 0
        self._caret_shown = False
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(
            _TextFieldLook(
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
            )
        )

    # ------------------------------------------------------------- update

    def _settle_look(mut self):
        self._look = ArcPointer(
            _Theme.default().text_field(
                self.container,
                self.focused_container,
                self.text_style,
                self.placeholder_style,
                self.caret,
                self.selection,
                self.label_style,
                hovered=False,
                focused=False,
                disabled=not self.enabled,
            )
        )

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Read what the mouse and keyboard did to it this frame, taking
        focus on a click and typing while it has it, and work out its look:
        call it before drawing it.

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
        self._label_room = _label_height(
            canvas,
            self.label,
            theme.label(self.label_style, None, disabled=False),
        )
        var pointer = _pointer_in(self.rect, app, canvas)
        var inside = self._hit_shape().contains(pointer)
        self._pointer.update(app.input, inside, free=free, enabled=enabled)
        self._focus_request = None  # the tree has acted on it, if in one
        if focus.in_tree:
            # the tree decides focus, and asks for typing for it
            self._focused = focus.focused and enabled
        else:
            if not enabled:
                self._focused = False
            elif self._pointer.just_pressed:
                self._focused = True
            elif app.input.just_pressed(Mouse.LEFT) and not inside:
                self._focused = False
            elif self._focused and _keys(app, Action.UI_BACK).just_pressed:
                self._focused = False
                app.input._use_keys()  # not for a built-in action too
            if self._focused:
                app.input._request_text_input()

        _replace_look(
            self._look,
            theme.text_field(
                self.container,
                self.focused_container,
                self.text_style,
                self.placeholder_style,
                self.caret,
                self.selection,
                self.label_style,
                hovered=self._pointer.hovered,
                focused=self._focused,
                disabled=not enabled,
            ),
        )
        var look = _text_look(self._look[].typed, Align.LEFT)
        var left = _upright(self.rect).left() + self.padding
        # the real clock, so the caret blinks in a paused game's menu too
        var now = app.time.real_elapsed

        # a press places the caret under the pointer
        if self._pointer.just_pressed:
            var x = pointer.x - left + self._buffer.scroll
            self._buffer._place(
                _offset_at(canvas, self._buffer, x, look), select=False
            )
            self._buffer.last_change = now
        self._submitted = False
        self._step = None
        if self._focused:
            # the key that moved focus here isn't for the caret, nor is a
            # letter bound to do so for the text; what was typed after it is
            self._type(app, focus.events_from)
            self._submitted = app.input.just_pressed(
                Key.ENTER
            ) or app.input.just_pressed(Key.NUMPAD_ENTER)
        self._changed = self._buffer.text != self._last_text
        self._last_text = self._buffer.text
        self._follow_caret(app, canvas)

    def _type(mut self, mut app: App, events_from: Int):
        """Apply the frame's typing from the event counted `events_from`,
        up to a key that steps a `NumberField`, which is left in `_step`."""
        var before = self._buffer.text
        var caret = self._buffer.before_caret()
        self._step = self._buffer.update(app, events_from=events_from)
        if self._buffer.text != before or self._buffer.before_caret() != caret:
            self._buffer.last_change = app.time.real_elapsed

    def _follow_caret(mut self, mut app: App, mut canvas: Canvas) raises:
        """Measure where the caret and the selection are drawn, and scroll
        the text to keep the caret inside the field while it has focus;
        without focus, show the text from its start."""
        var look = _text_look(self._look[].typed, Align.LEFT)
        var inner = self.rect.width - 2 * self.padding
        var now = app.time.real_elapsed
        self._caret_x = _measure(canvas, self._buffer.before_caret(), look)
        ref buffer = self._buffer
        if not self._focused:
            buffer.scroll = 0
        elif self._caret_x - buffer.scroll > inner:
            buffer.scroll = self._caret_x - inner
        elif self._caret_x - buffer.scroll < 0:
            buffer.scroll = self._caret_x
        var whole = _measure(canvas, buffer.text, look)
        buffer.scroll = min(buffer.scroll, max(0.0, whole - inner))
        self._selection_start = 0
        self._selection_width = 0
        if self._focused and buffer.selected_text():
            self._selection_start = _measure(
                canvas, buffer.before_selection(), look
            )
            self._selection_width = _measure(
                canvas, buffer.selected_text(), look
            )
        # the caret: steady for a moment after a change, then blinking
        var since = now - buffer.last_change
        self._caret_shown = self._focused and (
            since < 0.5 or Int(since * 2) % 2 == 1
        )
        if self._focused:
            # Wake an on-demand loop when the caret next turns on or off:
            # a second after the change, then every half second.
            var flips = max(2, Int(since * 2) + 1)
            app.time._request_frame_at(buffer.last_change + Float64(flips) / 2)

    def _place(mut self, rect: Rectangle):
        self.rect = rect

    def _measure(
        self, mut canvas: Canvas, theme: _Theme
    ) raises -> Tuple[Float64, Float64]:
        """The size it prefers in `theme`: as wide as a slider,
        `control_height` tall beneath its label."""
        return _with_label(
            canvas,
            self.label,
            theme.label(self.label_style, None, disabled=False),
            (_CONTROL_WIDTH, theme.control_height),
        )

    # ------------------------------------------------------------ queries

    def text(self) -> String:
        """What has been typed."""
        return self._buffer.text

    def set_text(mut self, text: String):
        """Replace what has been typed with `text`. A caret at the end of
        the old text, or in an empty field, goes to the end of `text`, so
        typing carries on after it; one further in stays where it was, kept
        inside `text`. Not reported by `just_changed()`: the program made the
        change. It is kept whole, even past `max_length`, which limits only
        typing and pasting."""
        self._buffer.set_text(text)
        self._last_text = text

    def max_length(self) -> Optional[Int]:
        """The most characters typing and pasting can bring it to; `None`
        for no limit."""
        return self._buffer.max_length

    def set_max_length(mut self, length: Optional[Int]):
        """Limit what typing and pasting can add. `None` removes the limit.
        The field keeps the text it already holds."""
        self._buffer.max_length = length

    def is_focused(self) -> Bool:
        """Whether it has focus, so typing reaches it."""
        return self._focused

    def focus(mut self):
        """Give it focus, as a click on it would. It switches text input on
        at its next `update`. A disabled field takes none.

        In a `UI`, `ui[field].focus()` does what `ui.focus(field)` does, at
        the `UI`'s next `update`."""
        self.set_focused(True)

    def clear_focus(mut self):
        """Take focus away from it, as a click elsewhere would. It switches
        text input back as the program set it at its next `update`.

        In a `UI`, `ui[field].clear_focus()` takes focus away from it at the
        `UI`'s next `update`."""
        self.set_focused(False)

    def set_focused(mut self, focused: Bool):
        """Give it focus, or take it away, as `focused` says: for a
        condition, such as keeping focus on a field while a round lasts.
        For a fixed choice, `focus()` and `clear_focus()` read better."""
        self._focused = focused and self.enabled
        self._focus_request = focused

    def just_changed(self) -> Bool:
        """Whether its text changed between its last two `update`s, by
        typing or through the editing methods."""
        return self._changed

    def just_submitted(self) -> Bool:
        """Whether Enter, the main one or the keypad's, was pressed in it at
        its last `update`."""
        return self._submitted

    def _pointer_state(self) -> _Pointer:
        return self._pointer

    def before_caret(self) -> String:
        """The text left of the caret: what to measure to place it."""
        return self._buffer.before_caret()

    def after_caret(self) -> String:
        """The text right of the caret."""
        return self._buffer.after_caret()

    def selected_text(self) -> String:
        """The selected text, empty when nothing is."""
        return self._buffer.selected_text()

    def before_selection(self) -> String:
        """The text left of the selection: what to measure to place its
        highlight, and where typing lands. The same as `before_caret` when
        nothing is selected."""
        return self._buffer.before_selection()

    # ------------------------------------------------------------ editing

    def insert(mut self, typed: String):
        """Put `typed` in place of the selection, or at the caret."""
        self._buffer.insert(typed)

    def delete_backward(mut self):
        """Delete the selection, or the character left of the caret."""
        self._buffer.delete_backward()

    def delete_forward(mut self):
        """Delete the selection, or the character right of the caret."""
        self._buffer.delete_forward()

    def move_left(mut self, *, select: Bool = False):
        """Move the caret one character left, as Left does: to the start of
        the selection, with one and not `select`. With `select`, stretch the
        selection instead."""
        self._buffer.move_left(select=select)

    def move_right(mut self, *, select: Bool = False):
        """Move the caret one character right, as Right does: to the end of
        the selection, with one and not `select`. With `select`, stretch the
        selection instead."""
        self._buffer.move_right(select=select)

    def move_word_left(mut self, *, select: Bool = False):
        """Move the caret to the start of the word on its left, as Ctrl+Left
        does (Option+Left on macOS), stretching the selection with `select`."""
        self._buffer.move_word_left(select=select)

    def move_word_right(mut self, *, select: Bool = False):
        """Move the caret to the end of the word on its right, as Ctrl+Right
        does (Option+Right on macOS), stretching the selection with `select`."""
        self._buffer.move_word_right(select=select)

    def move_to_start(mut self, *, select: Bool = False):
        """Move the caret to the start of the text, as Home does, stretching
        the selection with `select`."""
        self._buffer.move_to_start(select=select)

    def move_to_end(mut self, *, select: Bool = False):
        """Move the caret to the end of the text, as End does, stretching
        the selection with `select`."""
        self._buffer.move_to_end(select=select)

    def select_all(mut self):
        """Select the whole text, as Ctrl+A does (Cmd+A on macOS)."""
        self._buffer.select_all()

    def copy_selection(self, mut app: App):
        """Put the selection on the clipboard, if there is one, as Ctrl+C
        does (Cmd+C on macOS). `copy()`, without `app`, copies the field
        itself, as it does any value."""
        self._buffer.copy(app)

    def cut_selection(mut self, mut app: App):
        """Put the selection on the clipboard and delete it, as Ctrl+X does
        (Cmd+X on macOS)."""
        self._buffer.cut(app)

    def paste(mut self, app: App):
        """Insert the clipboard's text, as if typed."""
        self._buffer.paste(app)

    def _hit_shape(self) -> Rectangle:
        """The shape the pointer hits it in: its rect beneath its
        label, rounded as its
        container was last drawn, so a rounded corner's empty space misses
        it."""
        var shape = _below_label(self.rect, self._label_room)
        shape.corner_radius = self._look[].container.corner_radius
        return shape^

    # ------------------------------------------------------------ drawing

    def _frame(self) -> Rectangle:
        return self.rect

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        _draw_label(
            canvas, rect, self.label, self._label_room, self._look[].label
        )
        self._draw_field(canvas, _below_label(self.rect, self._label_room))

    def _draw_field(self, mut canvas: Canvas, rect: Rectangle):
        """Draw the field and its text in `rect`, beneath its label."""
        ref look = self._look[]
        ref field = look.container
        if _fills(field) or (
            field.stroke_enabled and field.stroke_thickness > 0
        ):
            var shape = rect.copy()
            shape.corner_radius = field.corner_radius
            with canvas._with_style(field):
                canvas.draw(shape)
        # the text, clipped half the padding in from each side: scrolled
        # text runs on into the padding, but stops short of the border
        var left = rect.position.x - rect.width / 2 + self.padding
        var origin_x = left - self._buffer.scroll
        var y = rect.position.y
        with canvas.clip(
            Rectangle(rect.position, rect.width - self.padding, rect.height)
        ):
            if self._selection_width > 0:
                with canvas._with_style(look.selection):
                    canvas.draw(
                        Rectangle(
                            Point(
                                origin_x
                                + self._selection_start
                                + self._selection_width / 2,
                                y,
                            ),
                            self._selection_width,
                            look.typed.font_size * 1.3,
                        )
                    )
            if self._buffer.text:
                with canvas._with_style(_text_look(look.typed, Align.LEFT)):
                    canvas.draw(Text(self._buffer.text, Point(origin_x, y)))
            elif self.placeholder:
                with canvas._with_style(_text_look(look.hint, Align.LEFT)):
                    canvas.draw(Text(self.placeholder, Point(left, y)))
            if self._caret_shown:
                var x = origin_x + self._caret_x
                var half = look.typed.font_size * 0.65
                with canvas._with_style(look.caret):
                    canvas.draw(Line(Point(x, y - half), Point(x, y + half)))


def _offset_at(
    mut canvas: Canvas, buffer: _TextBuffer, x: Float64, look: _ResolvedStyle
) raises -> Int:
    """The byte offset of the character boundary in `buffer`'s text nearest
    to `x` units from its start."""
    var best = 0
    var best_distance = abs(x)
    var offset = 0
    while offset < buffer.text.byte_length():
        offset = buffer._next_boundary(offset)
        var prefix = String(buffer.text[byte=0:offset])
        var distance = abs(x - _measure(canvas, prefix, look))
        if distance < best_distance:
            best = offset
            best_distance = distance
    return best
