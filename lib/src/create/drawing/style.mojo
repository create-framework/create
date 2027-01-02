from std.collections import Optional
from std.memory import ArcPointer
from std.utils import Variant

from .text_align import TextAlign
from .stroke_align import StrokeAlign
from .stroke_cap import StrokeCap
from .stroke_join import StrokeJoin
from .stroke_dash import StrokeDash
from create.color.blend_mode import BlendMode
from create.color.color import Color
from create.color.color_role import ColorRole
from create.color.color_scheme import ColorScheme
from create.color.optional_color import OptionalColor
from create.drawing.gradient import Gradient
from ._shader_paint import _ShaderFill, _ShaderPaint
from create.text.font import Font
from create.text.font_weight import FontWeight
from create.math.vector import Vector
from create.math import OptionalNumber
from .optional_fill import OptionalFill
from .pattern import Pattern
from ._image_fill import _ImageFill
from ._paint import FillSource, Paint, TextStyle


comptime StyleFill = Variant[Gradient, Pattern, _ShaderPaint]
"""What a style fills with in place of its colour: a gradient, a pattern, or
a program's own shader."""


struct Style(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """A set of style changes: how something is painted, independent of where
    it goes. Each part is optional, and a part left unset changes nothing.

    The canvas holds a whole style, set piece by piece through `canvas.fill`,
    `canvas.stroke`, and the other style calls, read by every render call
    until changed. Every frame starts from the style `__init__` left. A `Style` is a reusable set
    of changes to it: `with canvas.style(s):` applies the parts `s` sets,
    keeps the rest, and restores the whole style when the block ends.

    ```mojo
    var label = Style(stroke_enabled=False, text_color=Color.WHITE, font_size=24)
    with canvas.style(label):
        canvas.text("Score", (0, canvas.top() - 20))
    ```

    A shadow is part of the style too, so a card's look can carry its own:

    ```mojo
    var card = Style(
        fill=Color.WHITE,
        stroke_enabled=False,
        shadow=Color(0, 0, 0, 80),
        shadow_blur=16,
    )
    ```

    `with` changes some of a style's parts and keeps the rest:
    `card.with(corner_radius=12)` is the card with rounded corners. `over`
    layers one style over another, part by part, for two styles a program
    already has: `own.over(card)`.

    Each part is read with the method of the same name, such as
    `card.corner_radius()`, which is `None` when the style leaves the part
    unset. A style never changes once built, so copies share its parts; to
    change a part, build a new style with `with`.

    `corner_radius` rounds the shapes the canvas builds from numbers
    (`canvas.rectangle(p, w, h)`, `triangle`, `polygon`, and `sector`) unless
    the call names its own `corner_radius`. A shape value carries its own
    radius, so `canvas.draw(shape)` and `canvas.clip(shape)` ignore the
    style's: what is drawn from a shape is what its `contains` tests.

    Each keyword is named after the canvas's style call that sets the same
    part, such as `canvas.fill(...)` or `canvas.fill_enabled(...)`, and acts
    like it when the style is applied: naming any part of the fill, stroke, or shadow
    switches it on (a part, not a modifier such as `stroke_alignment`,
    `stroke_cap`, `stroke_join`, `stroke_dash`, or `corner_radius`), unless `fill_enabled`,
    `stroke_enabled`, or `shadow_enabled` says otherwise, so
    `Style(shadow=Color.RED, shadow_enabled=False)` keeps a shadow ready but
    off. `fill` takes a colour, a role, a `Gradient`, a `Pattern`, an
    `Image`, or a `Shader`, as `canvas.fill` does.
    """

    var _parts: ArcPointer[_StyleParts]

    def __init__(
        out self,
        *,
        fill: OptionalFill = None,
        fill_enabled: Optional[Bool] = None,
        stroke: OptionalColor = None,
        stroke_thickness: OptionalNumber = None,
        stroke_enabled: Optional[Bool] = None,
        stroke_alignment: Optional[StrokeAlign] = None,
        stroke_cap: Optional[StrokeCap] = None,
        stroke_join: Optional[StrokeJoin] = None,
        stroke_dash: Optional[StrokeDash] = None,
        corner_radius: OptionalNumber = None,
        text_color: OptionalColor = None,
        font: Optional[Font] = None,
        font_size: OptionalNumber = None,
        font_weight: Optional[FontWeight] = None,
        italic: Optional[Bool] = None,
        line_spacing: OptionalNumber = None,
        text_alignment: Optional[TextAlign] = None,
        tint: OptionalColor = None,
        opacity: OptionalNumber = None,
        blend_mode: Optional[BlendMode] = None,
        shadow: OptionalColor = None,
        shadow_offset: Optional[Vector] = None,
        shadow_blur: OptionalNumber = None,
        shadow_spread: OptionalNumber = None,
        shadow_inset: Optional[Bool] = None,
        shadow_follows_transform: Optional[Bool] = None,
        shadow_enabled: Optional[Bool] = None,
    ):
        self._parts = ArcPointer(
            _StyleParts(
                fill=fill,
                fill_enabled=fill_enabled,
                stroke=stroke,
                stroke_thickness=stroke_thickness._value,
                stroke_enabled=stroke_enabled,
                stroke_alignment=stroke_alignment,
                stroke_cap=stroke_cap,
                stroke_join=stroke_join,
                stroke_dash=stroke_dash,
                corner_radius=corner_radius._value,
                text_color=text_color,
                font=font,
                font_size=font_size._value,
                font_weight=font_weight,
                italic=italic,
                line_spacing=line_spacing._value,
                text_alignment=text_alignment,
                tint=tint,
                opacity=opacity._value,
                blend_mode=blend_mode,
                shadow=shadow,
                shadow_offset=shadow_offset,
                shadow_blur=shadow_blur._value,
                shadow_spread=shadow_spread._value,
                shadow_inset=shadow_inset,
                shadow_follows_transform=shadow_follows_transform,
                shadow_enabled=shadow_enabled,
            )
        )

    def __init__(out self, *, var _parts: _StyleParts):
        """Wraps parts the library has built, for `over`."""
        self._parts = ArcPointer(_parts^)

    def fill(self) -> OptionalFill:
        """The fill: a colour, a role, a `Gradient`, a `Pattern` (an image
        given as the fill is a covering one), or a shader, if set."""
        return self._parts[].fill

    def fill_enabled(self) -> Optional[Bool]:
        """Whether the fill is switched on or off, if set."""
        return self._parts[].fill_enabled

    def stroke(self) -> OptionalColor:
        """The stroke's colour or role, if set."""
        return self._parts[].stroke

    def stroke_thickness(self) -> Optional[Float64]:
        """The stroke's thickness, if set."""
        return self._parts[].stroke_thickness._value

    def stroke_enabled(self) -> Optional[Bool]:
        """Whether the stroke is switched on or off, if set."""
        return self._parts[].stroke_enabled

    def stroke_alignment(self) -> Optional[StrokeAlign]:
        """Where a region's stroke sits against its edge, if set."""
        return self._parts[].stroke_alignment

    def stroke_cap(self) -> Optional[StrokeCap]:
        """How the open ends of lines and curves are finished, if set."""
        return self._parts[].stroke_cap

    def stroke_join(self) -> Optional[StrokeJoin]:
        """How a stroke turns a corner, if set."""
        return self._parts[].stroke_join

    def stroke_dash(self) -> Optional[StrokeDash]:
        """How the stroke is broken into dashes, if set."""
        return self._parts[].stroke_dash

    def corner_radius(self) -> Optional[Float64]:
        """How far the shapes the canvas builds from numbers are rounded, if set.
        """
        return self._parts[].corner_radius._value

    def text_color(self) -> OptionalColor:
        """The colour or role text is drawn in, if set."""
        return self._parts[].text_color

    def font(self) -> Optional[Font]:
        """The face text is drawn in, if set."""
        return self._parts[].font

    def font_size(self) -> Optional[Float64]:
        """The size text is drawn at, if set."""
        return self._parts[].font_size._value

    def font_weight(self) -> Optional[FontWeight]:
        """The weight text is drawn in, if set."""
        return self._parts[].font_weight

    def italic(self) -> Optional[Bool]:
        """Whether text is drawn italic, if set."""
        return self._parts[].italic

    def line_spacing(self) -> Optional[Float64]:
        """How far apart lines of text are, as a multiple of the font's own
        line height, if set."""
        return self._parts[].line_spacing._value

    def text_alignment(self) -> Optional[TextAlign]:
        """Which point of the text its position anchors, if set."""
        return self._parts[].text_alignment

    def tint(self) -> OptionalColor:
        """The colour everything drawn is multiplied by, if set."""
        return self._parts[].tint

    def opacity(self) -> Optional[Float64]:
        """How opaque what is drawn is, from 0 to 1, if set."""
        return self._parts[].opacity._value

    def blend_mode(self) -> Optional[BlendMode]:
        """How what is drawn combines with what is under it, if set."""
        return self._parts[].blend_mode

    def shadow(self) -> OptionalColor:
        """The shadow's colour or role, if set."""
        return self._parts[].shadow

    def shadow_offset(self) -> Optional[Vector]:
        """How far the shadow is moved from the shape, if set."""
        return self._parts[].shadow_offset

    def shadow_blur(self) -> Optional[Float64]:
        """How far the shadow's edge is blurred, if set."""
        return self._parts[].shadow_blur._value

    def shadow_spread(self) -> Optional[Float64]:
        """How far the shadow grows past the shape, if set."""
        return self._parts[].shadow_spread._value

    def shadow_inset(self) -> Optional[Bool]:
        """Whether the shadow falls inside the shape, if set."""
        return self._parts[].shadow_inset

    def shadow_follows_transform(self) -> Optional[Bool]:
        """Whether the shadow's offset turns and scales with the transform, if set.
        """
        return self._parts[].shadow_follows_transform

    def shadow_enabled(self) -> Optional[Bool]:
        """Whether the shadow is switched on or off, if set."""
        return self._parts[].shadow_enabled

    def `with`(
        self,
        *,
        fill: OptionalFill = None,
        fill_enabled: Optional[Bool] = None,
        stroke: OptionalColor = None,
        stroke_thickness: OptionalNumber = None,
        stroke_enabled: Optional[Bool] = None,
        stroke_alignment: Optional[StrokeAlign] = None,
        stroke_cap: Optional[StrokeCap] = None,
        stroke_join: Optional[StrokeJoin] = None,
        stroke_dash: Optional[StrokeDash] = None,
        corner_radius: OptionalNumber = None,
        text_color: OptionalColor = None,
        font: Optional[Font] = None,
        font_size: OptionalNumber = None,
        font_weight: Optional[FontWeight] = None,
        italic: Optional[Bool] = None,
        line_spacing: OptionalNumber = None,
        text_alignment: Optional[TextAlign] = None,
        tint: OptionalColor = None,
        opacity: OptionalNumber = None,
        blend_mode: Optional[BlendMode] = None,
        shadow: OptionalColor = None,
        shadow_offset: Optional[Vector] = None,
        shadow_blur: OptionalNumber = None,
        shadow_spread: OptionalNumber = None,
        shadow_inset: Optional[Bool] = None,
        shadow_follows_transform: Optional[Bool] = None,
        shadow_enabled: Optional[Bool] = None,
    ) -> Style:
        """This style with the parts named changed, and the rest kept:
        `Button.OUTLINED.with(corner_radius=0)` is the outlined button's
        style with square corners.

        It is `Style(...).over(self)`, so, as with `over`, naming the fill,
        the stroke's colour or thickness, or any of the shadow's parts
        switches that part back on if this style switched it off. A part
        left out keeps its value; to switch a part off, name its switch,
        such as `stroke_enabled=False`.
        """
        # The parts named, layered straight over this style's, so the
        # result is the only style built.
        return _layered(
            _StyleParts(
                fill=fill,
                fill_enabled=fill_enabled,
                stroke=stroke,
                stroke_thickness=stroke_thickness._value,
                stroke_enabled=stroke_enabled,
                stroke_alignment=stroke_alignment,
                stroke_cap=stroke_cap,
                stroke_join=stroke_join,
                stroke_dash=stroke_dash,
                corner_radius=corner_radius._value,
                text_color=text_color,
                font=font,
                font_size=font_size._value,
                font_weight=font_weight,
                italic=italic,
                line_spacing=line_spacing._value,
                text_alignment=text_alignment,
                tint=tint,
                opacity=opacity._value,
                blend_mode=blend_mode,
                shadow=shadow,
                shadow_offset=shadow_offset,
                shadow_blur=shadow_blur._value,
                shadow_spread=shadow_spread._value,
                shadow_inset=shadow_inset,
                shadow_follows_transform=shadow_follows_transform,
                shadow_enabled=shadow_enabled,
            ),
            self,
        )

    def over(self, base: Style) -> Style:
        """This style layered over `base`: each part this style sets, and
        `base`'s for the rest. Applying the result is applying `base` and
        then this style, so a part named here switches on what `base`
        switched off: `Style(stroke=Color.RED).over(Style(stroke_enabled=False))`
        is stroked.

        ```mojo
        var card = Style(fill=Color.WHITE, corner_radius=12)
        var selected = Style(stroke=Color.BLUE, stroke_thickness=3)
        var selected_card = selected.over(card)  # white, rounded, outlined
        ```
        """
        return _layered(self._parts[], base)

    def __eq__(self, other: Style) -> Bool:
        """Whether the two set the same parts to the same values. A part one
        of them leaves unset is not the same as that part set to its default.
        Fonts and images are the same when one is a copy of the other, rather
        than loaded twice."""
        return self._parts[] == other._parts[]

    def __ne__(self, other: Style) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        # Only the parts that are set, by the constructor's keywords, so the
        # output reads back as the same `Style(...)` call.
        ref parts = self._parts[]
        writer.write("Style(")
        var first = True
        if parts.fill:
            writer.write("" if first else ", ", "fill=", parts.fill)
            first = False
        if parts.fill_enabled:
            writer.write(
                "" if first else ", ",
                "fill_enabled=",
                parts.fill_enabled.value(),
            )
            first = False
        if parts.stroke:
            writer.write("" if first else ", ", "stroke=", parts.stroke)
            first = False
        if parts.stroke_thickness:
            writer.write(
                "" if first else ", ",
                "stroke_thickness=",
                parts.stroke_thickness.value(),
            )
            first = False
        if parts.stroke_enabled:
            writer.write(
                "" if first else ", ",
                "stroke_enabled=",
                parts.stroke_enabled.value(),
            )
            first = False
        if parts.stroke_alignment:
            writer.write(
                "" if first else ", ",
                "stroke_alignment=",
                parts.stroke_alignment.value(),
            )
            first = False
        if parts.stroke_cap:
            writer.write(
                "" if first else ", ", "stroke_cap=", parts.stroke_cap.value()
            )
            first = False
        if parts.stroke_join:
            writer.write(
                "" if first else ", ",
                "stroke_join=",
                parts.stroke_join.value(),
            )
            first = False
        if parts.stroke_dash:
            writer.write(
                "" if first else ", ", "stroke_dash=", parts.stroke_dash.value()
            )
            first = False
        if parts.corner_radius:
            writer.write(
                "" if first else ", ",
                "corner_radius=",
                parts.corner_radius.value(),
            )
            first = False
        if parts.text_color:
            writer.write("" if first else ", ", "text_color=", parts.text_color)
            first = False
        if parts.font:
            writer.write("" if first else ", ", "font=", parts.font.value())
            first = False
        if parts.font_size:
            writer.write(
                "" if first else ", ", "font_size=", parts.font_size.value()
            )
            first = False
        if parts.font_weight:
            writer.write(
                "" if first else ", ", "font_weight=", parts.font_weight.value()
            )
            first = False
        if parts.italic:
            writer.write("" if first else ", ", "italic=", parts.italic.value())
            first = False
        if parts.line_spacing:
            writer.write(
                "" if first else ", ",
                "line_spacing=",
                parts.line_spacing.value(),
            )
            first = False
        if parts.text_alignment:
            writer.write(
                "" if first else ", ",
                "text_alignment=",
                parts.text_alignment.value(),
            )
            first = False
        if parts.tint:
            writer.write("" if first else ", ", "tint=", parts.tint)
            first = False
        if parts.opacity:
            writer.write(
                "" if first else ", ", "opacity=", parts.opacity.value()
            )
            first = False
        if parts.blend_mode:
            writer.write(
                "" if first else ", ", "blend_mode=", parts.blend_mode.value()
            )
            first = False
        if parts.shadow:
            writer.write("" if first else ", ", "shadow=", parts.shadow)
            first = False
        if parts.shadow_offset:
            writer.write(
                "" if first else ", ",
                "shadow_offset=",
                parts.shadow_offset.value(),
            )
            first = False
        if parts.shadow_blur:
            writer.write(
                "" if first else ", ", "shadow_blur=", parts.shadow_blur.value()
            )
            first = False
        if parts.shadow_spread:
            writer.write(
                "" if first else ", ",
                "shadow_spread=",
                parts.shadow_spread.value(),
            )
            first = False
        if parts.shadow_inset:
            writer.write(
                "" if first else ", ",
                "shadow_inset=",
                parts.shadow_inset.value(),
            )
            first = False
        if parts.shadow_follows_transform:
            writer.write(
                "" if first else ", ",
                "shadow_follows_transform=",
                parts.shadow_follows_transform.value(),
            )
            first = False
        if parts.shadow_enabled:
            writer.write(
                "" if first else ", ",
                "shadow_enabled=",
                parts.shadow_enabled.value(),
            )
        writer.write(")")

    def _resolved(self, colors: ColorScheme) -> _ResolvedStyle:
        """This style applied to the default style, its roles taken from
        `colors`: every part decided."""
        var resolved = _ResolvedStyle()
        resolved.apply(self, colors)
        return resolved^


def _layered(own: _StyleParts, base: Style) -> Style:
    """The style with parts `own` layered over `base`: `over`'s work, which
    `with` does on parts it hasn't wrapped, so it builds one style."""
    var layered = base._parts[].copy()
    if own.fill:
        layered.fill = own.fill
    if own.fill_enabled:
        layered.fill_enabled = own.fill_enabled
    if own.stroke:
        layered.stroke = own.stroke
    if own.stroke_thickness:
        layered.stroke_thickness = own.stroke_thickness
    if own.stroke_enabled:
        layered.stroke_enabled = own.stroke_enabled
    if own.stroke_alignment:
        layered.stroke_alignment = own.stroke_alignment
    if own.stroke_cap:
        layered.stroke_cap = own.stroke_cap
    if own.stroke_join:
        layered.stroke_join = own.stroke_join
    if own.stroke_dash:
        layered.stroke_dash = own.stroke_dash
    if own.corner_radius:
        layered.corner_radius = own.corner_radius
    if own.text_color:
        layered.text_color = own.text_color
    if own.font:
        layered.font = own.font
    if own.font_size:
        layered.font_size = own.font_size
    if own.font_weight:
        layered.font_weight = own.font_weight
    if own.italic:
        layered.italic = own.italic
    if own.line_spacing:
        layered.line_spacing = own.line_spacing
    if own.text_alignment:
        layered.text_alignment = own.text_alignment
    if own.tint:
        layered.tint = own.tint
    if own.opacity:
        layered.opacity = own.opacity
    if own.blend_mode:
        layered.blend_mode = own.blend_mode
    if own.shadow:
        layered.shadow = own.shadow
    if own.shadow_offset:
        layered.shadow_offset = own.shadow_offset
    if own.shadow_blur:
        layered.shadow_blur = own.shadow_blur
    if own.shadow_spread:
        layered.shadow_spread = own.shadow_spread
    if own.shadow_inset:
        layered.shadow_inset = own.shadow_inset
    if own.shadow_follows_transform:
        layered.shadow_follows_transform = own.shadow_follows_transform
    if own.shadow_enabled:
        layered.shadow_enabled = own.shadow_enabled
    # What applying this style after `base` would undo: naming a part
    # switches it back on.
    if own.fill and not own.fill_enabled:
        layered.fill_enabled = None
    if (own.stroke or own.stroke_thickness) and not own.stroke_enabled:
        layered.stroke_enabled = None
    # `Bool(...)` around each: `or` over an `Optional[Bool]` gives an
    # `Optional[Bool]`, and `not` an `Optional(False)`, which is true.
    var shadow_named = (
        Bool(own.shadow)
        or Bool(own.shadow_offset)
        or Bool(own.shadow_blur)
        or Bool(own.shadow_spread)
        or Bool(own.shadow_inset)
        or Bool(own.shadow_follows_transform)
    )
    if shadow_named and not Bool(own.shadow_enabled):
        layered.shadow_enabled = None
    return Style(_parts=layered^)


@fieldwise_init
struct _StyleParts(Copyable, Equatable, Movable):
    """A `Style`'s parts, which it keeps behind an `ArcPointer`: copying or
    dropping a style then costs a reference count rather than a branch for
    each part, which keeps the code a program compiles small. Never changed
    once wrapped, so styles share one without copying it."""

    var fill: OptionalFill
    var fill_enabled: Optional[Bool]
    var stroke: OptionalColor
    var stroke_thickness: OptionalNumber
    var stroke_enabled: Optional[Bool]
    var stroke_alignment: Optional[StrokeAlign]
    var stroke_cap: Optional[StrokeCap]
    var stroke_join: Optional[StrokeJoin]
    var stroke_dash: Optional[StrokeDash]
    var corner_radius: OptionalNumber
    var text_color: OptionalColor
    var font: Optional[Font]
    var font_size: OptionalNumber
    var font_weight: Optional[FontWeight]
    var italic: Optional[Bool]
    var line_spacing: OptionalNumber
    var text_alignment: Optional[TextAlign]
    var tint: OptionalColor
    var opacity: OptionalNumber
    var blend_mode: Optional[BlendMode]
    var shadow: OptionalColor
    var shadow_offset: Optional[Vector]
    var shadow_blur: OptionalNumber
    var shadow_spread: OptionalNumber
    var shadow_inset: Optional[Bool]
    var shadow_follows_transform: Optional[Bool]
    var shadow_enabled: Optional[Bool]

    def __eq__(self, other: Self) -> Bool:
        return (
            self.fill == other.fill
            and self.fill_enabled == other.fill_enabled
            and self.stroke == other.stroke
            and self.stroke_thickness._value == other.stroke_thickness._value
            and self.stroke_enabled == other.stroke_enabled
            and self.stroke_alignment == other.stroke_alignment
            and self.stroke_cap == other.stroke_cap
            and self.stroke_join == other.stroke_join
            and self.stroke_dash == other.stroke_dash
            and self.corner_radius._value == other.corner_radius._value
            and self.text_color == other.text_color
            and self.font == other.font
            and self.font_size._value == other.font_size._value
            and self.font_weight == other.font_weight
            and self.italic == other.italic
            and self.line_spacing._value == other.line_spacing._value
            and self.text_alignment == other.text_alignment
            and self.tint == other.tint
            and self.opacity._value == other.opacity._value
            and self.blend_mode == other.blend_mode
            and self.shadow == other.shadow
            and self.shadow_offset == other.shadow_offset
            and self.shadow_blur._value == other.shadow_blur._value
            and self.shadow_spread._value == other.shadow_spread._value
            and self.shadow_inset == other.shadow_inset
            and self.shadow_follows_transform == other.shadow_follows_transform
            and self.shadow_enabled == other.shadow_enabled
        )


struct _ResolvedStyle(Copyable, ImplicitlyCopyable, Movable):
    """A style with every part decided: what the canvas holds and draws with.

    A `Style` is resolved into one when it is applied. Its constructor takes
    the same keywords as `Style`'s, with the same defaults, so the library
    builds the looks it draws with directly.

    A colour set by role keeps the role beside the colour it resolved to, so
    `_resolve_roles` can take it from a new colour scheme: the canvas calls it
    when the scheme changes, when a frame starts, and when a `with
    canvas.style(...)` block ends. Commands are recorded with the colours,
    never the roles, so what was drawn keeps its colours.
    """

    var fill_color: Color
    var fill_role: Optional[ColorRole]
    """The role `fill_color` was taken from, if it was set by role."""
    var fill_source: Optional[StyleFill]
    """Paints the fill instead of `fill_color` while set; `fill_color` is
    kept for when it is cleared."""
    var fill_enabled: Bool
    var stroke_color: Color
    var stroke_role: Optional[ColorRole]
    var stroke_thickness: Float64
    var stroke_enabled: Bool
    var stroke_alignment: StrokeAlign
    """Where a region's stroke sits against its edge; `INSIDE` unless
    set. Lines and curves are always stroked centred."""
    var stroke_cap: StrokeCap
    """How the open ends of lines and curves are finished; `FLAT` unless
    set. Regions' strokes and closed curves have no ends, unless dashed."""
    var stroke_join: StrokeJoin
    """How a stroke turns a corner; `MITER` unless set."""
    var stroke_dash: StrokeDash
    """How the stroke is broken into dashes; `SOLID` unless set."""
    var corner_radius: Float64
    """How far the shapes the canvas builds from numbers are rounded, in
    world units; 0 is sharp. A shape value keeps its own."""
    var text_color: Color
    var text_role: Optional[ColorRole]
    var font: Optional[Font]
    """The face text is drawn in; none for the packaged Noto Sans."""
    var font_size: Float64
    var font_weight: FontWeight
    var italic: Bool
    var line_spacing: Float64
    """From one baseline to the next, as a multiple of the font's own line
    height."""
    var text_alignment: TextAlign
    var tint: Color
    var tint_role: Optional[ColorRole]
    var opacity: Float64
    var blend_mode: BlendMode
    var shadow_color: Color
    var shadow_role: Optional[ColorRole]
    var shadow_offset: Vector
    var shadow_blur: Float64
    var shadow_spread: Float64
    var shadow_inset: Bool
    var shadow_follows_transform: Bool
    var shadow_enabled: Bool

    def __init__(
        out self,
        *,
        fill: Optional[Color] = None,
        fill_gradient: Optional[Gradient] = None,
        fill_enabled: Optional[Bool] = None,
        stroke: Optional[Color] = None,
        stroke_thickness: OptionalNumber = None,
        stroke_enabled: Optional[Bool] = None,
        stroke_alignment: StrokeAlign = StrokeAlign.INSIDE,
        stroke_cap: StrokeCap = StrokeCap.FLAT,
        stroke_join: StrokeJoin = StrokeJoin.MITER,
        stroke_dash: StrokeDash = StrokeDash.SOLID,
        corner_radius: OptionalNumber = None,
        text_color: Color = Color.BLACK,
        font: Optional[Font] = None,
        font_size: OptionalNumber = None,
        font_weight: FontWeight = FontWeight.REGULAR,
        italic: Bool = False,
        line_spacing: OptionalNumber = None,
        text_alignment: TextAlign = TextAlign.CENTER,
        tint: Color = Color.WHITE,
        opacity: OptionalNumber = None,
        blend_mode: BlendMode = BlendMode.NORMAL,
        shadow: Optional[Color] = None,
        shadow_offset: Optional[Vector] = None,
        shadow_blur: OptionalNumber = None,
        shadow_spread: OptionalNumber = None,
        shadow_inset: Optional[Bool] = None,
        shadow_follows_transform: Bool = False,
        shadow_enabled: Optional[Bool] = None,
    ):
        self.fill_color = fill.or_else(Color.WHITE)
        self.fill_role = None
        self.fill_source = None
        if fill_gradient:
            self.fill_source = StyleFill(fill_gradient.value())
        self.fill_enabled = fill_enabled.or_else(
            Bool(fill) or Bool(fill_gradient)
        )
        self.stroke_color = stroke.or_else(Color.BLACK)
        self.stroke_role = None
        self.stroke_thickness = stroke_thickness.or_else(1.0)
        self.stroke_enabled = stroke_enabled.or_else(True)
        self.stroke_alignment = stroke_alignment
        self.stroke_cap = stroke_cap
        self.stroke_join = stroke_join
        self.stroke_dash = stroke_dash
        self.corner_radius = corner_radius.or_else(0.0)
        self.text_color = text_color
        self.text_role = None
        self.font = font
        self.font_size = font_size.or_else(16.0)
        self.font_weight = font_weight
        self.italic = italic
        self.line_spacing = line_spacing.or_else(1.0)
        self.text_alignment = text_alignment
        self.tint = tint
        self.tint_role = None
        self.opacity = opacity.or_else(1.0)
        self.blend_mode = blend_mode
        self.shadow_color = shadow.or_else(Color(0, 0, 0, 96))
        self.shadow_role = None
        self.shadow_offset = shadow_offset.or_else(Vector(4, -4))
        self.shadow_blur = shadow_blur.or_else(8.0)
        self.shadow_spread = shadow_spread.or_else(0.0)
        self.shadow_inset = shadow_inset.or_else(False)
        self.shadow_follows_transform = shadow_follows_transform
        self.shadow_enabled = shadow_enabled.or_else(
            Bool(shadow)
            or Bool(shadow_offset)
            or Bool(shadow_blur)
            or Bool(shadow_spread)
            or Bool(shadow_inset)
        )

    @staticmethod
    def _starting(colors: ColorScheme) -> Self:
        """The style a canvas starts from: its colours taken by role from
        `colors`, so they follow the canvas's scheme. The fill is
        `ColorRole.PRIMARY`, switched off; the stroke and the text are
        `ColorRole.ON_SURFACE`."""
        var style = _ResolvedStyle()
        style.set_fill_color(ColorRole.PRIMARY, colors)
        style.set_stroke_color(ColorRole.ON_SURFACE, colors)
        style.set_text_color(ColorRole.ON_SURFACE, colors)
        return style^

    def apply(mut self, style: Style, colors: ColorScheme):
        """Apply `style`'s parts to this style, its colour roles taken from
        `colors`, as the canvas's style calls of the same names would apply
        them, each `*_enabled` after the parts it switches, so an explicit
        `False` wins. A fill colour clears the gradient, pattern, or shader,
        and each of those keeps the colour, as `canvas.fill`'s overloads
        do."""
        ref parts = style._parts[]
        if parts.fill._gradient:
            self.set_fill_source(StyleFill(parts.fill._gradient.value()))
        elif parts.fill._pattern:
            self.set_fill_source(StyleFill(parts.fill._pattern.value()))
        elif parts.fill._shader:
            self.set_fill_source(StyleFill(parts.fill._shader.value()))
        elif parts.fill:
            self.set_fill_color(parts.fill._color, colors)
            self.fill_source = None
            self.fill_enabled = True
        if parts.stroke:
            self.set_stroke_color(parts.stroke, colors)
            self.stroke_enabled = True
        if parts.stroke_thickness:
            self.stroke_thickness = parts.stroke_thickness.value()
            self.stroke_enabled = True
        if parts.fill_enabled:
            self.fill_enabled = parts.fill_enabled.value()
        if parts.stroke_enabled:
            self.stroke_enabled = parts.stroke_enabled.value()
        if parts.stroke_alignment:
            self.stroke_alignment = parts.stroke_alignment.value()
        if parts.stroke_cap:
            self.stroke_cap = parts.stroke_cap.value()
        if parts.stroke_join:
            self.stroke_join = parts.stroke_join.value()
        if parts.stroke_dash:
            self.stroke_dash = parts.stroke_dash.value()
        if parts.corner_radius:
            self.corner_radius = parts.corner_radius.value()
        if parts.text_color:
            self.set_text_color(parts.text_color, colors)
        if parts.font:
            self.font = parts.font
        if parts.font_size:
            self.font_size = parts.font_size.value()
        if parts.font_weight:
            self.font_weight = parts.font_weight.value()
        if parts.italic:
            self.italic = parts.italic.value()
        if parts.line_spacing:
            self.line_spacing = parts.line_spacing.value()
        if parts.text_alignment:
            self.text_alignment = parts.text_alignment.value()
        if parts.tint:
            self.set_tint(parts.tint, colors)
        if parts.opacity:
            self.opacity = parts.opacity.value()
        if parts.blend_mode:
            self.blend_mode = parts.blend_mode.value()
        if parts.shadow:
            self.set_shadow_color(parts.shadow, colors)
            self.shadow_enabled = True
        if parts.shadow_offset:
            self.shadow_offset = parts.shadow_offset.value()
            self.shadow_enabled = True
        if parts.shadow_blur:
            self.shadow_blur = parts.shadow_blur.value()
            self.shadow_enabled = True
        if parts.shadow_spread:
            self.shadow_spread = parts.shadow_spread.value()
            self.shadow_enabled = True
        if parts.shadow_inset:
            self.shadow_inset = parts.shadow_inset.value()
            self.shadow_enabled = True
        if parts.shadow_follows_transform:
            self.shadow_follows_transform = (
                parts.shadow_follows_transform.value()
            )
            self.shadow_enabled = True
        if parts.shadow_enabled:
            self.shadow_enabled = parts.shadow_enabled.value()

    def set_fill_color(mut self, color: OptionalColor, colors: ColorScheme):
        """Set the fill colour to `color`, a role taken from `colors` and
        kept. Only call it when a colour or a role was given."""
        self.fill_color = color.resolve(colors)
        self.fill_role = color.role()

    def set_fill_source(mut self, source: StyleFill):
        """Paint the fill with `source`, replacing any other, and switch it
        on. The fill colour is kept."""
        self.fill_source = source
        self.fill_enabled = True

    def set_stroke_color(mut self, color: OptionalColor, colors: ColorScheme):
        """Set the stroke colour, as `set_fill_color` sets the fill's."""
        self.stroke_color = color.resolve(colors)
        self.stroke_role = color.role()

    def set_text_color(mut self, color: OptionalColor, colors: ColorScheme):
        """Set the text colour, as `set_fill_color` sets the fill's."""
        self.text_color = color.resolve(colors)
        self.text_role = color.role()

    def set_tint(mut self, color: OptionalColor, colors: ColorScheme):
        """Set the tint, as `set_fill_color` sets the fill colour."""
        self.tint = color.resolve(colors)
        self.tint_role = color.role()

    def set_shadow_color(mut self, color: OptionalColor, colors: ColorScheme):
        """Set the shadow colour, as `set_fill_color` sets the fill's."""
        self.shadow_color = color.resolve(colors)
        self.shadow_role = color.role()

    def _resolve_roles(mut self, colors: ColorScheme):
        """Take each colour set by role from `colors` again, for a colour
        scheme that has changed since it was set."""
        if self.fill_role:
            self.fill_color = colors[self.fill_role.value()]
        if self.stroke_role:
            self.stroke_color = colors[self.stroke_role.value()]
        if self.text_role:
            self.text_color = colors[self.text_role.value()]
        if self.tint_role:
            self.tint = colors[self.tint_role.value()]
        if self.shadow_role:
            self.shadow_color = colors[self.shadow_role.value()]

    def _drop_roles(mut self):
        """Keep each colour as it is and forget the role it was taken from,
        so `_resolve_roles` leaves it alone: for a look the library resolved
        and adjusted itself, such as a widget's faded colours."""
        self.fill_role = None
        self.stroke_role = None
        self.text_role = None
        self.tint_role = None
        self.shadow_role = None

    def _fill_source(self) -> Optional[FillSource]:
        """What paints a command's fill in place of its colour, if anything
        does."""
        if not self.fill_source:
            return None
        ref source = self.fill_source.value()
        if source.isa[Gradient]():
            return FillSource(source[Gradient])
        if source.isa[_ShaderPaint]():
            return FillSource(_ShaderFill(source[_ShaderPaint], Color.WHITE))
        # The image's backend id is interned when the command is recorded
        # (`Canvas._record`).
        ref pattern = source[Pattern]
        return FillSource(
            _ImageFill(
                pattern._image,
                0,
                pattern._width,
                pattern._height,
                pattern._cover,
                Color.WHITE,
            )
        )

    def _fill_gradient(self) -> Optional[Gradient]:
        """The gradient the fill paints, if it paints one."""
        if self.fill_source and self.fill_source.value().isa[Gradient]():
            return self.fill_source.value()[Gradient]
        return None

    def _paint(self) -> Paint:
        """What a command recorded in this style paints with: a dash preset
        resolved against the thickness, and `DOTTED`'s dots round."""
        var cap = self.stroke_cap
        if self.stroke_dash._is_dotted():
            cap = StrokeCap.ROUND
        var thickness = max(self.stroke_thickness, 0.0)
        return Paint(
            fill_color=self.fill_color,
            fill_source=self._fill_source(),
            fill_enabled=self.fill_enabled,
            stroke_color=self.stroke_color,
            stroke_thickness=thickness,
            stroke_enabled=self.stroke_enabled,
            stroke_alignment=self.stroke_alignment,
            stroke_cap=cap,
            stroke_join=self.stroke_join,
            stroke_dash=self.stroke_dash._resolved(thickness),
            blend_mode=self.blend_mode,
            shadow_color=self.shadow_color,
            shadow_offset=self.shadow_offset,
            shadow_blur=self.shadow_blur,
            shadow_spread=self.shadow_spread,
            shadow_inset=self.shadow_inset,
            shadow_follows_transform=self.shadow_follows_transform,
            shadow_enabled=self.shadow_enabled,
        )

    def _text_style(self) -> TextStyle:
        """How text recorded or measured in this style is set."""
        return TextStyle(
            font=self.font,
            font_size=self.font_size,
            font_weight=self.font_weight,
            italic=self.italic,
            line_spacing=self.line_spacing,
            text_alignment=self.text_alignment,
            text_color=self.text_color,
        )
