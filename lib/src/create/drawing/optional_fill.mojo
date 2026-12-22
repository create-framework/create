"""`OptionalFill`, the type of `Style`'s `fill=` keyword."""

from std.collections import Optional

from create.color.color import Color
from create.color.color_role import ColorRole
from create.color.optional_color import OptionalColor
from create.image.shader import Shader
from .gradient import Gradient
from ._shader_paint import _ShaderPaint


struct OptionalFill(
    Boolable, Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """A fill that may be left out: a `Color`, a `ColorRole` that the colour
    scheme turns into a colour, a `Gradient`, a `Shader`, or `None`.

    It is the type of the `fill=` keyword of `Style` and `canvas.style`, so
    each of `fill=Color.RED`, `fill=ColorRole.PRIMARY`, `fill=gradient`,
    `fill=shader`, and `fill=None` works, as `canvas.fill` takes a colour, a
    gradient, or a shader. A program passes one of them and never names the
    type. A shader is copied when it is given, as `canvas.fill` copies it.

    `OptionalColor` can't take a gradient, and a gradient wouldn't become an
    `Optional` of anything wider in one step, since Mojo makes only one
    conversion.

    It is true when a colour, a role, a gradient, or a shader was given.
    """

    var _color: OptionalColor
    """The colour or role given, if one was."""
    var _gradient: Optional[Gradient]
    """The gradient given, if one was."""
    var _shader: Optional[_ShaderPaint]
    """The shader given, if one was."""

    @implicit
    def __init__(out self, color: Color):
        self._color = color
        self._gradient = None
        self._shader = None

    @implicit
    def __init__(out self, role: ColorRole):
        self._color = role
        self._gradient = None
        self._shader = None

    @implicit
    def __init__(out self, color: OptionalColor):
        self._color = color
        self._gradient = None
        self._shader = None

    @implicit
    def __init__(out self, color: Optional[Color]):
        self._color = color
        self._gradient = None
        self._shader = None

    @implicit
    def __init__(out self, gradient: Gradient):
        self._color = None
        self._gradient = gradient
        self._shader = None

    @implicit
    def __init__[S: Shader](out self, shader: S):
        self._color = None
        self._gradient = None
        self._shader = _ShaderPaint.of(shader)

    @implicit
    def __init__(out self, none: NoneType._mlir_type):
        self._color = None
        self._gradient = None
        self._shader = None

    def __bool__(self) -> Bool:
        """Whether a colour, a role, a gradient, or a shader was given."""
        return Bool(self._color) or Bool(self._gradient) or Bool(self._shader)

    def __eq__(self, other: OptionalFill) -> Bool:
        return (
            self._color == other._color
            and self._gradient == other._gradient
            and self._shader == other._shader
        )

    def __ne__(self, other: OptionalFill) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        if self._gradient:
            writer.write(self._gradient.value())
        elif self._shader:
            writer.write("Shader")
        else:
            writer.write(self._color)
