"""`ColorRole`, a colour named by what it is for in a `ColorScheme`."""

from std.reflection import call_location

from create._stop import _stop
from create.math.number import Number
from create.math.optional_number import OptionalNumber

from .color import _rounded, _whole_alpha


struct ColorRole(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """A colour named by what it is for, such as `ColorRole.PRIMARY`, rather
    than by its channels: the colour scheme in use decides which colour it is.

    A `Style` takes a role wherever it takes a colour, so a look can be
    written once and follow the scheme:

    ```mojo
    # In `__init__`, building the `banner` field: a strip in the scheme's
    # primary colour, whichever scheme is in use.
    var banner = Style(
        fill=ColorRole.PRIMARY, text_color=ColorRole.ON_PRIMARY
    )
    ```

    The role takes its colour from the colour scheme in use: on the canvas,
    from `canvas.color_scheme()`, again whenever `canvas.set_color_scheme`
    changes it, so what is drawn after a change is in the new scheme's
    colour; on a widget styled with it, from the `UI`'s scheme. There is a role for each of
    `ColorScheme`'s colours, named as its field is, in capitals:
    `ColorRole.SURFACE_CONTAINER` is `scheme.surface_container`.

    A role can be translucent, whichever colour the scheme gives it:
    `ColorRole.PRIMARY.with(alpha=128)`, or `with_opacity(0.5)`, as for a
    `Color`.
    """

    var _value: Int
    var _alpha: Optional[UInt8]
    """The alpha the colour gets, or `None` for the scheme's own."""

    comptime PRIMARY = ColorRole(0)
    comptime ON_PRIMARY = ColorRole(1)
    comptime PRIMARY_CONTAINER = ColorRole(2)
    comptime ON_PRIMARY_CONTAINER = ColorRole(3)
    comptime SECONDARY = ColorRole(4)
    comptime ON_SECONDARY = ColorRole(5)
    comptime SECONDARY_CONTAINER = ColorRole(6)
    comptime ON_SECONDARY_CONTAINER = ColorRole(7)
    comptime TERTIARY = ColorRole(8)
    comptime ON_TERTIARY = ColorRole(9)
    comptime TERTIARY_CONTAINER = ColorRole(10)
    comptime ON_TERTIARY_CONTAINER = ColorRole(11)
    comptime ERROR = ColorRole(12)
    comptime ON_ERROR = ColorRole(13)
    comptime ERROR_CONTAINER = ColorRole(14)
    comptime ON_ERROR_CONTAINER = ColorRole(15)
    comptime SURFACE = ColorRole(16)
    comptime SURFACE_DIM = ColorRole(17)
    comptime SURFACE_BRIGHT = ColorRole(18)
    comptime ON_SURFACE = ColorRole(19)
    comptime ON_SURFACE_VARIANT = ColorRole(20)
    comptime SURFACE_CONTAINER_LOWEST = ColorRole(21)
    comptime SURFACE_CONTAINER_LOW = ColorRole(22)
    comptime SURFACE_CONTAINER = ColorRole(23)
    comptime SURFACE_CONTAINER_HIGH = ColorRole(24)
    comptime SURFACE_CONTAINER_HIGHEST = ColorRole(25)
    comptime OUTLINE = ColorRole(26)
    comptime OUTLINE_VARIANT = ColorRole(27)
    comptime BACKGROUND = ColorRole(28)
    comptime ON_BACKGROUND = ColorRole(29)
    comptime SURFACE_RAISED = ColorRole(30)

    @always_inline
    def __init__(out self, value: Int):
        """The role numbered `value`, from 0 to 30 in the order of the
        constants, such as to show them all. Any other number stops the
        program."""
        if not (0 <= value <= 30):
            _stop(
                "ColorRole",
                String("value must be from 0 to 30, got ", value),
                call_location(),
            )
        self._value = value
        self._alpha = None

    def value(self) -> Int:
        """The role's number, which `ColorRole(value)` turns back into it,
        without the alpha it was given."""
        return self._value

    def `with`(self, *, alpha: OptionalNumber = None) -> Self:
        """This role with its colour's alpha changed, from 0 (invisible) to
        255 (opaque): `ColorRole.PRIMARY.with(alpha=128)` is the scheme's
        primary colour, half transparent.

        The alpha is rounded to a whole number and kept from 0 to 255. It is
        not a fraction: `with_opacity(0.5)` takes one from 0 to 1, and
        `with(alpha=0.5)` doesn't compile.
        """
        var changed = self
        if alpha:
            changed._alpha = _rounded(alpha.value())
        return changed

    @always_inline
    def `with`(self, *, alpha: FloatLiteral) -> Self:
        """This role with the alpha written out, such as `with(alpha=128.0)`.
        One between 0 and 1 doesn't compile, since it would be invisible: use
        `with_opacity(0.5)`."""
        var changed = self
        changed._alpha = _whole_alpha(alpha)
        return changed

    def with_opacity(self, opacity: Number) -> Self:
        """This role with its colour's alpha set from a fraction: 0 is
        invisible, 1 opaque. An `opacity` outside them gives the nearer of the
        two, and NaN gives 0."""
        return self.`with`(alpha=OptionalNumber(Float64(opacity) * 255))

    def __eq__(self, other: ColorRole) -> Bool:
        return self._value == other._value and self._alpha == other._alpha

    def __ne__(self, other: ColorRole) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        self._write_name(writer)
        if self._alpha:
            writer.write(".with(alpha=", self._alpha.value(), ")")

    def _write_name[W: Writer](self, mut writer: W):
        if self._value == 0:
            writer.write("ColorRole.PRIMARY")
        elif self._value == 1:
            writer.write("ColorRole.ON_PRIMARY")
        elif self._value == 2:
            writer.write("ColorRole.PRIMARY_CONTAINER")
        elif self._value == 3:
            writer.write("ColorRole.ON_PRIMARY_CONTAINER")
        elif self._value == 4:
            writer.write("ColorRole.SECONDARY")
        elif self._value == 5:
            writer.write("ColorRole.ON_SECONDARY")
        elif self._value == 6:
            writer.write("ColorRole.SECONDARY_CONTAINER")
        elif self._value == 7:
            writer.write("ColorRole.ON_SECONDARY_CONTAINER")
        elif self._value == 8:
            writer.write("ColorRole.TERTIARY")
        elif self._value == 9:
            writer.write("ColorRole.ON_TERTIARY")
        elif self._value == 10:
            writer.write("ColorRole.TERTIARY_CONTAINER")
        elif self._value == 11:
            writer.write("ColorRole.ON_TERTIARY_CONTAINER")
        elif self._value == 12:
            writer.write("ColorRole.ERROR")
        elif self._value == 13:
            writer.write("ColorRole.ON_ERROR")
        elif self._value == 14:
            writer.write("ColorRole.ERROR_CONTAINER")
        elif self._value == 15:
            writer.write("ColorRole.ON_ERROR_CONTAINER")
        elif self._value == 16:
            writer.write("ColorRole.SURFACE")
        elif self._value == 17:
            writer.write("ColorRole.SURFACE_DIM")
        elif self._value == 18:
            writer.write("ColorRole.SURFACE_BRIGHT")
        elif self._value == 19:
            writer.write("ColorRole.ON_SURFACE")
        elif self._value == 20:
            writer.write("ColorRole.ON_SURFACE_VARIANT")
        elif self._value == 21:
            writer.write("ColorRole.SURFACE_CONTAINER_LOWEST")
        elif self._value == 22:
            writer.write("ColorRole.SURFACE_CONTAINER_LOW")
        elif self._value == 23:
            writer.write("ColorRole.SURFACE_CONTAINER")
        elif self._value == 24:
            writer.write("ColorRole.SURFACE_CONTAINER_HIGH")
        elif self._value == 25:
            writer.write("ColorRole.SURFACE_CONTAINER_HIGHEST")
        elif self._value == 26:
            writer.write("ColorRole.OUTLINE")
        elif self._value == 27:
            writer.write("ColorRole.OUTLINE_VARIANT")
        elif self._value == 28:
            writer.write("ColorRole.BACKGROUND")
        elif self._value == 29:
            writer.write("ColorRole.ON_BACKGROUND")
        else:
            writer.write("ColorRole.SURFACE_RAISED")
