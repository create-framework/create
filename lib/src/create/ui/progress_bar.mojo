"""`ProgressBar`: a bar showing how far something has got."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location
from create.app import App
from create.geometry import Line, Rectangle
from std.math import clamp
from create.math import Number, Point
from create.drawing.style import _ResolvedStyle
from create.drawing import Canvas, Style
from create.color.color_scheme import ColorScheme
from ._theme import _ProgressBarLook, _Theme, _replace_look
from ._frame import _Framed
from ._layout import _UNSIZED
from .slider import _CONTROL_WIDTH
from .widget import Widget
from ._tree_widget import _TreeWidget
from ._navigation import _Focus
from ._kind import _Kind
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


struct ProgressBar(
    Copyable, Movable, Widget, _Framed, _Kind, _Looked, _TreeWidget
):
    """A bar filled as far as `value` has got from `minimum` to `maximum`,
    such as a level loading, a health bar, or a cooldown. It reacts to
    nothing.

    ```mojo
    # In `__init__`, building the `loading` field:
    var loading = ProgressBar(0, rect=Rectangle((0, -100), 300, 20))

    # In `update`: fill it as the level loads.
    self.loading.value = self.loaded / self.total
    self.loading.update(app, canvas)
    canvas.draw(self.loading)
    ```

    It runs from 0 to 1 unless given a `minimum` and `maximum`, in the order
    a `Slider` takes them: `ProgressBar(30, 0, 100)`. A `value` outside them
    it no further than its ends. `maximum` may be less than `minimum`, which
    runs it the other way.

    Each part is a line drawn in a style of its own, so its stroke is its
    colour and thickness: `track` is the whole length, and `active_track`,
    the line from the start to `value`, lies over it, taking what it leaves
    unset from `track`. A `label` is drawn above the bar, at the top of
    `rect`, and a `UI` gives it the room that takes.
    """

    comptime _KIND = 12
    """Its kind's number (see `_Kind`)."""

    var value: Float64
    """How far it has got. Set it as what it shows moves on."""
    var minimum: Float64
    """The value at the left end: empty."""
    var maximum: Float64
    """The value at the right end: full."""
    var rect: Rectangle
    """Where it is, its label included: the bar runs across the middle of
    what its label leaves. A turned `rect` turns
    the bar."""
    var track: Style
    """The line along its whole length: its stroke is its colour and
    thickness."""
    var active_track: Style
    """The line from the start to `value`, over `track`, taking what it
    leaves unset from it."""
    var label: String
    """Text drawn above it, at the top of `rect`: none when empty."""
    var label_style: Style
    """Its label's text, over what `ui.set_style(label=)` sets."""
    var enabled: Bool
    """Whether it is shown as active. A disabled bar is faded."""
    comptime _Look = _ProgressBarLook
    var _look: ArcPointer[Self._Look]
    var _label_room: Float64
    """The room its label takes at the top of `rect`, as last updated."""

    def __init__(
        out self,
        value: Number,
        minimum: Number = 0,
        maximum: Number = 1,
        rect: Rectangle = _UNSIZED,
        *,
        track: Style = Style(),
        active_track: Style = Style(),
        label: String = "",
        label_style: Style = Style(),
        enabled: Bool = True,
    ):
        self.value = Float64(value)
        self.minimum = Float64(minimum)
        self.maximum = Float64(maximum)
        self.rect = rect
        self.track = track
        self.active_track = active_track
        self.label = label
        self.label_style = label_style
        self.enabled = enabled
        self._label_room = 0
        self._look = _blank_look_through_library[Self]()
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(
            _ProgressBarLook(
                _ResolvedStyle(), _ResolvedStyle(), _ResolvedStyle()
            )
        )

    def _settle_look(mut self):
        self._look = ArcPointer(
            _Theme.default().progress_bar(
                self.track,
                self.active_track,
                self.label_style,
                disabled=not self.enabled,
            )
        )

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Work out its look from its fields: call it before drawing it.

        It is drawn in the canvas's colours,
        `canvas.color_scheme()`, its label in the canvas's font."""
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
        """`update` in `theme`, as a `UI` updates it; `disabled` fades it as
        part of a disabled part of the `UI`, whatever its own `enabled`.
        It takes no input, so `free`, `focus`, and `at` go unused."""
        _replace_look(
            self._look,
            theme.progress_bar(
                self.track,
                self.active_track,
                self.label_style,
                disabled=disabled or not self.enabled,
            ),
        )
        self._label_room = _label_height(canvas, self.label, self._look[].label)

    def _place(mut self, rect: Rectangle):
        self.rect = rect

    def _measure(
        self, mut canvas: Canvas, theme: _Theme
    ) raises -> Tuple[Float64, Float64]:
        """The size it prefers in `theme`: `_CONTROL_WIDTH` wide, half
        `control_height` tall beneath its label."""
        return _with_label(
            canvas,
            self.label,
            theme.label(self.label_style, None, disabled=False),
            (_CONTROL_WIDTH, theme.control_height / 2),
        )

    def fraction(self) -> Float64:
        """How far along it is, from 0 when empty to 1 when full."""
        if self.maximum == self.minimum:
            return 0.0
        return clamp(
            (self.value - self.minimum) / (self.maximum - self.minimum),
            0.0,
            1.0,
        )

    def _frame(self) -> Rectangle:
        return self.rect

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        _draw_label(
            canvas, rect, self.label, self._label_room, self._look[].label
        )
        # the ends inset by half the thickness, so round ends stay inside
        var inset = self._look[].track.stroke_thickness / 2
        var left = rect.left() + inset
        var right = rect.right() - inset
        var y = _below_label(self.rect, self._label_room).position.y
        with canvas._with_style(self._look[].track):
            canvas.draw(Line(Point(left, y), Point(right, y)))
        var fraction = self.fraction()
        if fraction > 0:
            var end = left + fraction * (right - left)
            with canvas._with_style(self._look[].active):
                canvas.draw(Line(Point(left, y), Point(end, y)))
