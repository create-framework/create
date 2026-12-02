"""`Switch`: a setting turned on or off, drawn as a handle in a track, with
text beside it."""

from create.app import Context
from create.geometry import Rectangle
from create.math import Point
from create.render import Canvas, Style, Text
from ._frame import _frame_transform, _turned, _upright
from ._pointer import _Pointer
from .checkbox import _TEXT_GAP
from create.color.color_scheme import ColorScheme
from ._theme import (
    _SwitchLook,
    _Theme,
    _SWITCH_TRACK_WIDTH,
    _SWITCH_TRACK_HEIGHT,
)
from ._layout import _UNSIZED
from .text_field import _measure
from ._navigation import _Focus
from .clickable import Clickable
from .widget import Widget


comptime _TRACK_WIDTH = _SWITCH_TRACK_WIDTH
comptime _TRACK_HEIGHT = _SWITCH_TRACK_HEIGHT


struct Switch(Clickable, Copyable, Movable, Widget):
    """A setting that is on or off and applies at once, such as music or
    full screen: a track against the left edge of a rectangle, its handle
    at the right end while `on`, with text beside it. A click anywhere in
    the rectangle turns it over.

    ```mojo
    # In `create`, building the `music` field:
    var music = Switch("Music", Rectangle((0, 0), 200, 32), on=True)

    # In `update`:
    self.music.update(context, canvas)
    canvas.draw(self.music)
    if self.music.changed():
        self.audio.volume(1.0 if self.music.on else 0.0)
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
    var _activated: Bool
    var _changed: Bool
    var _look: _SwitchLook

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
        self._activated = False
        self._changed = False
        self._look = _Theme.default().switch(
            track,
            on_track,
            handle,
            text_style,
            on=on,
            hovered=False,
            pressed=False,
            disabled=not enabled,
        )

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        """Read what the mouse did to it this frame, turning it over on a
        click, and work out its look: call it before drawing it.

        It is drawn in the canvas's colours,
        `canvas.colors()`."""
        self._update(
            context, canvas, _Theme.default(canvas.colors()), free=True
        )

    def _update(
        mut self,
        mut context: Context,
        mut canvas: Canvas,
        theme: _Theme,
        *,
        free: Bool,
        focus: _Focus = _Focus.standalone(),
        disabled: Bool = False,
    ) raises:
        """`update` in `theme`, as a `UI` updates it; `free` is false when
        another widget is over it at the pointer, and `focus` is what the
        `UI`'s focus means for it, and `disabled` disables it as part of a
        disabled part of the `UI`, whatever its own `enabled`."""
        var enabled = self.enabled and not disabled
        var pointer = canvas.to_local(context.mouse.position)
        self._pointer.update(
            context.mouse,
            self.rect.contains(pointer),
            free=free,
            enabled=enabled,
        )
        self._activated = focus.activated and enabled
        self._changed = self._pointer.released or self._activated
        if self._changed:
            self.on = not self.on
        self._look = theme.switch(
            self.track,
            self.on_track,
            self.handle,
            self.text_style,
            on=self.on,
            hovered=self._pointer.hovered,
            pressed=self._pointer.looks_pressed(),
            disabled=not enabled,
        )

    def _measure(
        self, mut canvas: Canvas, theme: _Theme
    ) raises -> Tuple[Float64, Float64]:
        """The size it prefers in `theme`: its track, the gap and its text,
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
        return _turned(
            self.rect,
            _switch_track(_upright(self.rect), self._look.track.corner_radius),
        )

    def changed(self) -> Bool:
        """Whether its last `update` turned it over."""
        return self._changed

    def hovered(self) -> Bool:
        """Whether the pointer is over it, as of its last `update`."""
        return self._pointer.hovered

    def pressed(self) -> Bool:
        """Whether the left button went down over it this frame."""
        return self._pointer.pressed

    def down(self) -> Bool:
        """Whether it is held: pressed on it, and the button not let go
        since, wherever the pointer has moved."""
        return self._pointer.held

    def released(self) -> Bool:
        """Whether it was clicked this frame: let go over it after being
        pressed on it, or, in a `UI`, pressed with Enter, Space or a
        gamepad's south button while it has focus."""
        return self._pointer.released or self._activated

    def draw_to(self, mut canvas: Canvas):
        var rect = _upright(self.rect)
        var track = _switch_track(rect, self._look.track.corner_radius)
        # the handle sits in the end it is turned to, as far from the
        # track's end as from its top and bottom
        var inset = _TRACK_HEIGHT / 2
        var x = track.left() + inset
        if self.on:
            x = track.right() - inset
        var size = self._look.handle_size
        var text_at = Point(
            rect.left() + _TRACK_WIDTH + _TEXT_GAP, rect.position.y
        )
        with canvas.transform(_frame_transform(self.rect)):
            with canvas._with_style(self._look.track):
                canvas.draw(track)
            with canvas._with_style(self._look.handle):
                canvas.draw(
                    Rectangle(
                        Point(x, track.position.y),
                        size,
                        size,
                        corner_radius=self._look.handle.corner_radius,
                    )
                )
            with canvas._with_style(self._look.text):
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
