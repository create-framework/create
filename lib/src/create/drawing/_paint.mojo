"""What a recorded command paints with, resolved from the `Style` at record
time.

A `Style` is the program's: everything the next render call might use, text
and rounding included. A command needs only what its replay reads, so
`RenderCommand` keeps a `Paint` (fill, stroke, shadow, blend mode) and a text
command's payload a `TextStyle`. Tint and opacity are folded into the colours
when the command is built, so neither survives into either.
"""

from std.collections import Optional

from create.geometry import Align
from .stroke_align import StrokeAlign
from .stroke_cap import StrokeCap
from .stroke_join import StrokeJoin
from .stroke_dash import StrokeDash
from create.color.blend_mode import BlendMode
from create.color.color import Color
from create.drawing.gradient import Gradient
from ._shader_paint import _ShaderPaint
from create.math.vector import Vector
from create.text.font import Font
from create.text.font_weight import FontWeight


@fieldwise_init
struct Paint(Copyable, ImplicitlyCopyable, Movable):
    """A command's fill, stroke, shadow, and blend mode, named as on
    `Style`."""

    var fill_color: Color
    var fill_gradient: Optional[Gradient]
    """Paints the fill instead of `fill_color` while set."""
    var fill_shader: Optional[_ShaderPaint]
    """Paints the fill instead of `fill_color` while set, a program's own
    shader; never set with `fill_gradient`."""
    var fill_shader_tint: Color
    """What the style's tint and opacity multiply a shader's colours by,
    white while they change nothing: unlike a colour or a gradient's stops,
    a shader's colours are known only when it is replayed."""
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

        `fill_enabled` alone isn't enough: a fully transparent color, or a
        gradient whose every stop is, paints nothing either, and every
        rasteriser gate should skip that work rather than render an
        invisible fill. A shader's colours are known only when it shades, so
        a shader fill is visible unless the tint or opacity hides it.
        """
        if not self.fill_enabled:
            return False
        if self.fill_shader:
            return self.fill_shader_tint.alpha > 0
        if self.fill_gradient:
            return self.fill_gradient.value()._visible()
        return self.fill_color.alpha > 0

    def _fill_per_pixel(self) -> Bool:
        """Whether the fill's colour changes from pixel to pixel: a gradient
        or a shader."""
        return Bool(self.fill_gradient) or Bool(self.fill_shader)

    def _clear_fill_paints(mut self):
        """Paint the fill in `fill_color` alone, dropping any gradient or
        shader: for a shadow, which is one colour."""
        self.fill_gradient = None
        self.fill_shader = None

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
    Sans), its size in world units, weight, slant, alignment, and colour.
    What a text command carries and what `TextRenderer` lays out with."""

    var font: Optional[Font]
    var font_size: Float64
    var font_weight: FontWeight
    var italic: Bool
    var text_alignment: Align
    var text_color: Color
