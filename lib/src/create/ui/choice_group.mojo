"""`ChoiceGroup`: one of a few options, all shown, each a circle with its
text."""

from std.memory import ArcPointer
from std.reflection import SourceLocation, call_location
from create.app import App
from create.geometry import Circle, Line, Rectangle
from create.math import Point, Vector
from create.drawing.style import _ResolvedStyle
from create.drawing import Canvas, Style, Text
from ._frame import _Framed, _pointer_in
from ._pointer import _Clickable, _Pointer
from .checkbox import _TEXT_GAP
from create.color.color_scheme import ColorScheme
from ._theme import _ChoiceGroupLook, _Theme
from ._layout import _UNSIZED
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
    _blank_look_through_library,
    _look_through_library,
    _Looked,
    _update_through_library,
)


comptime _CIRCLE_RADIUS = 10.0
"""How big an option's circle is."""


struct ChoiceGroup(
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
    """A few options, one under the other, of which one is chosen: each a
    circle with its text, the chosen one's circle with a dot in it. Other
    toolkits call these radio buttons.

    ```mojo
    # In `__init__`, building the `difficulty` field:
    var difficulty = ChoiceGroup(
        ["Easy", "Normal", "Hard"], Rectangle((0, 0), 200, 120), selected=1
    )

    # In `update`:
    self.difficulty.update(app, canvas)
    canvas.draw(self.difficulty)
    if self.difficulty.just_changed():
        self.start_level(self.difficulty.selected)
    ```

    A click on an option chooses it. In a `UI`, the up and down arrows, or
    left and right on a gamepad, move the choice while it has focus. Each
    option takes an equal share of its rectangle's height, the first at the
    top. A `Dropdown` suits a longer list, and a column of `Checkbox`es
    suits choosing several.

    Each part is a shape drawn in a style of its own: `circle` is each
    option's circle, an outline unless its style fills it;
    `selected_circle` is the chosen option's, taking what it leaves unset
    from `circle`; `dot` is a point in the chosen circle, so its stroke is
    its colour and its `stroke_thickness` its diameter; and `text_style` is
    the options' text. A `label` is drawn above the options, at the top of
    `rect`, and a `UI` gives it the room that takes.
    """

    comptime _KIND = 3
    """Its kind's number (see `_Kind`)."""

    var options: List[String]
    """The options' text, the first at the top."""
    var rect: Rectangle
    """Where it is, its label included: the options share the height its
    label leaves, their circles against
    its left edge. A turned `rect` turns it, its text included."""
    var selected: Int
    """Which option is chosen, counted from 0 at the top. Set it to choose
    one from the program; outside the options, none is."""
    var circle: Style
    """Each option's circle: an outline unless its style fills it."""
    var selected_circle: Style
    """The chosen option's circle, taking what it leaves unset from
    `circle`."""
    var dot: Style
    """The dot in the chosen circle, a point: its stroke is its colour,
    and its `stroke_thickness` its diameter."""
    var text_style: Style
    """The options' text."""
    var label: String
    """Text drawn above it, at the top of `rect`: none when empty."""
    var label_style: Style
    """Its label's text, over what `ui.set_style(label=)` sets."""
    var enabled: Bool
    """Whether it reacts to the mouse. A disabled group is faded."""
    var _pointer: _Pointer
    var _pressed_option: Int
    """The option the mouse was pressed on, so a click chooses only where
    it was both pressed and let go."""
    var _hovered_option: Int
    """The option under the pointer, or -1."""
    var _changed: Bool
    comptime _Look = _ChoiceGroupLook
    var _look: ArcPointer[Self._Look]
    var _label_room: Float64
    """The room its label takes at the top of `rect`, as last updated."""

    def __init__(
        out self,
        var options: List[String],
        rect: Rectangle = _UNSIZED,
        *,
        selected: Int = 0,
        circle: Style = Style(),
        selected_circle: Style = Style(),
        dot: Style = Style(),
        text_style: Style = Style(),
        label: String = "",
        label_style: Style = Style(),
        enabled: Bool = True,
    ):
        self.options = options^
        self.rect = rect
        self.selected = selected
        self.circle = circle
        self.selected_circle = selected_circle
        self.dot = dot
        self.text_style = text_style
        self.label = label
        self.label_style = label_style
        self.enabled = enabled
        self._label_room = 0
        self._pointer = _Pointer()
        self._pressed_option = -1
        self._hovered_option = -1
        self._changed = False
        self._look = _blank_look_through_library[Self]()
        _look_through_library(self)

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        return ArcPointer(
            _ChoiceGroupLook(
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
            _Theme.default().choice_group(
                self.circle,
                self.selected_circle,
                self.dot,
                self.text_style,
                self.label_style,
                hovered=False,
                pressed=False,
                disabled=not self.enabled,
            )
        )

    @always_inline
    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        """Read what the mouse did to it this frame, choosing the option
        clicked, and work out its look: call it before drawing it.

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
        self._pointer.update(
            app.input,
            self._control().contains(pointer),
            free=free,
            enabled=enabled,
        )
        var under = -1
        if self._pointer.hovered:
            under = self._option_at(pointer)
        self._hovered_option = under
        if self._pointer.just_pressed:
            self._pressed_option = under
        var before = self.selected
        if (
            self._pointer.just_released
            and under >= 0
            and under == self._pressed_option
        ):
            self.selected = under
        if enabled and self.options:
            # down moves the choice to the option below, up to the one
            # above, turned with its rect; a gamepad does so with right and
            # left
            var by = _step_along(
                self._axis(), app, focus, push_axis=self._push_axis()
            )
            if by != 0:
                var last = len(self.options) - 1
                if self.selected < 0 or self.selected > last:
                    self.selected = 0 if by > 0 else last
                else:
                    self.selected = min(max(self.selected + by, 0), last)
        self._changed = self.selected != before
        self._look = ArcPointer(
            theme.choice_group(
                self.circle,
                self.selected_circle,
                self.dot,
                self.text_style,
                self.label_style,
                hovered=self._pointer.hovered,
                pressed=self._pointer.looks_pressed(),
                disabled=not enabled,
            )
        )

    def _place(mut self, rect: Rectangle):
        self.rect = rect

    def _measure(
        self, mut canvas: Canvas, theme: _Theme
    ) raises -> Tuple[Float64, Float64]:
        """The size it prefers in `theme`: its circles, the gap, and its
        widest option, and `control_height` for each option beneath its label.
        """
        var look = theme.choice_group(
            self.circle,
            self.selected_circle,
            self.dot,
            self.text_style,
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
                2 * _CIRCLE_RADIUS + _TEXT_GAP + widest,
                theme.control_height * Float64(len(self.options)),
            ),
        )

    def _control(self) -> Rectangle:
        """Where it is beneath its label, in the frame where its rect is
        upright: the whole rect when it has no label."""
        return _below_label(self.rect, self._label_room)

    def _axis(self) -> Vector:
        """The arrow that moves the choice to the next option: down, turned
        with its rect."""
        return _arrow_axis(self.rect, Vector.DOWN)

    def _push_axis(self) -> Vector:
        """The push on a gamepad that moves the choice to the next option:
        right, so that up and down move focus on past the group; or, when its
        rect is turned so its options run across, the way they run."""
        var axis = self._axis()
        return axis if axis.x != 0 else Vector.RIGHT

    def _option_height(self) -> Float64:
        """How tall each option is: an equal share of the height beneath its
        label."""
        if not self.options:
            return 0.0
        return self._control().height / Float64(len(self.options))

    def _option_at(self, point: Point) -> Int:
        """The option `point`, in the frame where its rect is upright, is on,
        by height, or -1 off them all. The rect's bottom edge, which counts as
        inside it, is the last option's."""
        var height = self._option_height()
        if height <= 0:
            return -1
        var rect = self._control()
        if point.y > rect.top() or point.y < rect.bottom():
            return -1
        return min(Int((rect.top() - point.y) / height), len(self.options) - 1)

    def _circle_at(self, option: Int) -> Circle:
        """The circle of the option counted `option` from the top, in the
        frame where its rect is upright."""
        var rect = self._control()
        var y = rect.top() - (Float64(option) + 0.5) * self._option_height()
        return Circle(Point(rect.left() + _CIRCLE_RADIUS, y), _CIRCLE_RADIUS)

    def _ring(self) -> Circle:
        """The shape its focus ring goes round: the chosen option's circle,
        or the first's when none is chosen."""
        var option = 0
        if self.selected >= 0 and self.selected < len(self.options):
            option = self.selected
        return self._circle_at(option)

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

    def _frame(self) -> Rectangle:
        return self.rect

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        _draw_label(
            canvas, rect, self.label, self._label_room, self._look[].label
        )
        var text_x = rect.left() + 2 * _CIRCLE_RADIUS + _TEXT_GAP
        for i in range(len(self.options)):
            var circle = self._circle_at(i)
            if i == self._hovered_option:
                # a halo behind the option under the pointer
                with canvas._with_style(self._look[].halo):
                    canvas.draw(Circle(circle.position, 2 * _CIRCLE_RADIUS))
            if i == self.selected:
                with canvas._with_style(self._look[].selected_circle):
                    canvas.draw(circle)
                with canvas._with_style(self._look[].dot):
                    canvas.draw(Line(circle.position, circle.position))
            else:
                with canvas._with_style(self._look[].circle):
                    canvas.draw(circle)
            with canvas._with_style(self._look[].text):
                canvas.draw(
                    Text(
                        self.options[i],
                        Point(text_x, circle.position.y),
                    )
                )
