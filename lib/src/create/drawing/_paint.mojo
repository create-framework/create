"""What a recorded command paints with, resolved from the `Style` at record
time.

A `Style` is the program's: everything the next render call might use, text
and rounding included. A command needs only what its replay reads, so
`RenderCommand` keeps a `Paint` (fill, stroke, shadow, blend mode) and a text
command's payload a `TextStyle`. Tint and opacity are folded into the colours
when the command is built, so neither survives into either.
"""

from std.collections import Optional
from std.utils import Variant

from .text_align import TextAlign
from .stroke_align import StrokeAlign
from .stroke_cap import StrokeCap
from .stroke_join import StrokeJoin
from .stroke_dash import StrokeDash
from create.color.blend_mode import BlendMode
from create.color.color import Color
from create.drawing.gradient import Gradient
from ._image_fill import _ImageFill
from ._shader_paint import _ShaderFill
from create.math.vector import Vector
from create.text.font import Font
from create.text.font_weight import FontWeight


comptime FillSource = Variant[Gradient, _ImageFill, _ShaderFill]
"""What paints a fill in place of its colour: a gradient, an image, or a
program's own shader."""


@fieldwise_init
struct Paint(Copyable, ImplicitlyCopyable, Movable):
    """A command's fill, stroke, shadow, and blend mode, named as on
    `Style`."""

    var fill_color: Color
    var fill_source: Optional[FillSource]
    """Paints the fill instead of `fill_color` while set."""
    var fill_enabled: Bool
    var stroke_color: Color
    var stroke_thickness: Float64
    var stroke_enabled: Bool
    var stroke_alignment: StrokeAlign
    var stroke_cap: StrokeCap
    var stroke_join: StrokeJoin
    var stroke_dash: StrokeDash
    """Resolved to explicit lengths (`StrokeDash._resolved`) when the
    command is recorded."""
    var blend_mode: BlendMode
    var shadow_color: Color
    var shadow_offset: Vector
    var shadow_blur: Float64
    var shadow_spread: Float64
    var shadow_inset: Bool
    var shadow_follows_transform: Bool
    var shadow_enabled: Bool

    def _fill_visible(self) -> Bool:
        """Whether the fill actually paints anything.

        `fill_enabled` alone isn't enough: a fully transparent color, a
        gradient whose every stop is, an empty image, or an image or a shader
        under a transparent tint paints nothing either, and every rasteriser
        gate should skip that work rather than render an invisible fill.
        """
        if not self.fill_enabled:
            return False
        if self.fill_source:
            ref source = self.fill_source.value()
            if source.isa[Gradient]():
                return source[Gradient]._visible()
            if source.isa[_ImageFill]():
                return source[_ImageFill]._visible()
            return source[_ShaderFill]._visible()
        return self.fill_color.alpha > 0

    def _fill_gradient(self) -> Optional[Gradient]:
        """The gradient the fill paints, if it paints one."""
        if self.fill_source and self.fill_source.value().isa[Gradient]():
            return self.fill_source.value()[Gradient]
        return None

    def _fill_image(self) -> Optional[_ImageFill]:
        """The image the fill paints, if it paints one."""
        if self.fill_source and self.fill_source.value().isa[_ImageFill]():
            return self.fill_source.value()[_ImageFill]
        return None

    def _fill_shader(self) -> Optional[_ShaderFill]:
        """The program's shader the fill paints, if it paints one."""
        if self.fill_source and self.fill_source.value().isa[_ShaderFill]():
            return self.fill_source.value()[_ShaderFill]
        return None

    def _stroke_visible(self) -> Bool:
        """Whether the stroke actually paints anything.

        `stroke_enabled` alone isn't enough: a fully transparent colour or a
        zero thickness paints nothing either, and every rasteriser gate
        should skip that work rather than render an invisible stroke.
        """
        return (
            self.stroke_enabled
            and self.stroke_color.alpha > 0
            and self.stroke_thickness > 0
        )

    def _stroke_dashed(self) -> Bool:
        """Whether the stroke paints, broken into dashes: the replays draw
        such a stroke as dashes along its middle (`_dash.mojo`)."""
        return self._stroke_visible() and not self.stroke_dash._is_solid()

    def _shadow_visible(self) -> Bool:
        """Whether the shadow actually paints anything.

        Like `_fill_visible`: switched on and not fully transparent. Which
        kinds cast one (and which ignore `shadow_inset`) is the backends'
        call, not the paint's.
        """
        return self.shadow_enabled and self.shadow_color.alpha > 0


@fieldwise_init
struct TextStyle(Copyable, ImplicitlyCopyable, Movable):
    """How text is set and coloured: the face (none for the packaged Noto
    Sans), its size in world units, weight, slant, line spacing, alignment,
    and colour.
    What a text command carries and what `TextRenderer` lays out with."""

    var font: Optional[Font]
    var font_size: Float64
    var font_weight: FontWeight
    var italic: Bool
    var line_spacing: Float64
    """A multiple of the font's own line height."""
    var text_alignment: TextAlign
    var text_color: Color
