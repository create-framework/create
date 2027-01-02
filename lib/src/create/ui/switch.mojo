"""`Switch`: a setting turned on or off, drawn as a handle in a track, with
text beside it."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location
from create.app import App
from create.geometry import Rectangle
from create.math import Point
from create.drawing.style import _ResolvedStyle
from create.drawing import Canvas, Style, Text
from ._frame import _Framed, _upright
from ._pointer import _Clickable, _Pointer
from .checkbox import _TEXT_GAP
from create.color.color_scheme import ColorScheme
from ._theme import (
    _SwitchLook,
    _Theme,
    _SWITCH_TRACK_WIDTH,
    _SWITCH_TRACK_HEIGHT,
    _replace_look,
)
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


comptime _TRACK_WIDTH = _SWITCH_TRACK_WIDTH
comptime _TRACK_HEIGHT = _SWITCH_TRACK_HEIGHT


struct Switch(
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
    """A setting that is on or off and applies at once, such as music or
    full screen: a track against the left edge of a rectangle, its handle
    at the right end while `on`, with text beside it. A click anywhere in
    the rectangle turns it over.

    ```mojo
    # In `__init__`, building the `music` field:
    var music = Switch("Music", Rectangle((0, 0), 200, 32), on=True)

    # In `update`:
    self.music.update(app, canvas)
    canvas.draw(self.music)
    if self.music.just_changed():
        self.audio.set_volume(1.0 if self.music.on else 0.0)
    ```

    A switch and a checkbox do the same job. A switch reads as a setting
    that takes effect the moment it is turned, and a checkbox as a choice
    made before something else happens, such as a box ticked in a form.

    Each part is a shape drawn in a style of its own: `track` is a
    rectangle, its outline and fill drawn while off, rounded as the
    controls are; `on_track` is the same rectangle while on, taking what it
    leaves unset from `track`; `handle` is a square in it, larger while on,
    so its fill is its colour and its `corner_radius` how round it is; and
    `text_style` is the text's. Unless styled, the handle is rounded as much
    less than the track as it sits inside it, so a track rounded into a
    pill, `corner_radius=12`, holds a round handle.
    """

    comptime _KIND = 2
    """Its kind's number (see `_Kind`)."""

    var text: String
    """The text beside the track."""
    var rect: Rectangle
    """Where it is: the track against its left edge, and the area a click
    turns it over in. A turned `rect` turns it, its text included."""
    var on: Bool
    """Whether it is on. Set it to turn it from the program."""
    var track: Style
    """The track while off, a rectangle rounded as the controls are."""
    var on_track: Style
    """The track while on, taking what it leaves unset from `track`."""
    var handle: Style
    """The handle, a square in the track: its fill is its colour, and
    its `corner_radius` how round it is."""
    var text_style: Style
    """The text beside the track."""
    var enabled: Bool
    """Whether it reacts to the mouse. A disabled switch is faded."""
    var _pointer: _Pointer
    var _changed: Bool
    comptime _Look = _SwitchLook
    var _look: ArcPointer[Self._Look]

    def __init__(
        out self,
        text: String,
        rect: Rectangle = _UNSIZED,
        *,
        on: Bool = False,
        track: Style = Style(),
        on_track: Style = Style(),
        handle: Style = Style(),
        text_style: Style = Style(),
        enabled: Bool = True,
    ):
        self.text = text
        self.rect = rect
        self.on = on
        self.track = track
        self.on_track = on_track
        self.handle = handle
        self.text_style = text_style
        self.enabled = enabled
        self._pointer = _Pointer()
        self._changed = False
        self._look = _blank_look_through_library[Self]()
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(
            _SwitchLook(
                _ResolvedStyle(), _ResolvedStyle(), 0.0, _ResolvedStyle()
            )
        )

    def _settle_look(mut self):
        self._look = ArcPointer(
            _Theme.default().switch(
                self.track,
                self.on_track,
                self.handle,
                self.text_style,
                on=self.on,
                hovered=False,
                pressed=False,
                disabled=not self.enabled,
            )
        )

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Read what the mouse did to it this frame, turning it over on a
        click, and work out its look: call it before drawing it.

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
            self.on = not self.on
        _replace_look(
            self._look,
            theme.switch(
                self.track,
                self.on_track,
                self.handle,
                self.text_style,
                on=self.on,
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
        """The size it prefers in `theme`: its track, the gap, and its text,
        `control_height` tall."""
        var look = theme.switch(
            self.track,
            self.on_track,
            self.handle,
            self.text_style,
            on=self.on,
            hovered=False,
            pressed=False,
            disabled=False,
        )
        var width = _measure(canvas, self.text, look.text)
        return (_TRACK_WIDTH + _TEXT_GAP + width, theme.control_height)

    def _ring(self) -> Rectangle:
        """The shape its focus ring goes round: its track."""
        return _switch_track(
            _upright(self.rect), self._look[].track.corner_radius
        )

    def just_changed(self) -> Bool:
        """Whether its last `update` turned it over."""
        return self._changed

    def _pointer_state(self) -> _Pointer:
        return self._pointer

    def _frame(self) -> Rectangle:
        return self.rect

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        var track = _switch_track(rect, self._look[].track.corner_radius)
        # the handle sits in the end it is turned to, as far from the
        # track's end as from its top and bottom
        var inset = _TRACK_HEIGHT / 2
        var x = track.left() + inset
        if self.on:
            x = track.right() - inset
        var size = self._look[].handle_size
        var text_at = Point(
            rect.left() + _TRACK_WIDTH + _TEXT_GAP, rect.position.y
        )
        with canvas._with_style(self._look[].track):
            canvas.draw(track)
        with canvas._with_style(self._look[].handle):
            canvas.draw(
                Rectangle(
                    Point(x, track.position.y),
                    size,
                    size,
                    corner_radius=self._look[].handle.corner_radius,
                )
            )
        with canvas._with_style(self._look[].text):
            canvas.draw(Text(self.text, text_at))


def _switch_track(rect: Rectangle, corner_radius: Float64) -> Rectangle:
    """A switch's track: against the left edge of `rect`, centred on it
    from top to bottom, rounded by `corner_radius`."""
    return Rectangle(
        Point(rect.left() + _TRACK_WIDTH / 2, rect.position.y),
        _TRACK_WIDTH,
        _TRACK_HEIGHT,
        corner_radius=corner_radius,
    )
