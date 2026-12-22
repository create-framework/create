"""`OptionalFill`, the type of `Style`'s `fill=` keyword."""

from std.collections import Optional

from create.color.color import Color
from create.color.color_role import ColorRole
from create.color.optional_color import OptionalColor
from create.image.image import Image
from create.image.shader import Shader
from .gradient import Gradient
from .pattern import Pattern
from ._shader_paint import _ShaderPaint


struct OptionalFill(
    Boolable, Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """A fill that may be left out: a `Color`, a `ColorRole` that the colour
    scheme turns into a colour, a `Gradient`, a `Pattern`, an `Image`, a
    `Shader`, or `None`.

    It is the type of the `fill=` keyword of `Style` and `canvas.style`, so
    each of `fill=Color.RED`, `fill=ColorRole.PRIMARY`, `fill=gradient`,
    `fill=pattern`, `fill=image`, `fill=shader`, and `fill=None` works, as
    `canvas.fill` takes each of them. A program passes one of them and never
    names the type. An image covers each shape's bounding box, as
    `canvas.fill(image)` does, and a shader is copied when it is given, as
    `canvas.fill` copies it.

    `OptionalColor` can't take a gradient, and a gradient wouldn't become an
    `Optional` of anything wider in one step, since Mojo makes only one
    conversion.

    It is true when a colour, a role, a gradient, a pattern, an image, or a
    shader was given.
    """

    var _color: OptionalColor
    """The colour or role given, if one was."""
    var _gradient: Optional[Gradient]
    """The gradient given, if one was."""
    var _pattern: Optional[Pattern]
    """The pattern given, or the image as a covering one, if one was."""
    var _shader: Optional[_ShaderPaint]
    """The shader given, if one was."""

    @implicit
    def __init__(out self, color: Color):
        self._color = color
        self._gradient = None
        self._pattern = None
        self._shader = None

    @implicit
    def __init__(out self, role: ColorRole):
        self._color = role
        self._gradient = None
        self._pattern = None
        self._shader = None

    @implicit
    def __init__(out self, color: OptionalColor):
        self._color = color
        self._gradient = None
        self._pattern = None
        self._shader = None

    @implicit
    def __init__(out self, color: Optional[Color]):
        self._color = color
        self._gradient = None
        self._pattern = None
        self._shader = None

    @implicit
    def __init__(out self, gradient: Gradient):
        self._color = None
        self._gradient = gradient
        self._pattern = None
        self._shader = None

    @implicit
    def __init__(out self, pattern: Pattern):
        self._color = None
        self._gradient = None
        self._pattern = pattern
        self._shader = None

    @implicit
    def __init__(out self, image: Image):
        self._color = None
        self._gradient = None
        self._pattern = Pattern(_covering=image)
        self._shader = None

    @implicit
    def __init__[S: Shader](out self, shader: S):
        self._color = None
        self._gradient = None
        self._pattern = None
        self._shader = _ShaderPaint.of(shader)

    @implicit
    def __init__(out self, none: NoneType._mlir_type):
        self._color = None
        self._gradient = None
        self._pattern = None
        self._shader = None

    def __bool__(self) -> Bool:
        """Whether a colour, a role, a gradient, a pattern, an image, or a
        shader was given."""
        return (
            Bool(self._color)
            or Bool(self._gradient)
            or Bool(self._pattern)
            or Bool(self._shader)
        )

    def __eq__(self, other: OptionalFill) -> Bool:
        return (
            self._color == other._color
            and self._gradient == other._gradient
            and self._pattern == other._pattern
            and self._shader == other._shader
        )

    def __ne__(self, other: OptionalFill) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        if self._gradient:
            writer.write(self._gradient.value())
        elif self._pattern:
            writer.write(self._pattern.value())
        elif self._shader:
            writer.write("Shader")
        else:
            writer.write(self._color)
