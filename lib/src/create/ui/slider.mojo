"""`Slider`: a handle dragged along a track to set a value."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location

from create._stop import _stop
from create.app import App
from create.geometry import Line, Rectangle
from create.input import Key
from std.math import ceil, clamp, floor, isfinite
from create.math import Number, Point, Vector
from create.drawing.style import _ResolvedStyle
from create.drawing import Canvas, Style, StrokeCap
from create.math import OptionalNumber
from ._pointer import _Clickable, _Pointer
from create.color.color_scheme import ColorScheme
from ._theme import _SliderLook, _Theme, _replace_look
from ._layout import _UNSIZED
from ._frame import _Framed, _pointer_in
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
    _blank_look_through_library,
    _look_through_library,
    _Looked,
    _update_through_library,
)


comptime _CONTROL_WIDTH = 200.0
"""How wide a slider or a text field prefers to be."""


struct Slider(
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
    """A handle on a track, dragged to set `value` between `minimum` and
    `maximum`: 0 and 1 unless given.

    ```mojo
    # In `__init__`, building the `volume` field:
    var volume = Slider(0.8, rect=Rectangle((0, 0), 240, 32))

    # In `update`:
    self.volume.update(app, canvas)
    canvas.draw(self.volume)
    if self.volume.just_changed():
        self.audio.set_volume(self.volume.value)
    ```

    Pressing anywhere in `rect` moves the handle there, and dragging moves
    it on, even once the pointer leaves `rect`. `step` rounds the value to
    multiples of it counted from `minimum`. Updating it stops the program
    when `step` isn't finite and more than 0, or when `minimum` or `maximum`
    isn't finite. A
    `value` outside `minimum` to `maximum` is drawn at the nearer end, and
    left as it is until dragged. `maximum` may be less than `minimum`, which
    runs the slider the other way.

    Each part is a shape drawn in a style of its own: `track` is a line
    across `rect`, so its stroke is the track's colour and thickness;
    `active_track` is the line from the start to the handle, over `track`,
    taking what it leaves unset from it; and `handle` is a rectangle, so its
    fill is its colour, its stroke its outline, and its `corner_radius` how
    round it is: half its size makes it round, and 0 square.

    The handle is `handle_size` wide and tall, or `handle_width` by
    `handle_height` when given both, such as a thin upright handle; half
    the `UI`'s `control_height` square unless given. Its centre runs from
    half its width inside the left end of `rect` to as far inside the right
    end, so the whole handle stays inside `rect`.

    A `label` is drawn above the track, at the top of `rect`, which then has
    to be taller by a line of text. A `UI` gives it that room.
    """

    comptime _KIND = 7
    """Its kind's number (see `_Kind`)."""

    var value: Float64
    """The value it sets. Set it to move the handle from the program."""
    var minimum: Float64
    """The value at the left end."""
    var maximum: Float64
    """The value at the right end."""
    var rect: Rectangle
    """Where it is, its label included: the track runs across the middle of
    what its label leaves, and a press anywhere there moves the handle. A turned `rect` turns the track, and the arrow
    nearest its turned direction steps it."""
    var step: OptionalNumber
    """What the value is rounded to a multiple of, from `minimum`; `None`
    for any value."""
    var track: Style
    """The line across `rect`: its stroke is the track's colour and
    thickness."""
    var active_track: Style
    """The line from the start to the handle, over `track`, taking what
    it leaves unset from it."""
    var handle: Style
    """The handle, a rectangle: its fill is its colour, its stroke its
    outline, and its `corner_radius` how round it is."""
    var handle_width: OptionalNumber
    """How wide the handle is; `None` for half the `control_height`."""
    var handle_height: OptionalNumber
    """How tall the handle is; `None` for half the `control_height`."""
    var label: String
    """Text drawn above it, at the top of `rect`: none when empty."""
    var label_style: Style
    """Its label's text, over what `ui.set_style(label=)` sets."""
    var enabled: Bool
    """Whether it reacts to the mouse. A disabled slider is faded."""
    var _pointer: _Pointer
    var _changed: Bool
    comptime _Look = _SliderLook
    var _look: ArcPointer[Self._Look]
    var _handle_size: Tuple[Float64, Float64]
    """The handle's width and height as last updated."""
    var _label_room: Float64
    """The room its label takes at the top of `rect`, as last updated."""

    def __init__(
        out self,
        value: Number,
        minimum: Number = 0,
        maximum: Number = 1,
        rect: Rectangle = _UNSIZED,
        *,
        step: OptionalNumber = None,
        track: Style = Style(),
        active_track: Style = Style(),
        handle: Style = Style(),
        handle_size: OptionalNumber = None,
        label: String = "",
        label_style: Style = Style(),
        enabled: Bool = True,
    ):
        """A slider whose handle is `handle_size` square, or half the
        `control_height` when not given."""
        self.value = Float64(value)
        self.minimum = Float64(minimum)
        self.maximum = Float64(maximum)
        self.rect = rect
        self.step = step._value
        self.track = track
        self.active_track = active_track
        self.handle = handle
        self.handle_width = handle_size._value
        self.handle_height = handle_size._value
        self.label = label
        self.label_style = label_style
        self.enabled = enabled
        self._pointer = _Pointer()
        self._changed = False
        self._look = _blank_look_through_library[Self]()
        self._handle_size = (0.0, 0.0)
        self._label_room = 0
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(
            _SliderLook(
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
                _ResolvedStyle(),
            )
        )

    def _settle_look(mut self):
        var theme = _Theme.default()
        self._look = ArcPointer(
            theme.slider(
                self.track,
                self.active_track,
                self.handle,
                self.label_style,
                hovered=False,
                dragging=False,
                disabled=not self.enabled,
            )
        )
        self._handle_size = self._handle_in(theme)

    def __init__(
        out self,
        value: Number,
        minimum: Number = 0,
        maximum: Number = 1,
        rect: Rectangle = _UNSIZED,
        *,
        handle_width: Number,
        handle_height: Number,
        step: OptionalNumber = None,
        track: Style = Style(),
        active_track: Style = Style(),
        handle: Style = Style(),
        label: String = "",
        label_style: Style = Style(),
        enabled: Bool = True,
    ):
        """A slider whose handle is `handle_width` wide and `handle_height`
        tall, such as a thin upright one."""
        self = Slider(
            value,
            minimum,
            maximum,
            rect,
            step=step,
            track=track,
            active_track=active_track,
            handle=handle,
            label=label,
            label_style=label_style,
            enabled=enabled,
        )
        self.handle_width = Float64(handle_width)
        self.handle_height = Float64(handle_height)
        self._handle_size = (Float64(handle_width), Float64(handle_height))

    def _handle_in(self, theme: _Theme) -> Tuple[Float64, Float64]:
        """The handle's width and height in `theme`: its own, or half the
        `control_height`."""
        var side = theme.control_height / 2
        return (
            self.handle_width.or_else(side),
            self.handle_height.or_else(side),
        )

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Read what the mouse did to it this frame, moving the handle while
        it is dragged, and work out its look: call it before drawing it.
        A `step` or a range it can't use stops the program.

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
        """`update` in `theme`, as a `UI` updates it; `free` is false when
        another widget is over it at the pointer, and `focus` is what the
        `UI`'s focus means for it, and `disabled` disables it as part of a
        disabled part of the `UI`, whatever its own `enabled`."""
        if self.step:
            _check_step("Slider", self.step.value(), at)
        if not (isfinite(self.minimum) and isfinite(self.maximum)):
            _stop(
                "Slider",
                String(
                    "minimum and maximum must be finite, got minimum=",
                    self.minimum,
                    ", maximum=",
                    self.maximum,
                ),
                at,
            )
        var enabled = self.enabled and not disabled
        self._label_room = _label_height(
            canvas,
            self.label,
            theme.label(self.label_style, None, disabled=False),
        )
        var pointer = _pointer_in(self.rect, app, canvas)
        self._pointer.update(
            app.input,
            self._control().contains(pointer),
            free=free,
            enabled=enabled,
        )
        _replace_look(
            self._look,
            theme.slider(
                self.track,
                self.active_track,
                self.handle,
                self.label_style,
                hovered=self._pointer.hovered,
                dragging=self._pointer.dragged,
                disabled=not enabled,
            ),
        )
        self._handle_size = self._handle_in(theme)
        self._changed = False
        if self._pointer.dragged:
            var ends = _slider_ends(self._control(), self._handle_size[0] / 2)
            var moved = _dragged_value(
                pointer.x,
                ends[0],
                ends[1],
                self.minimum,
                self.maximum,
                self.step,
            )
            if moved and moved.value() != self.value:
                self.value = moved.value()
                self._changed = True
        if enabled and (focus.keys or focus.push != Vector.ZERO):
            var towards_max = _step_along(self._axis(), app, focus)
            var keyed = _keyed_value(
                self.value,
                self.minimum,
                self.maximum,
                self.step,
                towards_max,
                home=focus.keys and app.input.just_pressed(Key.HOME),
                end=focus.keys and app.input.just_pressed(Key.END),
            )
            if keyed[1] != self.value:
                self.value = keyed[1]
                self._changed = True

    def _place(mut self, rect: Rectangle):
        self.rect = rect

    def _measure(
        self, mut canvas: Canvas, theme: _Theme
    ) raises -> Tuple[Float64, Float64]:
        """The size it prefers in `theme`: `_CONTROL_WIDTH` wide,
        `control_height` tall beneath its label."""
        return _with_label(
            canvas,
            self.label,
            theme.label(self.label_style, None, disabled=False),
            (_CONTROL_WIDTH, theme.control_height),
        )

    def _control(self) -> Rectangle:
        """Where it is beneath its label, in the frame where its rect is
        upright: the whole rect when it has no label."""
        return _below_label(self.rect, self._label_room)

    def just_changed(self) -> Bool:
        """Whether its last `update` changed `value`."""
        return self._changed

    def _pointer_state(self) -> _Pointer:
        return self._pointer

    def _axis(self) -> Vector:
        """The arrow that steps it towards its maximum: right, turned with
        its rect."""
        return _arrow_axis(self.rect, Vector.RIGHT)

    def _ring(self) -> Rectangle:
        """The shape its focus ring goes round: its handle."""
        return self._handle_rect()

    def _handle_rect(self) -> Rectangle:
        """Where the handle is drawn, in the frame where its rect is upright:
        a rectangle centred on the track at the value."""
        var rect = self._control()
        var width = self._handle_size[0]
        var ends = _slider_ends(rect, width / 2)
        var x = _handle_x(
            self.value, self.minimum, self.maximum, ends[0], ends[1]
        )
        return Rectangle(
            Point(x, rect.position.y),
            width,
            self._handle_size[1],
            corner_radius=self._look[].handle.corner_radius,
        )

    def _frame(self) -> Rectangle:
        return self.rect

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        _draw_label(
            canvas, rect, self.label, self._label_room, self._look[].label
        )
        var y = self._control().position.y
        var handle = self._handle_rect()
        # The track spans `rect`, its caps included: a line's round or
        # square cap reaches half its thickness past its end.
        var left = rect.left()
        var right = rect.right()
        ref track = self._look[].track
        if track.stroke_cap != StrokeCap.FLAT:
            left += track.stroke_thickness / 2
            right -= track.stroke_thickness / 2
        var handle_x = handle.position.x
        with canvas._with_style(track):
            canvas.draw(Line(Point(left, y), Point(right, y)))
        if handle_x > left:
            with canvas._with_style(self._look[].active):
                canvas.draw(Line(Point(left, y), Point(handle_x, y)))
        with canvas._with_style(self._look[].handle):
            canvas.draw(handle)


def _check_step(subject: StaticString, step: Float64, at: SourceLocation):
    """Stop the program on a `step` that a slider or a number field,
    `subject`, can't move by."""
    if not (step > 0 and isfinite(step)):  # NaN included
        _stop(
            subject,
            String("step must be finite and more than 0, got ", step),
            at,
        )


def _slider_ends(rect: Rectangle, inset: Float64) -> Tuple[Float64, Float64]:
    """Where a slider's handle centre runs from and to, left and right:
    across `rect`, inset by half the handle's width so it stays inside."""
    return (
        rect.position.x - rect.width / 2 + inset,
        rect.position.x + rect.width / 2 - inset,
    )


def _handle_x(
    value: Float64,
    minimum: Float64,
    maximum: Float64,
    left: Float64,
    right: Float64,
) -> Float64:
    """Where the handle's centre is for `value`: at the nearer end when it
    is out of range."""
    var t = 0.0
    if maximum != minimum:
        t = clamp((value - minimum) / (maximum - minimum), 0.0, 1.0)
    return left + t * (right - left)


def _dragged_value(
    pointer_x: Float64,
    left: Float64,
    right: Float64,
    minimum: Float64,
    maximum: Float64,
    step: OptionalNumber,
) -> Optional[Float64]:
    """The value a handle dragged to `pointer_x` sets, rounded to `step`;
    `None` when the track is too short or the range empty to set one."""
    if not right > left or maximum == minimum:
        return None
    var t = clamp((pointer_x - left) / (right - left), 0.0, 1.0)
    var value = minimum + t * (maximum - minimum)
    if step:
        var size = step.value()
        value = minimum + Float64(round((value - minimum) / size)) * size
        if (maximum - minimum) * (value - maximum) > 0:
            # a step past `maximum` comes back inside, towards `minimum`
            value -= size if maximum > minimum else -size
    return value


def _keyed_value(
    value: Float64,
    minimum: Float64,
    maximum: Float64,
    step: OptionalNumber,
    towards_max: Int,
    *,
    home: Bool,
    end: Bool,
) -> Tuple[Bool, Float64]:
    """A slider's value stepped by a key: one step towards `maximum` (1) or
    `minimum` (-1), or to an end for Home or End. A step is `step`, or a
    twentieth of the range. Whether the key acted, and the value it gives,
    kept inside the range."""
    if maximum == minimum:
        return (False, value)
    var size = step.value() if step else abs(maximum - minimum) / 20
    if maximum < minimum:
        size = -size  # steps count from `minimum` towards `maximum`
    var low = minimum if minimum < maximum else maximum
    var high = maximum if minimum < maximum else minimum
    # Steps land on the grid of steps counted from `minimum`, so they don't
    # gather floating-point error: 1.0 stepped down by 0.05 twice is 0.9,
    # not 0.8999999999999999.
    var steps_from_min = (value - minimum) / size
    var moved = value
    if towards_max != 0:
        # the next step along, so a value between two steps moves to the
        # one ahead of it rather than past it
        var nearest = Float64(round(steps_from_min))
        if abs(steps_from_min - nearest) < 1e-9:
            steps_from_min = nearest  # on a step, give or take error
        var next: Float64
        if towards_max > 0:
            next = floor(steps_from_min) + 1
        else:
            next = ceil(steps_from_min) - 1
        moved = minimum + next * size
    elif home:
        moved = minimum
    elif end:
        moved = maximum
    if moved == value:
        return (False, value)
    return (True, low if moved < low else (high if moved > high else moved))
