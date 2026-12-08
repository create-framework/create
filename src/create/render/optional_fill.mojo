"""`OptionalFill`, the type of `Style`'s `fill=` keyword."""

from std.collections import Optional

from create.color.color import Color
from create.color.color_role import ColorRole
from create.color.optional_color import OptionalColor
from .gradient import Gradient


struct OptionalFill(
    Boolable, Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """A fill that may be left out: a `Color`, a `ColorRole` that the colour
    scheme turns into a colour, a `Gradient`, or `None`.

    It is the type of the `fill=` keyword of `Style` and `canvas.style`, so
    each of `fill=Color.RED`, `fill=ColorRole.PRIMARY`, `fill=gradient` and
    `fill=None` works, as `canvas.set_fill` takes a colour or a gradient. A
    program passes one of them and never names the type.

    `OptionalColor` can't take a gradient, and a gradient wouldn't become an
    `Optional` of anything wider in one step, since Mojo makes only one
    conversion.

    It is true when a colour, a role or a gradient was given.
    """

    var _color: OptionalColor
    """The colour or role given, if one was."""
    var _gradient: Optional[Gradient]
    """The gradient given, if one was."""

    @implicit
    def __init__(out self, color: Color):
        self._color = color
        self._gradient = None

    @implicit
    def __init__(out self, role: ColorRole):
        self._color = role
        self._gradient = None

    @implicit
    def __init__(out self, color: OptionalColor):
        self._color = color
        self._gradient = None

    @implicit
    def __init__(out self, color: Optional[Color]):
        self._color = color
        self._gradient = None

    @implicit
    def __init__(out self, gradient: Gradient):
        self._color = None
        self._gradient = gradient

    @implicit
    def __init__(out self, none: NoneType._mlir_type):
        self._color = None
        self._gradient = None

    def __bool__(self) -> Bool:
        """Whether a colour, a role or a gradient was given."""
        return Bool(self._color) or Bool(self._gradient)

    def __eq__(self, other: OptionalFill) -> Bool:
        return self._color == other._color and self._gradient == other._gradient

    def __ne__(self, other: OptionalFill) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        if self._gradient:
            writer.write(self._gradient.value())
        else:
            writer.write(self._color)
