"""Internal: `_Theme`, everything that decides how a widget looks, and the
looks it resolves for each kind of widget.

A widget's look depends on the colours, the `ui.set_style` styles, the settings,
and the surface it sits on, and on its state: hovered, pressed, dragged,
focused, or disabled. `_Theme` holds the first four as one value, and each of
its widget methods turns a widget's own styles and state into the resolved
styles its parts are drawn in. So a look needs no `UI` to be worked out: a
`UI` builds its theme with `UI._theme()`, and a widget on its own draws in
`_Theme.default()`.
"""

from std.memory import ArcPointer

from create._native import layout_of
from create.color import Color
from std.math import clamp
from create.math import Vector
from create.text import Font, FontWeight
from create.drawing import StrokeAlign, StrokeCap, StrokeDash, Style
from create.geometry import Align
from create.drawing.style import _ResolvedStyle
from create.color.color_scheme import ColorScheme, _readable_on
from create.color.color_role import ColorRole
from .focus_ring import FocusRing
from .state_layers import StateLayers


comptime _CORNER_RADIUS = 4.0
"""The `corner_radius` setting unless set: how round the controls are.
Panels and popups are rounded twice as much."""

comptime _CHECKBOX_CORNER_LIMIT = 4.5
"""The most a checkbox's box is rounded: a quarter of its 18 units, so it
stays a box at any `corner_radius`."""

comptime _SWITCH_TRACK_WIDTH = 44.0
"""How wide a switch's track is."""

comptime _SWITCH_TRACK_HEIGHT = 24.0
"""How tall a switch's track is."""

comptime _SWITCH_HANDLE_ON = 18.0
"""How big a switch's square handle is while on."""

comptime _SWITCH_HANDLE_OFF = 14.0
"""How big a switch's square handle is while off."""

comptime _TRACK_THICKNESS = 6.0
"""How thick a slider's and a progress bar's tracks are, so the two match
side by side."""

comptime _SPACING = 8.0
"""The `spacing` setting unless set."""

comptime _CONTROL_HEIGHT = 40.0
"""The `control_height` setting unless set."""

comptime _PRESSED_SHADOW = Color(0, 0, 0, 45)
"""The inset shadow a pressed filled or tonal button is drawn with."""


struct _Styles(Copyable, Movable):
    """What `ui.set_style` sets for every widget of a kind: each widget's own style
    sits over these. One for each kind of part, read by its constant:
    `styles[_Styles.SLIDER_TRACK]`.

    The styles are kept in a list so that a program compiles a `Style`'s
    construction and destruction once. A field for each part would compile
    them once for every part, which adds about four seconds to the build of
    every program that uses a widget."""

    comptime BUTTON = 0
    comptime LABEL = 1
    comptime PANEL = 2
    comptime SLIDER_TRACK = 3
    comptime SLIDER_ACTIVE_TRACK = 4
    comptime SLIDER_HANDLE = 5
    comptime CHECKBOX_BOX = 6
    comptime CHECKBOX_CHECKED_BOX = 7
    comptime CHECKBOX_TICK = 8
    comptime CHECKBOX_TEXT_STYLE = 9
    comptime TEXT_FIELD_CONTAINER = 10
    comptime TEXT_FIELD_FOCUSED = 11
    comptime TEXT_FIELD_TEXT_STYLE = 12
    comptime TEXT_FIELD_PLACEHOLDER_STYLE = 13
    comptime TEXT_FIELD_CARET = 14
    comptime TEXT_FIELD_SELECTION = 15
    comptime SCROLL_AREA_TRACK = 16
    comptime SCROLL_AREA_THUMB = 17
    comptime PROGRESS_BAR_TRACK = 18
    comptime PROGRESS_BAR_ACTIVE_TRACK = 19
    comptime SWITCH_TRACK = 20
    comptime SWITCH_ON_TRACK = 21
    comptime SWITCH_HANDLE = 22
    comptime SWITCH_TEXT_STYLE = 23
    comptime CHOICE_GROUP_CIRCLE = 24
    comptime CHOICE_GROUP_SELECTED_CIRCLE = 25
    comptime CHOICE_GROUP_DOT = 26
    comptime CHOICE_GROUP_TEXT_STYLE = 27
    comptime TABS_TAB = 28
    comptime TABS_SELECTED_TAB = 29
    comptime TABS_INDICATOR = 30
    comptime TABS_DIVIDER = 31
    comptime NUMBER_FIELD_CONTAINER = 32
    comptime NUMBER_FIELD_TEXT_STYLE = 33
    comptime NUMBER_FIELD_BUTTONS = 34
    comptime DROPDOWN_CONTAINER = 35
    comptime DROPDOWN_TEXT_STYLE = 36
    comptime DROPDOWN_LIST = 37
    comptime DROPDOWN_ITEM_STYLE = 38
    comptime TOOLTIP = 39
    comptime PICTURE = 40
    comptime COUNT = 41
    """How many parts there are."""

    var _all: List[Style]

    def __init__(out self):
        self._all = List[Style](length=Self.COUNT, fill=Style())

    def __init__(out self, *, var _all: List[Style]):
        self._all = _all^

    def __getitem__(ref self, part: Int) -> ref[self._all[0]] Style:
        return self._all[part]


@fieldwise_init
struct _ButtonLook(Copyable, Movable):
    """A button's parts, resolved for its state."""

    var body: Optional[_ResolvedStyle]
    """Its shape's style, or `None` when it paints neither fill nor
    stroke."""
    var layer: Optional[_ResolvedStyle]
    """A translucent layer over its shape, for a hovered or pressed button
    with no solid fill to step."""
    var text: _ResolvedStyle
    """Its text's style, centred."""
    var corner_radius: Float64
    """Its shape's corner radius."""


@fieldwise_init
struct _PanelLook(Copyable, Movable):
    """A panel's style, and what the widgets on it sit on."""

    var style: _ResolvedStyle
    var surface: Color
    """The colour the widgets on it sit on: its fill, or what is beneath a
    panel with none."""
    var content: Color
    """The colour for text on it."""


@fieldwise_init
struct _SliderLook(Copyable, Movable):
    """A slider's parts, resolved for its state: two lines and the handle,
    a rectangle."""

    var track: _ResolvedStyle
    var active: _ResolvedStyle
    var handle: _ResolvedStyle
    var label: _ResolvedStyle
    """The style of the label above it."""


@fieldwise_init
struct _ProgressBarLook(Copyable, Movable):
    """A progress bar's parts, resolved: two lines."""

    var track: _ResolvedStyle
    var active: _ResolvedStyle
    var label: _ResolvedStyle
    """The style of the label above it."""


@fieldwise_init
struct _SwitchLook(Copyable, Movable):
    """A switch's parts, resolved for its state: the track and the handle
    are rectangles."""

    var track: _ResolvedStyle
    var handle: _ResolvedStyle
    var handle_size: Float64
    """How big the square handle is."""
    var text: _ResolvedStyle
    """Its text's style, aligned left."""


@fieldwise_init
struct _ChoiceGroupLook(Copyable, Movable):
    """A choice group's parts, resolved for its state. The dot is a point,
    and the halo is drawn behind the option under the pointer."""

    var circle: _ResolvedStyle
    var selected_circle: _ResolvedStyle
    var dot: _ResolvedStyle
    var text: _ResolvedStyle
    """Its options' style, aligned left."""
    var halo: _ResolvedStyle
    var label: _ResolvedStyle
    """The style of the label above it."""


@fieldwise_init
struct _TabsLook(Copyable, Movable):
    """Tabs' parts, resolved for their state: each tab's shape and its
    text, the selected one's, the indicator beneath it, and the layer over
    the tab under the pointer."""

    var tab: _ResolvedStyle
    var selected_tab: _ResolvedStyle
    var text: _ResolvedStyle
    var selected_text: _ResolvedStyle
    var indicator: _ResolvedStyle
    var divider: _ResolvedStyle
    var layer: _ResolvedStyle


@fieldwise_init
struct _DropdownLook(Copyable, Movable):
    """A dropdown's parts, resolved for its state: its box, the text and
    chevron on it, its open list, the items' text, the layer over the item
    under the pointer, and the list's thumb."""

    var container: _ResolvedStyle
    var text: _ResolvedStyle
    var chevron: _ResolvedStyle
    var list: _ResolvedStyle
    var item_text: _ResolvedStyle
    var selected_text: _ResolvedStyle
    var layer: _ResolvedStyle
    var thumb: _ResolvedStyle
    var label: _ResolvedStyle
    """The style of the label above it."""


@fieldwise_init
struct _TooltipLook(Copyable, Movable):
    """A tooltip's box and its text."""

    var box: _ResolvedStyle
    var text: _ResolvedStyle


@fieldwise_init
struct _ScrollAreaLook(Copyable, Movable):
    """A scroll area's bar, resolved for its state: two lines."""

    var track: _ResolvedStyle
    var thumb: _ResolvedStyle


@fieldwise_init
struct _CheckboxLook(Copyable, Movable):
    """A checkbox's parts, resolved for its state."""

    var box: _ResolvedStyle
    var tick: _ResolvedStyle
    var text: _ResolvedStyle
    """Its label's style, aligned left."""
    var halo: _ResolvedStyle
    """The circle behind its box while hovered or pressed, as a choice
    group's option has; transparent otherwise."""


@fieldwise_init
struct _TextFieldLook(Copyable, Movable):
    """A text field's parts, resolved for its state."""

    var container: _ResolvedStyle
    var typed: _ResolvedStyle
    """The typed text's style."""
    var hint: _ResolvedStyle
    """The placeholder's style."""
    var selection: _ResolvedStyle
    var caret: _ResolvedStyle
    var label: _ResolvedStyle
    """The style of the label above it."""


def _replace_look[
    T: Copyable & Deinitable
](mut look: ArcPointer[T], var value: T):
    """Make `look` hold `value`, as a widget's `_update` does every frame:
    written into its cell when no copy of the widget shares it, so the
    update allocates nothing, and into a new cell otherwise, so a copy keeps
    the look it had."""
    if look.count() == 1:
        look[] = value^
    else:
        look = ArcPointer(value^)


comptime _LOOKS_LAYOUT = layout_of[
    _ButtonLook,
    _PanelLook,
    _SliderLook,
    _ProgressBarLook,
    _SwitchLook,
    _ChoiceGroupLook,
    _TabsLook,
    _DropdownLook,
    _TooltipLook,
    _ScrollAreaLook,
    _CheckboxLook,
    _TextFieldLook,
    _ResolvedStyle,
    _Styles,
]()
"""The sizes of every widget's look, and of the styles a look is resolved
from, as one number: what a widget's layout is carried on from where it
crosses. A widget holds its look behind an `ArcPointer`, so the widget's
own size leaves the look out, though the library writes it."""


@fieldwise_init
struct _Theme(Copyable, Movable):
    """Everything that decides how a widget looks but its own style and
    state: the colours, the `ui.set_style` styles, the settings, and the
    surface it sits on with the colour for text there."""

    var colors: ColorScheme
    var styles: ArcPointer[_Styles]
    """What `ui.set_style` sets, shared rather than copied: the styles are
    large, and a theme is copied for every panel and widget a `UI`
    updates."""
    var font: Optional[Font]
    """The font of every widget's text but one whose style names its own:
    the `UI`'s, or else the canvas's, and `None` for the packaged Noto
    Sans."""
    var corner_radius: Float64
    var spacing: Float64
    var control_height: Float64
    var state_layers: StateLayers
    var focus_ring: FocusRing
    var surface: Color
    """What the widgets sit on: the innermost panel's fill, or the colours'
    `surface`."""
    var content: Color
    """The colour for text here: the innermost panel's, or the colours'
    `on_surface`."""

    @staticmethod
    def default(
        colors: ColorScheme = ColorScheme.light(),
        font: Optional[Font] = None,
    ) -> Self:
        """`colors`, the light ones unless given, `font`, and the settings'
        defaults, outside any panel: what a widget is drawn in on its own.
        """
        return Self(
            colors=colors,
            styles=ArcPointer(_Styles()),
            font=font,
            corner_radius=_CORNER_RADIUS,
            spacing=_SPACING,
            control_height=_CONTROL_HEIGHT,
            state_layers=StateLayers(),
            focus_ring=FocusRing(),
            surface=colors.surface,
            content=colors.on_surface,
        )

    def container_radius(self) -> Float64:
        """How round a panel or a popup is unless styled: twice the
        controls' `corner_radius`, so a rounded control inside one sits
        well in its corner."""
        return 2 * self.corner_radius

    def _body_text(self) -> Style:
        """The text of labels, checkboxes, and text fields, unless
        styled."""
        return Style(
            font=self.font, font_size=16, font_weight=FontWeight.REGULAR
        )

    def _label_text(self) -> Style:
        """The text on buttons and tabs, unless styled: as large as the
        body text beside them, and set apart by its weight."""
        return Style(
            font=self.font, font_size=16, font_weight=FontWeight.MEDIUM
        )

    def _step(self, hovered: Bool, pressed: Bool) -> Float64:
        """How far a hovered or pressed widget's lightness steps: 0 when
        neither."""
        if pressed:
            return self.state_layers.pressed
        if hovered:
            return self.state_layers.hovered
        return 0.0

    def button(
        self,
        call: Style,
        height: Float64,
        *,
        hovered: Bool,
        pressed: Bool,
        disabled: Bool,
    ) -> _ButtonLook:
        """A button `height` tall, styled `call`, in its state."""
        var colors = self.colors
        var look = call.over(self.styles[][_Styles.BUTTON]).over(
            _BUTTON_FILLED.over(self._label_text())
        )
        var resolved = _ResolvedStyle()
        resolved.apply(look, self.colors)
        if disabled:
            # Material's disabled look: everything in the text colour,
            # faded, whatever its style
            var states = self.state_layers
            resolved.text_color = _faded(
                colors.on_surface, states.disabled_content
            )
            if _fills(resolved):
                resolved.fill_color = _faded(
                    colors.on_surface, states.disabled_container
                )
                resolved.fill_source = None
            if resolved.stroke_enabled:
                resolved.stroke_color = _faded(
                    colors.on_surface, states.disabled_container
                )
        var radius = look.corner_radius().or_else(self.corner_radius)
        # a hovered or pressed button steps its fill's lightness towards its
        # text
        var step = self._step(hovered, pressed)
        var solid = _fills(resolved) and not resolved.fill_source
        if step > 0 and solid:
            resolved.fill_color = _stepped(
                resolved.fill_color, resolved.text_color, step
            )
        var body: Optional[_ResolvedStyle] = None
        if _fills(resolved) or resolved.stroke_enabled:
            var shape = resolved
            if pressed and _fills(resolved):
                # pressed in: a soft shadow along the inside of the top edge
                shape.shadow_color = _PRESSED_SHADOW
                shape.shadow_offset = Vector(0, -2)
                shape.shadow_blur = 4
                shape.shadow_spread = 0
                shape.shadow_inset = True
                shape.shadow_enabled = True
            body = shape
        var layer: Optional[_ResolvedStyle] = None
        if step > 0 and not solid:
            # no solid fill to step: a layer of the text colour, as strong as
            # the step would be over the surface beneath
            var opacity = _layer_opacity(
                self.surface, resolved.text_color, step
            )
            layer = _ResolvedStyle(
                fill=resolved.text_color.with(alpha=opacity * 255),
                stroke_enabled=False,
            )
        return _ButtonLook(
            body, layer, _text_look(resolved, Align.CENTER), radius
        )

    def panel(self, call: Style) -> _PanelLook:
        """A panel styled `call`."""
        var look = call.over(self.styles[][_Styles.PANEL]).over(
            Style(
                fill=self.colors.surface_container,
                stroke_enabled=False,
                corner_radius=self.container_radius(),
            )
        )
        var resolved = _ResolvedStyle()
        resolved.apply(look, self.colors)
        # a panel with no fill shows what is beneath it
        var surface = (
            resolved.fill_color if resolved.fill_enabled else self.surface
        )
        var content = look.text_color().or_else(
            _content_on(self.colors, surface), self.colors
        )
        return _PanelLook(resolved, surface, content)

    def label(
        self, call: Style, alignment: Optional[Align], *, disabled: Bool
    ) -> _ResolvedStyle:
        """A label's text styled `call`, aligned by `alignment`, else by its
        style's `text_alignment`, else against its left edge."""
        var look = call.over(self.styles[][_Styles.LABEL]).over(
            self._body_text().with(text_color=self.content)
        )
        var resolved = _ResolvedStyle()
        resolved.apply(look, self.colors)
        resolved.text_alignment = alignment.or_else(
            look.text_alignment().or_else(Align.LEFT)
        )
        if disabled:
            resolved.text_color = _faded(
                resolved.text_color, self.state_layers.disabled_content
            )
        return resolved

    def picture(self, call: Style, *, disabled: Bool) -> _ResolvedStyle:
        """A picture's style: `call` over what `ui.set_style(picture=)` set,
        faded by the state layers' `disabled_content` when disabled."""
        var resolved = _ResolvedStyle()
        resolved.apply(call.over(self.styles[][_Styles.PICTURE]), self.colors)
        if disabled:
            resolved.opacity *= self.state_layers.disabled_content
        return resolved

    def slider(
        self,
        call_track: Style,
        call_active_track: Style,
        call_handle: Style,
        call_label: Style,
        *,
        hovered: Bool,
        dragging: Bool,
        disabled: Bool,
    ) -> _SliderLook:
        """A slider's parts, styled by the call's styles for each: two lines
        and a filled rectangle, rounded as the controls are."""
        var colors = self.colors
        ref block = self.styles[]
        var track_look = call_track.over(block[_Styles.SLIDER_TRACK]).over(
            Style(
                stroke=colors.outline_variant,
                stroke_thickness=_TRACK_THICKNESS,
                stroke_cap=StrokeCap.ROUND,
            )
        )
        var track = _ResolvedStyle()
        track.apply(track_look, self.colors)
        var active = _ResolvedStyle()
        active.apply(
            call_active_track.over(block[_Styles.SLIDER_ACTIVE_TRACK]).over(
                track_look.with(stroke=colors.primary)
            ),
            self.colors,
        )
        var handle = _ResolvedStyle()
        handle.apply(
            call_handle.over(block[_Styles.SLIDER_HANDLE]).over(
                Style(
                    fill=colors.primary,
                    stroke_enabled=False,
                    corner_radius=self.corner_radius,
                )
            ),
            self.colors,
        )
        if disabled:
            var states = self.state_layers
            active.stroke_color = _faded(
                colors.on_surface, states.disabled_content
            )
            track.stroke_color = _faded(
                colors.on_surface, states.disabled_container
            )
            # solid, so the track doesn't show through it
            handle.fill_color = self.surface.lerp(
                colors.on_surface, states.disabled_content
            )
            handle.fill_source = None
        # a hovered or dragged handle is tinted, as a button is
        if _fills(handle) and not handle.fill_source:
            var tint = _readable_on(handle.fill_color)
            if dragging:
                handle.fill_color = _stepped(
                    handle.fill_color, tint, self.state_layers.dragged
                )
            elif hovered:
                handle.fill_color = _stepped(
                    handle.fill_color, tint, self.state_layers.hovered
                )
        return _SliderLook(
            track,
            active,
            handle,
            self.label(call_label, None, disabled=disabled),
        )

    def progress_bar(
        self,
        call_track: Style,
        call_active_track: Style,
        call_label: Style,
        *,
        disabled: Bool,
    ) -> _ProgressBarLook:
        """A progress bar's parts, styled by the call's styles for each: a
        slider's track, and its active track."""
        var colors = self.colors
        ref block = self.styles[]
        var track_look = call_track.over(
            block[_Styles.PROGRESS_BAR_TRACK]
        ).over(
            Style(
                stroke=colors.outline_variant,
                stroke_thickness=_TRACK_THICKNESS,
                stroke_cap=StrokeCap.ROUND,
            )
        )
        var track = _ResolvedStyle()
        track.apply(track_look, self.colors)
        var active = _ResolvedStyle()
        active.apply(
            call_active_track.over(
                block[_Styles.PROGRESS_BAR_ACTIVE_TRACK]
            ).over(track_look.with(stroke=colors.primary)),
            self.colors,
        )
        if disabled:
            var states = self.state_layers
            active.stroke_color = _faded(
                colors.on_surface, states.disabled_content
            )
            track.stroke_color = _faded(
                colors.on_surface, states.disabled_container
            )
        return _ProgressBarLook(
            track, active, self.label(call_label, None, disabled=disabled)
        )

    def switch(
        self,
        call_track: Style,
        call_on_track: Style,
        call_handle: Style,
        call_text: Style,
        *,
        on: Bool,
        hovered: Bool,
        pressed: Bool,
        disabled: Bool,
    ) -> _SwitchLook:
        """A switch's parts, styled by the call's styles for each: while
        off, an outlined track with a small handle in the outline's colour;
        while on, a filled track with a larger handle on it. The track is
        rounded as the controls are, and the handle as much less as it sits
        inside it, so the two curves run side by side."""
        var colors = self.colors
        ref block = self.styles[]
        var track_look = call_track.over(block[_Styles.SWITCH_TRACK]).over(
            Style(
                fill=colors.surface_container_highest,
                stroke=colors.outline,
                stroke_thickness=2,
                corner_radius=self.corner_radius,
            )
        )
        var track = _ResolvedStyle()
        if on:
            track.apply(
                call_on_track.over(block[_Styles.SWITCH_ON_TRACK]).over(
                    track_look.with(fill=colors.primary, stroke_enabled=False)
                ),
                self.colors,
            )
        else:
            track.apply(track_look, self.colors)
        var size = _SWITCH_HANDLE_ON if on else _SWITCH_HANDLE_OFF
        var gap = (_SWITCH_TRACK_HEIGHT - size) / 2
        var track_radius = min(track.corner_radius, _SWITCH_TRACK_HEIGHT / 2)
        var handle = _ResolvedStyle()
        handle.apply(
            call_handle.over(block[_Styles.SWITCH_HANDLE]).over(
                Style(
                    fill=colors.on_primary if on else colors.outline,
                    stroke_enabled=False,
                    corner_radius=max(track_radius - gap, 0.0),
                )
            ),
            self.colors,
        )
        var text = _ResolvedStyle()
        text.apply(
            call_text.over(block[_Styles.SWITCH_TEXT_STYLE]).over(
                self._body_text().with(text_color=self.content)
            ),
            self.colors,
        )
        if disabled:
            var states = self.state_layers
            var faded = _faded(colors.on_surface, states.disabled_content)
            track.fill_color = _faded(
                colors.on_surface, states.disabled_container
            )
            track.fill_source = None
            track.stroke_color = faded
            handle.fill_color = self.surface if on else faded
            handle.fill_source = None
            text.text_color = faded
        else:
            # a hovered or pressed switch steps its track, as a button steps
            # its fill, and keeps its handle: a white handle stepped grey
            # looks dirty
            var step = self._step(hovered, pressed)
            if step > 0 and _fills(track) and not track.fill_source:
                track.fill_color = _stepped(
                    track.fill_color, _readable_on(track.fill_color), step
                )
        return _SwitchLook(track, handle, size, _text_look(text, Align.LEFT))

    def choice_group(
        self,
        call_circle: Style,
        call_selected_circle: Style,
        call_dot: Style,
        call_text: Style,
        call_label: Style,
        *,
        hovered: Bool,
        pressed: Bool,
        disabled: Bool,
    ) -> _ChoiceGroupLook:
        """A choice group's parts, styled by the call's styles for each:
        outlined circles, the chosen one in `primary` with a dot, and a
        halo behind the option under the pointer, as deep as a checkbox's
        state layer."""
        var colors = self.colors
        ref block = self.styles[]
        var circle_look = call_circle.over(
            block[_Styles.CHOICE_GROUP_CIRCLE]
        ).over(
            Style(
                fill_enabled=False,
                stroke=colors.on_surface_variant,
                stroke_thickness=2,
            )
        )
        var circle = _ResolvedStyle()
        circle.apply(circle_look, self.colors)
        var selected = _ResolvedStyle()
        selected.apply(
            call_selected_circle.over(
                block[_Styles.CHOICE_GROUP_SELECTED_CIRCLE]
            ).over(circle_look.with(stroke=colors.primary)),
            self.colors,
        )
        var dot = _ResolvedStyle()
        dot.apply(
            call_dot.over(block[_Styles.CHOICE_GROUP_DOT]).over(
                Style(stroke=colors.primary, stroke_thickness=10)
            ),
            self.colors,
        )
        var text = _ResolvedStyle()
        text.apply(
            call_text.over(block[_Styles.CHOICE_GROUP_TEXT_STYLE]).over(
                self._body_text().with(text_color=self.content)
            ),
            self.colors,
        )
        var halo = _ResolvedStyle(fill=Color(0, 0, 0, 0), stroke_enabled=False)
        if disabled:
            var faded = _faded(
                colors.on_surface, self.state_layers.disabled_content
            )
            circle.stroke_color = faded
            selected.stroke_color = faded
            dot.stroke_color = faded
            text.text_color = faded
        else:
            var step = self._step(hovered, pressed)
            if step > 0:
                var layer = _layer_opacity(
                    self.surface, colors.on_surface, step
                )
                halo.fill_color = colors.on_surface.with(alpha=layer * 255)
        # a point, as `canvas.point` draws one: round unless square
        if dot.stroke_cap != StrokeCap.SQUARE:
            dot.stroke_cap = StrokeCap.ROUND
        dot.stroke_dash = StrokeDash.SOLID
        return _ChoiceGroupLook(
            circle,
            selected,
            dot,
            _text_look(text, Align.LEFT),
            halo,
            self.label(call_label, None, disabled=disabled),
        )

    def tabs(
        self,
        call_tab: Style,
        call_selected_tab: Style,
        call_indicator: Style,
        call_divider: Style,
        *,
        hovered: Bool,
        pressed: Bool,
        disabled: Bool,
    ) -> _TabsLook:
        """Tabs' parts, styled by the call's styles for each: bare tabs with
        their text in `on_surface_variant`, the selected one's in `primary`
        with a `primary` line beneath it, a faint divider beneath them all,
        and a state layer over the tab under the pointer."""
        var colors = self.colors
        ref block = self.styles[]
        var tab_look = call_tab.over(block[_Styles.TABS_TAB]).over(
            Style(
                fill_enabled=False,
                stroke_enabled=False,
                corner_radius=self.corner_radius,
                text_color=colors.on_surface_variant,
            ).over(self._label_text())
        )
        var tab = _ResolvedStyle()
        tab.apply(tab_look, self.colors)
        var selected = _ResolvedStyle()
        selected.apply(
            call_selected_tab.over(block[_Styles.TABS_SELECTED_TAB]).over(
                tab_look.with(text_color=colors.primary)
            ),
            self.colors,
        )
        var indicator = _ResolvedStyle()
        indicator.apply(
            call_indicator.over(block[_Styles.TABS_INDICATOR]).over(
                Style(stroke=colors.primary, stroke_thickness=3)
            ),
            self.colors,
        )
        var divider = _ResolvedStyle()
        divider.apply(
            call_divider.over(block[_Styles.TABS_DIVIDER]).over(
                Style(stroke=colors.outline_variant, stroke_thickness=1)
            ),
            self.colors,
        )
        var layer = _ResolvedStyle(fill=Color(0, 0, 0, 0), stroke_enabled=False)
        if disabled:
            var faded = _faded(
                colors.on_surface, self.state_layers.disabled_content
            )
            tab.text_color = faded
            selected.text_color = faded
            indicator.stroke_color = faded
            divider.stroke_color = _faded(
                divider.stroke_color, self.state_layers.disabled_content
            )
        else:
            var step = self._step(hovered, pressed)
            if step > 0:
                var opacity = _layer_opacity(
                    self.surface, colors.on_surface, step
                )
                layer.fill_color = colors.on_surface.with(alpha=opacity * 255)
        return _TabsLook(
            tab,
            selected,
            _text_look(tab, Align.CENTER),
            _text_look(selected, Align.CENTER),
            indicator,
            divider,
            layer,
        )

    def dropdown(
        self,
        call_container: Style,
        call_text: Style,
        call_list: Style,
        call_item: Style,
        call_label: Style,
        *,
        hovered: Bool,
        pressed: Bool,
        disabled: Bool,
    ) -> _DropdownLook:
        """A dropdown's parts, styled by the call's styles for each: a field
        like a text field's, and a raised list with a shadow, the chosen
        item's text in `primary`."""
        var colors = self.colors
        ref block = self.styles[]
        var field = _ResolvedStyle()
        field.apply(
            call_container.over(block[_Styles.DROPDOWN_CONTAINER]).over(
                Style(
                    fill_enabled=False,
                    stroke=colors.outline,
                    stroke_thickness=1,
                    corner_radius=self.corner_radius,
                )
            ),
            self.colors,
        )
        var text = _ResolvedStyle()
        text.apply(
            call_text.over(block[_Styles.DROPDOWN_TEXT_STYLE]).over(
                self._body_text().with(text_color=colors.on_surface)
            ),
            self.colors,
        )
        var list = _ResolvedStyle()
        list.apply(
            call_list.over(block[_Styles.DROPDOWN_LIST]).over(
                Style(
                    # raised above the surface it opens from
                    fill=colors.surface_raised,
                    stroke_enabled=False,
                    corner_radius=self.container_radius(),
                    shadow=Color(0, 0, 0, 70),
                    shadow_offset=Vector(0, -4),
                    shadow_blur=16,
                )
            ),
            self.colors,
        )
        var item_look = call_item.over(block[_Styles.DROPDOWN_ITEM_STYLE]).over(
            self._body_text().with(text_color=colors.on_surface)
        )
        var item = _ResolvedStyle()
        item.apply(item_look, self.colors)
        var chosen = _ResolvedStyle()
        chosen.apply(item_look.with(text_color=colors.primary), self.colors)
        var chevron = _ResolvedStyle(
            stroke=colors.on_surface_variant,
            stroke_thickness=2,
            stroke_cap=StrokeCap.ROUND,
        )
        var thumb = _ResolvedStyle(
            stroke=colors.outline,
            stroke_thickness=4,
            stroke_cap=StrokeCap.ROUND,
        )
        # the item under the pointer has a layer, as a hovered tab has
        var opacity = _layer_opacity(
            colors.surface_raised,
            colors.on_surface,
            self.state_layers.hovered,
        )
        var layer = _ResolvedStyle(
            fill=colors.on_surface.with(alpha=opacity * 255),
            stroke_enabled=False,
        )
        if disabled:
            var states = self.state_layers
            var faded = _faded(colors.on_surface, states.disabled_content)
            field.fill_color = _faded(
                colors.on_surface, states.disabled_container
            )
            field.fill_source = None
            field.stroke_color = faded
            text.text_color = faded
            chevron.stroke_color = faded
        else:
            # a hovered or pressed field steps its fill, as a button's does;
            # an unfilled one darkens its outline to the text colour
            var step = self._step(hovered, pressed)
            if step > 0 and _fills(field) and not field.fill_source:
                field.fill_color = _stepped(
                    field.fill_color, text.text_color, step
                )
            elif step > 0 and field.stroke_enabled:
                field.stroke_color = text.text_color
        return _DropdownLook(
            field,
            _text_look(text, Align.LEFT),
            chevron,
            list,
            _text_look(item, Align.LEFT),
            _text_look(chosen, Align.LEFT),
            layer,
            thumb,
            self.label(call_label, None, disabled=disabled),
        )

    def tooltip(self) -> _TooltipLook:
        """A tooltip's look, from `ui.set_style(tooltip=)` over the default: a
        small box in the text colour, with its text in the surface colour,
        so it stands out from whatever it covers."""
        var colors = self.colors
        var look = self.styles[][_Styles.TOOLTIP].over(
            Style(
                fill=colors.on_surface,
                stroke_enabled=False,
                corner_radius=self.corner_radius,
                text_color=colors.surface,
                font=self.font,
                font_size=14,
            )
        )
        var box = _ResolvedStyle()
        box.apply(look, self.colors)
        return _TooltipLook(box, _text_look(box, Align.CENTER))

    def ring_reach(self) -> Float64:
        """How far the focus ring reaches outside a widget: its gap and its
        thickness. A scroll area leaves this much room round its stack, so
        a ring isn't cut at its edges."""
        return self.focus_ring.gap + self.focus_ring.thickness

    def scroll_bar_width(self) -> Float64:
        """How wide a scroll area's bar is: a share of `control_height`, so
        the bar grows with the controls."""
        return 0.3 * self.control_height

    def scroll_area(
        self,
        call_track: Style,
        call_thumb: Style,
        *,
        hovered: Bool,
        dragging: Bool,
        disabled: Bool,
    ) -> _ScrollAreaLook:
        """A scroll area's bar, styled by the call's styles for each part:
        a faint track, which shows on any surface, and a thumb that steps
        when hovered or dragged."""
        var colors = self.colors
        ref block = self.styles[]
        var thickness = self.scroll_bar_width() / 2
        var track = _ResolvedStyle()
        track.apply(
            call_track.over(block[_Styles.SCROLL_AREA_TRACK]).over(
                Style(
                    # translucent, so it shows on any surface
                    stroke=_faded(colors.on_surface, 0.12),
                    stroke_thickness=thickness,
                    stroke_cap=StrokeCap.ROUND,
                )
            ),
            self.colors,
        )
        var thumb = _ResolvedStyle()
        thumb.apply(
            call_thumb.over(block[_Styles.SCROLL_AREA_THUMB]).over(
                Style(
                    stroke=colors.outline,
                    stroke_thickness=thickness,
                    stroke_cap=StrokeCap.ROUND,
                )
            ),
            self.colors,
        )
        if disabled:
            var states = self.state_layers
            track.stroke_color = _faded(
                track.stroke_color, states.disabled_container
            )
            thumb.stroke_color = _faded(
                thumb.stroke_color, states.disabled_content
            )
        else:
            var tint = _readable_on(thumb.stroke_color)
            if dragging:
                thumb.stroke_color = _stepped(
                    thumb.stroke_color, tint, self.state_layers.dragged
                )
            elif hovered:
                thumb.stroke_color = _stepped(
                    thumb.stroke_color, tint, self.state_layers.hovered
                )
        return _ScrollAreaLook(track, thumb)

    def checkbox(
        self,
        call_box: Style,
        call_checked_box: Style,
        call_tick: Style,
        call_label: Style,
        *,
        checked: Bool,
        hovered: Bool,
        pressed: Bool,
        disabled: Bool,
    ) -> _CheckboxLook:
        """A checkbox's parts, styled by the call's styles for each."""
        var colors = self.colors
        ref block = self.styles[]
        var box_look = call_box.over(block[_Styles.CHECKBOX_BOX]).over(
            Style(
                fill_enabled=False,
                stroke=colors.on_surface_variant,
                stroke_thickness=2,
                corner_radius=min(self.corner_radius, _CHECKBOX_CORNER_LIMIT),
            )
        )
        var box = _ResolvedStyle()
        if checked:
            box.apply(
                call_checked_box.over(block[_Styles.CHECKBOX_CHECKED_BOX]).over(
                    box_look.with(fill=colors.primary, stroke_enabled=False)
                ),
                self.colors,
            )
        else:
            box.apply(box_look, self.colors)
        var tick = _ResolvedStyle()
        tick.apply(
            call_tick.over(block[_Styles.CHECKBOX_TICK]).over(
                Style(
                    stroke=colors.on_primary,
                    stroke_thickness=2,
                    stroke_cap=StrokeCap.ROUND,
                )
            ),
            self.colors,
        )
        var text = _ResolvedStyle()
        text.apply(
            call_label.over(block[_Styles.CHECKBOX_TEXT_STYLE]).over(
                self._body_text().with(text_color=self.content)
            ),
            self.colors,
        )
        if disabled:
            var faded = _faded(
                colors.on_surface, self.state_layers.disabled_content
            )
            if _fills(box):
                box.fill_color = faded
                box.fill_source = None
            box.stroke_color = faded
            tick.stroke_color = self.surface
            text.text_color = faded
        # a hovered or pressed checkbox has a halo behind its box, as a
        # choice group's option has, ticked or not
        var halo = _ResolvedStyle(fill=Color(0, 0, 0, 0), stroke_enabled=False)
        var step = self._step(hovered, pressed)
        if step > 0 and not disabled:
            var layer = _layer_opacity(self.surface, colors.on_surface, step)
            halo.fill_color = colors.on_surface.with(alpha=layer * 255)
        return _CheckboxLook(box, tick, _text_look(text, Align.LEFT), halo)

    def text_field(
        self,
        call_container: Style,
        call_focused: Style,
        call_text: Style,
        call_placeholder: Style,
        call_caret: Style,
        call_selection: Style,
        call_label: Style,
        *,
        hovered: Bool,
        focused: Bool,
        disabled: Bool,
    ) -> _TextFieldLook:
        """A text field's parts, styled by the call's styles for each."""
        var colors = self.colors
        ref block = self.styles[]
        var text_look = call_text.over(
            block[_Styles.TEXT_FIELD_TEXT_STYLE]
        ).over(self._body_text().with(text_color=colors.on_surface))
        var typed = _ResolvedStyle()
        typed.apply(text_look, self.colors)
        var hint = _ResolvedStyle()
        hint.apply(
            call_placeholder.over(
                block[_Styles.TEXT_FIELD_PLACEHOLDER_STYLE]
            ).over(text_look.with(text_color=colors.on_surface_variant)),
            self.colors,
        )
        var container_look = call_container.over(
            block[_Styles.TEXT_FIELD_CONTAINER]
        ).over(
            Style(
                fill_enabled=False,
                stroke=colors.outline,
                stroke_thickness=1,
                corner_radius=self.corner_radius,
            )
        )
        var field = _ResolvedStyle()
        field.apply(container_look, self.colors)
        if focused and not disabled:
            # by default, the outline turns `primary` and twice as thick,
            # and a field with no outline stays without one
            var outlined = Style()
            if field.stroke_enabled:
                outlined = Style(
                    stroke=colors.primary,
                    stroke_thickness=field.stroke_thickness * 2,
                )
            field = _ResolvedStyle()
            field.apply(
                call_focused.over(block[_Styles.TEXT_FIELD_FOCUSED])
                .over(outlined)
                .over(container_look),
                self.colors,
            )
        if disabled:
            var states = self.state_layers
            # the field's own colours, faded: the colours' text colour by
            # default, and a transparent one stays transparent
            typed.text_color = _faded(typed.text_color, states.disabled_content)
            hint.text_color = _faded(hint.text_color, states.disabled_content)
            if _fills(field):
                field.fill_color = _faded(
                    colors.on_surface, states.disabled_container
                )
                field.fill_source = None
            field.stroke_color = _faded(
                colors.on_surface, states.disabled_container
            )
        elif hovered and not focused:
            # a filled field steps its fill; an unfilled one darkens its
            # outline to the text colour
            if _fills(field) and not field.fill_source:
                field.fill_color = _stepped(
                    field.fill_color,
                    colors.on_surface,
                    self.state_layers.hovered,
                )
            elif field.stroke_enabled:
                field.stroke_color = colors.on_surface
        var selection = _ResolvedStyle()
        selection.apply(
            call_selection.over(block[_Styles.TEXT_FIELD_SELECTION]).over(
                Style(fill=colors.primary.with(alpha=70), stroke_enabled=False)
            ),
            self.colors,
        )
        var caret = _ResolvedStyle()
        caret.apply(
            call_caret.over(block[_Styles.TEXT_FIELD_CARET]).over(
                Style(stroke=colors.primary, stroke_thickness=2)
            ),
            self.colors,
        )
        return _TextFieldLook(
            field,
            typed,
            hint,
            selection,
            caret,
            self.label(call_label, None, disabled=disabled),
        )

    def ring(self) -> _ResolvedStyle:
        """The focus ring's style: an outline outside the widget's shape."""
        return _ResolvedStyle(
            fill_enabled=False,
            stroke=self.focus_ring.color.or_else(self.colors.primary),
            stroke_thickness=self.focus_ring.thickness,
            stroke_alignment=StrokeAlign.OUTSIDE,
        )


def _text_look(style: _ResolvedStyle, alignment: Align) -> _ResolvedStyle:
    """Only the text parts of `style`, placed by `alignment`: the text drawn
    on a widget, which leaves the widget's fill, stroke, and shadow to the
    shape beneath it."""
    var look = _ResolvedStyle()
    look.text_color = style.text_color
    look.font = style.font
    look.font_size = style.font_size
    look.font_weight = style.font_weight
    look.italic = style.italic
    look.tint = style.tint
    look.opacity = style.opacity
    look.blend_mode = style.blend_mode
    look.text_alignment = alignment
    return look^


def _fills(style: _ResolvedStyle) -> Bool:
    """Whether `style` paints a fill that shows: switched on, and either a
    gradient or a pattern, or a colour that isn't transparent."""
    return style.fill_enabled and (
        Bool(style.fill_source) or style.fill_color.alpha > 0
    )


comptime _BUTTON_FILLED = Style(
    fill=ColorRole.PRIMARY,
    stroke=ColorRole.OUTLINE,
    stroke_enabled=False,
    text_color=ColorRole.ON_PRIMARY,
)
"""`Button.FILLED`. Each button style carries the outline's colour, so a
style over it that gives only a thickness gets it."""

comptime _BUTTON_TONAL = Style(
    fill=ColorRole.PRIMARY_CONTAINER,
    stroke=ColorRole.OUTLINE,
    stroke_enabled=False,
    text_color=ColorRole.ON_PRIMARY_CONTAINER,
)
"""`Button.TONAL`."""

comptime _BUTTON_OUTLINED = Style(
    fill_enabled=False,
    stroke=ColorRole.OUTLINE,
    stroke_thickness=1,
    text_color=ColorRole.PRIMARY,
)
"""`Button.OUTLINED`."""

comptime _BUTTON_TEXT = Style(
    fill_enabled=False,
    stroke=ColorRole.OUTLINE,
    stroke_enabled=False,
    text_color=ColorRole.PRIMARY,
)
"""`Button.TEXT`."""


def _stepped(base: Color, toward: Color, step: Float64) -> Color:
    """`base` with its OKLCH lightness moved `step` towards `toward`'s,
    keeping its chroma and hue: a hovered or pressed widget's colour. A step
    of lightness looks like the same change on any colour, so every widget
    shows its state about as clearly, a pale fill as much as a dark one."""
    var at = base.to_oklch()
    var target = toward.to_oklch()[0]
    var lightness = at[0] + step if target > at[0] else at[0] - step
    return Color.oklch(lightness, at[1], at[2]).with(alpha=base.alpha)


def _layer_opacity(base: Color, layer: Color, step: Float64) -> Float64:
    """The opacity at which `layer`, drawn over `base`, moves its OKLCH
    lightness by `step`: for a widget with no fill of its own, such as an
    outlined button, whose state is a translucent layer over the surface. Both
    count as opaque: the search is for a mix of their colours, so a
    see-through panel's fill gives a layer as strong as a solid one's."""
    var under = base.with(alpha=255)
    var over = layer.with(alpha=255)
    var start = base.to_oklch()[0]
    var reach = abs(layer.to_oklch()[0] - start)
    if reach <= step:
        return 1.0
    var low = 0.0
    var high = 1.0
    for _ in range(16):
        var middle = (low + high) / 2
        if abs(under.lerp(over, middle).to_oklch()[0] - start) >= step:
            high = middle
        else:
            low = middle
    return high


def _faded(color: Color, opacity: Float64) -> Color:
    """`color` at `opacity` of its own alpha, `opacity` kept between 0 and 1,
    so a `StateLayers` set past either end can't wrap the alpha round."""
    var kept = clamp(opacity, 0.0, 1.0)
    return color.with(alpha=Float64(color.alpha) * kept)


def _content_on(colors: ColorScheme, color: Color) -> Color:
    """The colour for text on `color`: its `on_` partner when it is one of
    the scheme's roles, otherwise black or white, whichever reads better."""
    if color == colors.primary:
        return colors.on_primary
    if color == colors.primary_container:
        return colors.on_primary_container
    if color == colors.secondary:
        return colors.on_secondary
    if color == colors.secondary_container:
        return colors.on_secondary_container
    if color == colors.tertiary:
        return colors.on_tertiary
    if color == colors.tertiary_container:
        return colors.on_tertiary_container
    if color == colors.error:
        return colors.on_error
    if color == colors.error_container:
        return colors.on_error_container
    if color == colors.background:
        return colors.on_background
    if (
        color == colors.surface
        or color == colors.surface_dim
        or color == colors.surface_bright
        or color == colors.surface_container_lowest
        or color == colors.surface_container_low
        or color == colors.surface_container
        or color == colors.surface_container_high
        or color == colors.surface_container_highest
        or color == colors.surface_raised
    ):
        return colors.on_surface
    return _readable_on(color)
