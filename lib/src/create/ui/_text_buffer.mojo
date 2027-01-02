"""Internal: the editing behind a text field."""

from std.sys.info import CompilationTarget

from create.input.action import Action
from create.input.key import Key
from create.input.keyboard_event import KeyboardEvent
from create.drawing._text import _is_variation_selector

from create.app import App
from ._navigation import _next_press, _presses


@fieldwise_init
struct _Step(Copyable, ImplicitlyCopyable, Movable):
    """A key that steps the number in a `NumberField`, met in the frame's
    typing."""

    var by: Int
    """1 for up, -1 for down."""
    var events_from: Int
    """The first of the frame's keyboard events after the key's own press and
    text."""


struct _TextBuffer(Copyable, Movable):
    """The editing behind a text field: the text, a caret, and a selection,
    and what each key does to them. A `TextField` keeps one.

    `update` replays the frame's typing in the order it came, so text and
    editing keys typed within one frame land where they were typed:

    | Keys | Does |
    |---|---|
    | Typed text | Replaces the selection, or goes in at the caret |
    | Backspace, Delete | Delete the selection, or one character either side |
    | Left, Right | Move one character, or to a selection's edge |
    | Home, End | Move to the start or the end |
    | *word* + Left/Right/Backspace/Delete | The same, a word at a time |
    | Shift + any move | Extends the selection instead |
    | *command* + A, C, X, V | Select all, copy, cut, paste |

    *Command* is Cmd on macOS and Ctrl elsewhere; *word* is Option on macOS
    and Ctrl elsewhere, and on macOS Cmd+Left/Right go to the start and the
    end, as the system's own fields do. The command shortcuts follow the
    letter printed on the key, so they are where the user expects on any
    layout. Every edit and move is by whole characters, so a multi-byte
    UTF-8 character is never split, nor is a variation selector parted from
    the character it follows. `text` can be reassigned: the caret and
    the selection are kept inside it and on character boundaries. `set_text`
    replaces it and keeps a caret at its end there.
    """

    var text: String
    """What has been typed so far, UTF-8."""
    var max_length: Optional[Int]
    """The most characters typing and pasting can bring `text` to; `None`
    for no limit. Text assigned directly is kept as it is."""
    var edited: Bool
    """Whether anything was typed, pasted, or deleted since a `TextField`'s
    text was last set, even an edit that left `text` as it was, such as a
    character typed over the same one."""
    var steps: Bool
    """Whether the keys of `Action.UI_UP` and `UI_DOWN` step a number, as in
    a `NumberField`, so that they neither type nor edit, and `update` stops
    at each for the step to be taken."""
    var _caret: Int
    """Byte offset of the caret into `text`. Read through `_clamp`, because
    `text` can be reassigned under it."""
    var _anchor: Int
    """Byte offset of the selection's other end: the selection runs between
    it and the caret, and is empty when they meet."""
    var scroll: Float64
    """How far the text is scrolled left, so the caret stays inside a field
    narrower than its text."""
    var last_change: Float64
    """When the text or caret last changed, in seconds of real time: the
    caret shows steadily for a moment after, rather than blinking while
    typing."""

    def __init__(
        out self, text: String = "", *, max_length: Optional[Int] = None
    ):
        """Start with `text` already typed, the caret after it."""
        self.text = text
        self.max_length = max_length
        self.edited = False
        self.steps = False
        self._caret = text.byte_length()
        self._anchor = self._caret
        self.scroll = 0
        self.last_change = 0

    # ------------------------------------------------------------- update

    def update(
        mut self, mut app: App, *, events_from: Int = 0
    ) -> Optional[_Step]:
        """Apply one frame's typing, in the order it was typed, from the
        event counted `events_from`. Takes the whole `App` for its clipboard,
        which copy, cut, and paste use.

        When it `steps`, stop at the first key that steps the number and
        return the step, for the caller to take before it goes on from the
        step's `events_from`; `None` once every event is applied."""
        # Copied, since copy and cut write to the app it lives on.
        var events = app.input.keyboard_events().copy()
        for i in range(events_from, len(events)):
            ref event = events[i]
            if event.is_text():
                self.insert(event.text)
            elif event.is_press() or event.is_repeat():
                if self.steps:
                    var up = _presses(app, Action.UI_UP, event)
                    if up or _presses(app, Action.UI_DOWN, event):
                        return _Step(
                            by=1 if up else -1,
                            events_from=_next_press(app, i + 1),
                        )
                self._apply(event, app)
        return None

    def _apply(mut self, event: KeyboardEvent, mut app: App):
        comptime macos = CompilationTarget.is_macos()
        var command = event.super_key if macos else event.ctrl
        var word = event.alt if macos else event.ctrl
        var select = event.shift
        var key = event.key
        if command and not macos and self._shortcut(event, app):
            return
        if command and macos:
            if key == Key.LEFT:
                self.move_to_start(select=select)
            elif key == Key.RIGHT:
                self.move_to_end(select=select)
            else:
                _ = self._shortcut(event, app)
            return
        if key == Key.BACKSPACE:
            if word:
                self.delete_word_backward()
            else:
                self.delete_backward()
        elif key == Key.DELETE:
            if word:
                self.delete_word_forward()
            else:
                self.delete_forward()
        elif key == Key.LEFT:
            if word:
                self.move_word_left(select=select)
            else:
                self.move_left(select=select)
        elif key == Key.RIGHT:
            if word:
                self.move_word_right(select=select)
            else:
                self.move_right(select=select)
        elif key == Key.HOME:
            self.move_to_start(select=select)
        elif key == Key.END:
            self.move_to_end(select=select)

    def _shortcut(mut self, event: KeyboardEvent, mut app: App) -> Bool:
        """Select all, copy, cut, or paste, if `event` is one; whether it
        was. By the key's label, falling back to its position where no label
        came with it."""
        if event._is_key(Key.A, by_label=True):
            self.select_all()
        elif event._is_key(Key.C, by_label=True):
            self.copy(app)
        elif event._is_key(Key.X, by_label=True):
            self.cut(app)
        elif event._is_key(Key.V, by_label=True):
            self.paste(app)
        else:
            return False
        return True

    # ------------------------------------------------------------ reading

    def before_caret(self) -> String:
        """The text left of the caret: what to measure to place it."""
        return String(self.text[byte = 0 : self._clamp(self._caret)])

    def after_caret(self) -> String:
        """The text right of the caret."""
        return String(self.text[byte = self._clamp(self._caret) :])

    def selected_text(self) -> String:
        """The selected text, empty when nothing is."""
        var start, end = self._selection()
        return String(self.text[byte=start:end])

    def before_selection(self) -> String:
        """The text left of the selection: what to measure to place its
        highlight. The same as `before_caret` when nothing is selected."""
        var start, _ = self._selection()
        return String(self.text[byte=0:start])

    # ------------------------------------------------------------ editing

    def set_text(mut self, text: String):
        """Replace the text, as the program does. A caret at the end of the
        old text, an empty one's included, goes to the end of the new, so
        typing carries on after it; one further in stays as far in."""
        var caret = self._clamp(self._caret)
        var anchor = self._clamp(self._anchor)
        var at_end = caret == self.text.byte_length()
        self.text = text
        self.edited = False
        if at_end:
            self._caret = text.byte_length()
            if anchor == caret:
                self._anchor = self._caret

    def insert(mut self, typed: String):
        """Put `typed` in place of the selection, or at the caret, and move
        the caret past it. Cut short at `max_length`."""
        var start, end = self._selection()
        var fitting = typed
        if self.max_length:
            var kept = (
                self.text.count_codepoints()
                - String(self.text[byte=start:end]).count_codepoints()
            )
            fitting = _first_characters(typed, self.max_length.value() - kept)
        self._replace(start, end, fitting)

    def delete_backward(mut self):
        """Delete the selection, or the character left of the caret, as
        Backspace does."""
        if not self._delete_selection():
            var end = self._clamp(self._caret)
            self._replace(self._previous_boundary(end), end, "")

    def delete_forward(mut self):
        """Delete the selection, or the character right of the caret, as
        Delete does."""
        if not self._delete_selection():
            var start = self._clamp(self._caret)
            self._replace(start, self._next_boundary(start), "")

    def delete_word_backward(mut self):
        """Delete the selection, or back to the start of the word left of
        the caret."""
        if not self._delete_selection():
            var end = self._clamp(self._caret)
            self._replace(self._previous_word(end), end, "")

    def delete_word_forward(mut self):
        """Delete the selection, or on to the end of the word right of the
        caret."""
        if not self._delete_selection():
            var start = self._clamp(self._caret)
            self._replace(start, self._next_word(start), "")

    # ------------------------------------------------------------- moving

    def move_left(mut self, *, select: Bool = False):
        """Move the caret one character left, stopping at the start. With
        a selection and not `select`, go to its start instead."""
        var start, end = self._selection()
        if start != end and not select:
            self._place(start, select=False)
        else:
            self._place(
                self._previous_boundary(self._clamp(self._caret)), select
            )

    def move_right(mut self, *, select: Bool = False):
        """Move the caret one character right, stopping at the end. With a
        selection and not `select`, go to its end instead."""
        var start, end = self._selection()
        if start != end and not select:
            self._place(end, select=False)
        else:
            self._place(self._next_boundary(self._clamp(self._caret)), select)

    def move_word_left(mut self, *, select: Bool = False):
        """Move the caret to the start of the word on its left."""
        self._place(self._previous_word(self._clamp(self._caret)), select)

    def move_word_right(mut self, *, select: Bool = False):
        """Move the caret to the end of the word on its right."""
        self._place(self._next_word(self._clamp(self._caret)), select)

    def move_to_start(mut self, *, select: Bool = False):
        self._place(0, select)

    def move_to_end(mut self, *, select: Bool = False):
        self._place(self.text.byte_length(), select)

    def select_all(mut self):
        self._anchor = 0
        self._caret = self.text.byte_length()

    # ---------------------------------------------------------- clipboard

    def copy(self, mut app: App):
        """Put the selection on the clipboard, if there is one."""
        var selected = self.selected_text()
        if selected:
            app.input.set_clipboard(selected)

    def cut(mut self, mut app: App):
        """Put the selection on the clipboard and delete it."""
        self.copy(app)
        _ = self._delete_selection()

    def paste(mut self, app: App):
        """Insert the clipboard's text, as if typed. A line field takes one
        line, so a newline pastes as a space."""
        var pasted = app.input.clipboard().replace("\r\n", " ")
        self.insert(pasted.replace("\n", " ").replace("\r", " "))

    # ----------------------------------------------------------- internal

    def _selection(self) -> Tuple[Int, Int]:
        var caret = self._clamp(self._caret)
        var anchor = self._clamp(self._anchor)
        return (min(caret, anchor), max(caret, anchor))

    def _place(mut self, offset: Int, select: Bool):
        """Move the caret to `offset`; the anchor follows unless `select`,
        which leaves it behind to stretch the selection."""
        if not select:
            self._anchor = offset
        else:
            self._anchor = self._clamp(self._anchor)
        self._caret = offset

    def _delete_selection(mut self) -> Bool:
        var start, end = self._selection()
        if start == end:
            return False
        self._replace(start, end, "")
        return True

    def _replace(mut self, start: Int, end: Int, replacement: String):
        if start == end and not replacement:
            return  # such as Backspace at the start: nothing to do
        self.edited = True
        self.text = (
            String(self.text[byte=0:start])
            + replacement
            + String(self.text[byte=end:])
        )
        self._caret = start + replacement.byte_length()
        self._anchor = self._caret

    def _clamp(self, offset: Int) -> Int:
        """`offset` clamped into `text` and moved back onto the start of a
        character, whatever `text` was reassigned to."""
        var clamped = min(max(offset, 0), self.text.byte_length())
        while clamped > 0 and self._continues(clamped):
            clamped -= 1
        return clamped

    def _continues(self, offset: Int) -> Bool:
        """Whether the byte at `offset` continues a character rather than
        starting one: UTF-8 continuation bytes are 0b10xxxxxx, and a
        variation selector is part of the character before it."""
        if offset >= self.text.byte_length():
            return False
        var byte = self.text.as_bytes()[offset]
        if byte < 0x80:
            return False
        if (byte & 0xC0) == 0x80:
            return True
        for codepoint in self.text[byte=offset:].codepoints():
            return _is_variation_selector(Int(codepoint))
        return False

    def _previous_boundary(self, offset: Int) -> Int:
        if offset == 0:
            return 0
        var previous = offset - 1
        while previous > 0 and self._continues(previous):
            previous -= 1
        return previous

    def _next_boundary(self, offset: Int) -> Int:
        var end = self.text.byte_length()
        if offset >= end:
            return end
        var following = offset + 1
        while following < end and self._continues(following):
            following += 1
        return following

    def _in_word(self, start: Int) -> Bool:
        """Whether the character starting at `start` belongs to a word: a
        letter, digit, or underscore. Every non-ASCII character counts as a
        letter, so accented and non-Latin words move as one."""
        var byte = Int(self.text.as_bytes()[start])
        if byte >= 0x80:
            return True
        return (
            (ord("a") <= byte <= ord("z"))
            or (ord("A") <= byte <= ord("Z"))
            or (ord("0") <= byte <= ord("9"))
            or byte == ord("_")
        )

    def _previous_word(self, offset: Int) -> Int:
        """The start of the word left of `offset`, past any spaces and
        punctuation between."""
        var at = offset
        while at > 0 and not self._in_word(self._previous_boundary(at)):
            at = self._previous_boundary(at)
        while at > 0 and self._in_word(self._previous_boundary(at)):
            at = self._previous_boundary(at)
        return at

    def _next_word(self, offset: Int) -> Int:
        """The end of the word right of `offset`, past any spaces and
        punctuation between."""
        var end = self.text.byte_length()
        var at = offset
        while at < end and not self._in_word(at):
            at = self._next_boundary(at)
        while at < end and self._in_word(at):
            at = self._next_boundary(at)
        return at


def _first_characters(text: String, count: Int) -> String:
    """`text` cut to its first `count` characters."""
    if count <= 0:
        return ""
    var kept = String()
    var taken = 0
    for character in text.codepoint_slices():
        if taken == count:
            break
        kept += character
        taken += 1
    return kept^
