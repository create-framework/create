from std.math import abs, atan2, cos, isnan, max, min, pi, sin, sqrt
from create.math._not_on_gpu import refuse_on_gpu
from create.math.number import NumberOf, _name
from create.math.optional_number import OptionalNumberOf


def _channel[dtype: DType, //](v: Scalar[dtype]) -> UInt8:
    """Round a 0..1 channel to a byte, clamped."""
    return UInt8(Int(min(max(v, 0.0), 1.0) * 255.0 + 0.5))


def _linear[dtype: DType = .float64](v: UInt8) -> Scalar[dtype]:
    """Undo the sRGB transfer curve for one channel; `_encode` applies it."""
    var c = Scalar[dtype](Int(v)) / 255.0
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def _encode[dtype: DType, //](c: Scalar[dtype]) -> Scalar[dtype]:
    """Apply the sRGB transfer curve to one linear channel; `_linear` undoes
    it. The two thresholds are the standard's, 0.0031308 * 12.92 = 0.04045.
    """
    if c <= 0.0031308:
        return 12.92 * c
    return 1.055 * c ** (1.0 / 2.4) - 0.055


def _luminance[
    dtype: DType, //
](red: Scalar[dtype], green: Scalar[dtype], blue: Scalar[dtype]) -> Scalar[
    dtype
]:
    """WCAG relative luminance of three linear channels, as `_linear` gives
    them: what `Color.luminance` and the image filters measure."""
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue


def _cube_root[dtype: DType, //](x: Scalar[dtype]) -> Scalar[dtype]:
    return x ** (1.0 / 3.0) if x >= 0.0 else -((-x) ** (1.0 / 3.0))


def _oklab_to_linear[
    dtype: DType, //
](l: Scalar[dtype], a: Scalar[dtype], b: Scalar[dtype]) -> Tuple[
    Scalar[dtype], Scalar[dtype], Scalar[dtype]
]:
    """An OKLab colour as linear sRGB, each channel 0 to 1 when the screen
    can show it (Björn Ottosson's matrices)."""
    var l_ = l + 0.3963377774 * a + 0.2158037573 * b
    var m_ = l - 0.1055613458 * a - 0.0638541728 * b
    var s_ = l - 0.0894841775 * a - 1.2914855480 * b
    var ll = l_ * l_ * l_
    var mm = m_ * m_ * m_
    var ss = s_ * s_ * s_
    return (
        4.0767416621 * ll - 3.3077115913 * mm + 0.2309699292 * ss,
        -1.2684380046 * ll + 2.6097574011 * mm - 0.3413193965 * ss,
        -0.0041960863 * ll - 0.7034186147 * mm + 1.7076147010 * ss,
    )


def _in_gamut[
    dtype: DType, //
](rgb: Tuple[Scalar[dtype], Scalar[dtype], Scalar[dtype]]) -> Bool:
    """Whether every channel is one the screen can show, allowing for
    rounding."""
    comptime slack = Scalar[dtype](1e-4)
    return (
        -slack <= rgb[0] <= 1.0 + slack
        and -slack <= rgb[1] <= 1.0 + slack
        and -slack <= rgb[2] <= 1.0 + slack
    )


def _hex_digit(byte: UInt8) -> Int:
    """One hex digit's value, or -1 if the byte is not a hex digit."""
    var c = Int(byte)
    if c >= 48 and c <= 57:  # '0'-'9'
        return c - 48
    if c >= 97 and c <= 102:  # 'a'-'f'
        return c - 87
    if c >= 65 and c <= 70:  # 'A'-'F'
        return c - 55
    return -1


comptime _HEX_FINE = 0
comptime _HEX_LENGTH = 1
comptime _HEX_DIGIT = 2
comptime _LENGTH = "must have 3, 4, 6 or 8 hex digits"
comptime _DIGIT = 'must contain only hex digits after the optional "#"'


def _parse_hex(code: StringSpan) -> Tuple[SIMD[DType.uint8, 4], Int]:
    """A hex code's red, green, blue, and alpha, and what is wrong with it:
    `_HEX_FINE`, `_HEX_LENGTH`, or `_HEX_DIGIT`."""
    var channels = SIMD[DType.uint8, 4](0, 0, 0, 255)
    var bytes = code.as_bytes()
    var start = 1 if len(bytes) > 0 and bytes[0] == 35 else 0  # '#'
    var count = len(bytes) - start
    if count != 3 and count != 4 and count != 6 and count != 8:
        return (channels, _HEX_LENGTH)
    var width = 1 if count <= 4 else 2
    for i in range(count // width):
        var high = _hex_digit(bytes[start + i * width])
        # The short forms double each digit.
        var low = _hex_digit(bytes[start + i * width + width - 1])
        if high < 0 or low < 0:
            return (channels, _HEX_DIGIT)
        channels[i] = UInt8(high * 16 + low)
    return (channels, _HEX_FINE)


def _packed(rgb: Int) -> Color:
    """An opaque colour from `0xRRGGBB`: for the schemes' many colours, which
    would each be read and checked as it compiles by `Color.hex`."""
    return Color(
        UInt8((rgb >> 16) & 0xFF), UInt8((rgb >> 8) & 0xFF), UInt8(rgb & 0xFF)
    )


def _mix[dtype: DType, //](a: UInt8, b: UInt8, t: Scalar[dtype]) -> UInt8:
    """The channel `t` of the way from `a` to `b`, kept from 0 to 255."""
    var fa = Scalar[dtype](Int(a))
    var fb = Scalar[dtype](Int(b))
    return _rounded(fa + (fb - fa) * t)


@always_inline
def _byte[
    dtype: DType, //
](channel: OptionalNumberOf[dtype], kept: UInt8) -> UInt8:
    """A channel given to `Color.with`, as `_rounded` gives it, or `kept` when
    none was given."""
    if not channel:
        return kept
    return _rounded(channel.value())


def _rounded[dtype: DType, //](value: Scalar[dtype]) -> UInt8:
    """A channel rounded to a whole number and kept from 0 to 255. NaN gives 0.
    """
    if not (value >= 0.0):  # negative or NaN
        return 0
    return UInt8(Int(min(value, 255.0) + 0.5))


def _amount[dtype: DType, //](number: NumberOf[dtype]) -> Scalar[dtype]:
    """How much to change a colour by: none for NaN."""
    return 0 if isnan(number._value) else number._value


struct _Byte(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """A channel that is a whole number already: a `UInt8`, or a number written
    out, kept from 0 to 255."""

    var value: UInt8

    @implicit
    def __init__(out self, value: UInt8):
        self.value = value

    @implicit
    def __init__(out self, value: IntLiteral):
        self.value = UInt8(min(max(Int(value), 0), 255))


@always_inline
def _whole_alpha(alpha: FloatLiteral) -> UInt8:
    """An alpha written out, rounded as it compiles, refusing to compile one between 0 and 1: it would
    round to an invisible 0 or 1 out of 255, where a fraction was meant."""
    comptime number = Float64(FloatLiteral[alpha.value]())
    comptime assert not (0.0 < number < 1.0), (
        "alpha is from 0 to 255: for a fraction from 0 to 1, use"
        " with_opacity, as in `color.with_opacity(0.5)`"
    )
    comptime rounded = _rounded(number)
    return rounded


@always_inline
def _multiplied(c: UInt8, t: UInt8) -> UInt8:
    """One channel `c` scaled by `t / 255`, rounded; exact for `t == 255`."""
    return UInt8((UInt32(c) * UInt32(t) + 127) // 255)


def _tinted(color: Color, tint: Color, opacity: Float64 = 1.0) -> Color:
    """`color` multiplied channel by channel by `tint`, its alpha also by
    `opacity`, clamped to `UInt8`. A white `tint` and an `opacity` of 1 leave
    it exactly as it was, and an `opacity` of NaN leaves nothing to see."""
    var a = Float64(color.alpha) * (opacity * (Float64(tint.alpha) / 255.0))
    return Color(
        _multiplied(color.red, tint.red),
        _multiplied(color.green, tint.green),
        _multiplied(color.blue, tint.blue),
        UInt8(min(a, 255.0)) if a > 0.0 else 0,  # 0 for NaN too
    )


comptime Color = ColorOf[.float64]
comptime Color32 = ColorOf[.float32]
"""A `Color` that calculates in `Float32`, the precision graphics cards
calculate in, for a `Shader`. It does everything a `Color` does, and holds the
same bytes, so `Color32(color)` makes one from a `Color`, and `Color(color)`
turns it back, with nothing lost."""


def _refuse_color_on_gpu[dtype: DType, name: StaticString]():
    comptime if dtype == .float64:
        refuse_on_gpu[name, "use a Color32, which `Color32(color)` makes"]()


struct ColorOf[dtype: DType](
    Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """A colour: red, green, and blue, each from 0 to 255, and an alpha from 0
    (invisible) to 255 (opaque, the default).

    `Color(200)` is a gray. Build one from text with `hex`, or from hue,
    saturation, and value with `hsv`; the named colours (`RED`, `TRANSPARENT`,
    …) are constants. `with`, `with_opacity`, `lighten`,
    `darken`, `saturate`, `desaturate`, `shift_hue`, and `lerp` derive new
    colours.
    """

    # The CPU replay reads a gradient's ramp of colours as bytes in this
    # order (`_raster._gradient_lanes`), so keep it red, green, blue, alpha.
    var red: UInt8
    var green: UInt8
    var blue: UInt8
    var alpha: UInt8

    # For whole numbers, which it stores with no `Float64` on the way. It takes
    # `_Byte`s since a `UInt8` would wrap a 300 written out round to 44.
    def __init__(
        out self,
        _red: _Byte,
        _green: _Byte,
        _blue: _Byte,
        _alpha: _Byte = _Byte(255),
    ):
        self.red = _red.value
        self.green = _green.value
        self.blue = _blue.value
        self.alpha = _alpha.value

    def __init__(out self, _gray: _Byte):
        self = Self(_gray, _gray, _gray)

    def __init__[
        _number: Bool = True
    ](
        out self,
        red: NumberOf[Self.dtype],
        green: NumberOf[Self.dtype],
        blue: NumberOf[Self.dtype],
        alpha: NumberOf[Self.dtype] = 255,
    ):
        """A colour from channels written out or calculated, each rounded to a
        whole number and kept from 0 to 255: `Color(glow * 255, 0, 0)` is black for a
        `glow` below 0 and full red for one above 1.

        Prefer it to `UInt8(glow * 255)`, which gives an unrelated number for
        one outside 0 to 255."""
        _refuse_color_on_gpu[Self.dtype, "Color"]()
        self.red = _rounded(red._value)
        self.green = _rounded(green._value)
        self.blue = _rounded(blue._value)
        self.alpha = _rounded(alpha._value)

    def __init__[_number: Bool = True](out self, gray: NumberOf[Self.dtype]):
        """A grey from a channel written out or calculated, rounded to a whole
        number and kept from 0 to 255."""
        self = Self(gray, gray, gray)

    def __init__[other: DType, //](out self, color: ColorOf[other]):
        """The same colour in this type's precision: `Color32(color)` makes a
        `Color32` from a `Color`, and `Color(color)` turns it back. Nothing is
        lost either way, since both hold the same bytes."""
        self = Self(color.red, color.green, color.blue, color.alpha)

    def __eq__(self, other: Self) -> Bool:
        return (
            self.red == other.red
            and self.green == other.green
            and self.blue == other.blue
            and self.alpha == other.alpha
        )

    def __ne__(self, other: Self) -> Bool:
        return not (self == other)

    def __add__(self, other: Self) -> Self:
        """The light of both colours together, channel by channel, each kept
        to 255. Like every sum of colours, it keeps the left one's alpha."""
        return Self(
            UInt8(min(Int(self.red) + Int(other.red), 255)),
            UInt8(min(Int(self.green) + Int(other.green), 255)),
            UInt8(min(Int(self.blue) + Int(other.blue), 255)),
            self.alpha,
        )

    def __sub__(self, other: Self) -> Self:
        """This colour with `other`'s light taken away, channel by channel,
        none below 0. Keeps this one's alpha."""
        return Self(
            UInt8(max(Int(self.red) - Int(other.red), 0)),
            UInt8(max(Int(self.green) - Int(other.green), 0)),
            UInt8(max(Int(self.blue) - Int(other.blue), 0)),
            self.alpha,
        )

    def __mul__(self, other: Self) -> Self:
        """This colour seen through `other`, as a tint: each channel scaled by
        `other`'s as a fraction, so white changes nothing and black gives
        black. Keeps this one's alpha."""
        return Self(
            _multiplied(self.red, other.red),
            _multiplied(self.green, other.green),
            _multiplied(self.blue, other.blue),
            self.alpha,
        )

    def __mul__(self, scale: NumberOf[Self.dtype]) -> Self:
        """This colour's light scaled, its alpha kept: `color * 0.5` has half
        of each channel. Each is rounded and kept from 0 to 255."""
        return Self(
            Scalar[Self.dtype](Int(self.red)) * scale._value,
            Scalar[Self.dtype](Int(self.green)) * scale._value,
            Scalar[Self.dtype](Int(self.blue)) * scale._value,
            Scalar[Self.dtype](Int(self.alpha)),
        )

    def __rmul__(self, scale: NumberOf[Self.dtype]) -> Self:
        """`scale * color`, the same as `color * scale`."""
        return self * scale

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            _name[Self.dtype]("Color"),
            "(",
            self.red,
            ", ",
            self.green,
            ", ",
            self.blue,
            ", ",
            self.alpha,
            ")",
        )

    def luminance(self) -> Scalar[Self.dtype]:
        """WCAG relative luminance, 0.0 (black) to 1.0 (white).

        Answers "is this background light or dark", with 0.18 as the
        crossover. To pick black or white text for it, call
        `Color.readable_on(background)`.
        """
        _refuse_color_on_gpu[Self.dtype, "Color.luminance"]()
        return _luminance(
            _linear[Self.dtype](self.red),
            _linear[Self.dtype](self.green),
            _linear[Self.dtype](self.blue),
        )

    def contrast(self, other: Self) -> Scalar[Self.dtype]:
        """The WCAG contrast ratio of this colour and `other`, the same either
        way round: 1 for two colours as light as each other, up to 21 for
        black and white. Text needs at least 4.5 to read comfortably on a
        background, and large text at least 3.

        Alpha is left out, so composite a translucent colour first, as in
        `text.over(panel).contrast(panel)`.
        """
        var own = self.luminance()
        var others = other.luminance()
        return (max(own, others) + 0.05) / (min(own, others) + 0.05)

    @staticmethod
    def readable_on(background: Self) -> Self:
        """Black or white, whichever reads better on `background`: the one
        with more `contrast`.

        ```mojo
        # In `update`, with the `panel` colour the text is drawn on:
        canvas.text_color(Color.readable_on(panel))
        ```
        """
        if Self.BLACK.contrast(background) >= Self.WHITE.contrast(background):
            return Self.BLACK
        return Self.WHITE

    def to_hsv(
        self,
    ) -> Tuple[Scalar[Self.dtype], Scalar[Self.dtype], Scalar[Self.dtype]]:
        """Inverse of `hsv`: hue in degrees, saturation, and value in 0..1.

        Hue is 0.0 for grays, which have none.
        """
        _refuse_color_on_gpu[Self.dtype, "Color.to_hsv"]()
        var r = Scalar[Self.dtype](Int(self.red)) / 255.0
        var g = Scalar[Self.dtype](Int(self.green)) / 255.0
        var b = Scalar[Self.dtype](Int(self.blue)) / 255.0
        var mx = max(r, max(g, b))
        var mn = min(r, min(g, b))
        var d = mx - mn
        var h = Scalar[Self.dtype](0)
        if d > 0.0:
            if mx == r:
                h = 60.0 * ((g - b) / d)
            elif mx == g:
                h = 60.0 * ((b - r) / d + 2.0)
            else:
                h = 60.0 * ((r - g) / d + 4.0)
            if h < 0.0:
                h += 360.0
        var s = Scalar[Self.dtype](0) if mx == 0.0 else d / mx
        return (h, s, mx)

    def over(self, dst: Self) -> Self:
        """Composite this colour over `dst`, source-over.

        `self.alpha` decides how much of `self` shows through. Compositing over an
        opaque colour yields an opaque colour, so this is what a background
        fill does against the framebuffer.

        Over a translucent `dst`, each colour counts by how much of it shows:
        `self` by its alpha, `dst` by its own alpha times what `self` leaves
        uncovered. So a translucent colour over a transparent one is itself,
        not darkened towards the transparent colour's channels.
        """
        if self.alpha == 255 or dst.alpha == 0:
            return self
        if self.alpha == 0:
            return dst
        var a = Int(self.alpha)
        var ia = 255 - a
        if dst.alpha == 255:
            return Self(
                UInt8((Int(self.red) * a + Int(dst.red) * ia) // 255),
                UInt8((Int(self.green) * a + Int(dst.green) * ia) // 255),
                UInt8((Int(self.blue) * a + Int(dst.blue) * ia) // 255),
                255,
            )
        # Each side's weight, in 255ths of 255ths: `self`'s alpha, and what
        # of `dst`'s alpha `self` leaves showing. Their sum is the result's
        # alpha, which the weighted channels are divided back out of.
        var top = a * 255
        var under = Int(dst.alpha) * ia
        var total = top + under
        var half = total // 2
        return Self(
            UInt8((Int(self.red) * top + Int(dst.red) * under + half) // total),
            UInt8(
                (Int(self.green) * top + Int(dst.green) * under + half) // total
            ),
            UInt8(
                (Int(self.blue) * top + Int(dst.blue) * under + half) // total
            ),
            UInt8(a + Int(dst.alpha) * ia // 255),
        )

    def `with`(
        self,
        *,
        red: OptionalNumberOf[Self.dtype] = None,
        green: OptionalNumberOf[Self.dtype] = None,
        blue: OptionalNumberOf[Self.dtype] = None,
        alpha: OptionalNumberOf[Self.dtype] = None,
    ) -> Self:
        """This colour with the channels named changed, and the rest kept.

        `Color.RED.with(alpha=128)` is red, half transparent, and
        `base.with(red=200)` is `base` with more red. A channel is rounded to
        a whole number and kept from 0 to 255. An alpha is from 0 to 255 too,
        not a fraction: `with_opacity(0.5)` takes one from 0 to 1, and
        `with(alpha=0.5)` doesn't compile.
        """
        return Self(
            _byte(red, self.red),
            _byte(green, self.green),
            _byte(blue, self.blue),
            _byte(alpha, self.alpha),
        )

    @always_inline
    def `with`(self, *, alpha: FloatLiteral) -> Self:
        """This colour with the alpha written out, such as `with(alpha=128.0)`.
        One between 0 and 1 doesn't compile, since it would be invisible: use
        `with_opacity(0.5)`."""
        var changed = self
        changed.alpha = _whole_alpha(alpha)
        return changed

    def with_opacity(self, opacity: NumberOf[Self.dtype]) -> Self:
        """This colour with its alpha set from a fraction: 0 is invisible, 1
        opaque, and `Color.RED.with_opacity(0.5)` is red, half transparent.

        It replaces the alpha the colour had, as `with(alpha=...)` does. An
        `opacity` below 0 or above 1 gives the nearer of the two, and NaN
        gives 0.
        """
        return self.`with`(
            alpha=OptionalNumberOf[Self.dtype](opacity._value * 255)
        )

    @staticmethod
    @always_inline
    def hex(code: StringLiteral) -> Self:
        """Build a colour from a hex code written in the program, as design
        tools and CSS write it: `Color.hex("#336699")`.

        Accepts `#rgb`, `#rgba`, `#rrggbb`, and `#rrggbbaa`; the leading `#`
        is optional and case does not matter. The short forms double each
        digit, so `"#f80"` is `"#ff8800"`. Alpha defaults to opaque.

        The code is read while the program compiles, so this can't raise, and
        a code that isn't one of the four forms doesn't compile.
        """
        comptime parsed = _parse_hex(StringLiteral[code.value]())
        comptime assert parsed[1] != _HEX_LENGTH, String("Color.hex: ", _LENGTH)
        comptime assert parsed[1] != _HEX_DIGIT, String("Color.hex: ", _DIGIT)
        comptime channels = parsed[0]
        return Self(
            _red=channels[0],
            _green=channels[1],
            _blue=channels[2],
            _alpha=channels[3],
        )

    @staticmethod
    def hex(code: String) raises -> Self:
        """Build a colour from a hex code known only as the program runs, such
        as one read from a file, in the same four forms.

        Raises:
            If the string is not one of the four accepted lengths, or holds a
            character that is not a hex digit.
        """
        var parsed = _parse_hex(code)
        if parsed[1] != _HEX_FINE:
            raise Error(
                "Color.hex: ",
                _LENGTH if parsed[1] == _HEX_LENGTH else _DIGIT,
                ', got "',
                code,
                '"',
            )
        var channels = parsed[0]
        return Self(channels[0], channels[1], channels[2], channels[3])

    def to_hex(self) -> String:
        """This colour as a hex code, which `hex` reads back: `"#336699"`, or
        `"#33669980"` with the alpha when it isn't opaque."""
        var digits = "0123456789abcdef"
        var channels = [self.red, self.green, self.blue, self.alpha]
        var text = String("#")
        for i in range(3 if self.alpha == 255 else 4):
            text += digits[byte=Int(channels[i]) >> 4]
            text += digits[byte=Int(channels[i]) & 15]
        return text^

    @staticmethod
    def from_fractions(
        red: NumberOf[Self.dtype],
        green: NumberOf[Self.dtype],
        blue: NumberOf[Self.dtype],
        alpha: NumberOf[Self.dtype] = 1,
    ) -> Self:
        """Build a colour from channels written as fractions, from 0 (none) to
        1 (full), as shaders often calculate them:
        `Color32.from_fractions(1, 0.5, 0)` is orange. Each is kept from 0 to
        1, and NaN gives 0."""
        return Self(
            red._value * 255,
            green._value * 255,
            blue._value * 255,
            alpha._value * 255,
        )

    def to_fractions(
        self,
    ) -> Tuple[
        Scalar[Self.dtype],
        Scalar[Self.dtype],
        Scalar[Self.dtype],
        Scalar[Self.dtype],
    ]:
        """Inverse of `from_fractions`: red, green, blue, and alpha, each from
        0 to 1, to calculate with: `var (r, g, b, a) = color.to_fractions()`.
        """
        _refuse_color_on_gpu[Self.dtype, "Color.to_fractions"]()
        return (
            Scalar[Self.dtype](Int(self.red)) / 255.0,
            Scalar[Self.dtype](Int(self.green)) / 255.0,
            Scalar[Self.dtype](Int(self.blue)) / 255.0,
            Scalar[Self.dtype](Int(self.alpha)) / 255.0,
        )

    @staticmethod
    def hsv(
        hue: NumberOf[Self.dtype],
        saturation: NumberOf[Self.dtype],
        value: NumberOf[Self.dtype],
    ) -> Self:
        """Build a colour from hue in degrees (wraps) and saturation and value
        in 0..1.

        Hue cycling is the point: `Color.hsv(app.time.frame_count() % 360, 1, 1)`
        sweeps the spectrum without hand-mixing channels.
        """
        _refuse_color_on_gpu[Self.dtype, "Color.hsv"]()
        var hh = hue._value
        hh -= 360.0 * Scalar[Self.dtype](Int(hh / 360.0))
        if hh < 0.0:
            hh += 360.0
        var ss = min(max(saturation._value, 0.0), 1.0)
        var vv = min(max(value._value, 0.0), 1.0)
        var c = vv * ss
        var seg = hh / 60.0
        var f = seg - 2.0 * Scalar[Self.dtype](Int(seg / 2.0))
        var x = c * (1.0 - abs(f - 1.0))
        var m = vv - c
        var r = Scalar[Self.dtype](0)
        var g = Scalar[Self.dtype](0)
        var b = Scalar[Self.dtype](0)
        if hh < 60.0:
            r = c
            g = x
        elif hh < 120.0:
            r = x
            g = c
        elif hh < 180.0:
            g = c
            b = x
        elif hh < 240.0:
            g = x
            b = c
        elif hh < 300.0:
            r = x
            b = c
        else:
            r = c
            b = x
        return Self(_channel(r + m), _channel(g + m), _channel(b + m))

    @staticmethod
    def oklch(
        lightness: NumberOf[Self.dtype],
        chroma: NumberOf[Self.dtype],
        hue: NumberOf[Self.dtype],
    ) -> Self:
        """Build a colour from OKLCH: perceived lightness from 0 (black) to 1
        (white), chroma (how colourful, 0 for a grey, up to about 0.32 for
        the most vivid colours a screen shows) and hue in degrees (wraps).

        Unlike HSV's value, equal steps of lightness look like equal steps
        to the eye, whatever the hue: a yellow and a blue at the same
        lightness look about as light as each other. A colour too vivid for
        the screen to show is brought inside by lowering its chroma, keeping
        its lightness and hue.
        """
        _refuse_color_on_gpu[Self.dtype, "Color.oklch"]()
        comptime assert Self.dtype.is_floating_point(), "a hue is a float"
        var l = min(max(lightness._value, 0.0), 1.0)
        # No colour a screen shows has a chroma above about 0.32, so a higher
        # one gives the same colour. Capping it keeps the search below exact
        # however large the chroma is.
        var c = min(max(chroma._value, 0.0), 0.4)
        var h = hue._value * pi / 180.0
        var rgb = _oklab_to_linear(l, c * cos(h), c * sin(h))
        if not _in_gamut(rgb):
            # Lower the chroma until the colour fits, by halving the gap.
            var low = Scalar[Self.dtype](0)
            var high = c
            for _ in range(24):
                var middle = (low + high) / 2
                if _in_gamut(
                    _oklab_to_linear(l, middle * cos(h), middle * sin(h))
                ):
                    low = middle
                else:
                    high = middle
            rgb = _oklab_to_linear(l, low * cos(h), low * sin(h))
        return Self(
            _channel(_encode(rgb[0])),
            _channel(_encode(rgb[1])),
            _channel(_encode(rgb[2])),
        )

    def to_oklch(
        self,
    ) -> Tuple[Scalar[Self.dtype], Scalar[Self.dtype], Scalar[Self.dtype]]:
        """Inverse of `oklch`: perceived lightness from 0 to 1, chroma, and
        hue in degrees from 0 to 360. Hue is 0.0 for greys, which have none.
        """
        _refuse_color_on_gpu[Self.dtype, "Color.to_oklch"]()
        comptime assert Self.dtype.is_floating_point(), "a hue is a float"
        var r = _linear[Self.dtype](self.red)
        var g = _linear[Self.dtype](self.green)
        var b = _linear[Self.dtype](self.blue)
        var l_ = _cube_root(
            0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
        )
        var m_ = _cube_root(
            0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
        )
        var s_ = _cube_root(
            0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
        )
        var lightness = (
            0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
        )
        var a = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
        var bb = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
        var chroma = sqrt(a * a + bb * bb)
        var hue = Scalar[Self.dtype](0)
        if chroma > 1e-4:
            hue = atan2(bb, a) * 180.0 / pi
            if hue < 0.0:
                hue += 360.0
        else:
            chroma = 0.0
        return (lightness, chroma, hue)

    def lighten(self, amount: NumberOf[Self.dtype]) -> Self:
        """This colour made lighter by `amount`, from 0 (unchanged) to 1
        (white), its hue and alpha kept: `Color.BLUE.lighten(0.1)`.

        It adds `amount` to the colour's `oklch` lightness, so the same amount
        looks like the same step on any colour. An `amount` below 0 darkens,
        and NaN changes nothing.
        """
        var at = self.to_oklch()
        return self._at_oklch(at[0] + _amount(amount), at[1], at[2])

    def darken(self, amount: NumberOf[Self.dtype]) -> Self:
        """This colour made darker by `amount`, from 0 (unchanged) to 1
        (black): `lighten` the other way."""
        return self.lighten(-_amount(amount))

    def saturate(self, amount: NumberOf[Self.dtype]) -> Self:
        """This colour made more vivid by a fraction of how vivid it is:
        `saturate(0.5)` is half as vivid again, as far as the screen can show.
        Its lightness, hue, and alpha are kept, and a grey stays grey.

        An `amount` below 0 makes it less vivid, and NaN changes nothing.
        """
        var at = self.to_oklch()
        if at[1] == 0.0:
            return self
        return self._at_oklch(
            at[0], at[1] * max(1.0 + _amount(amount), 0.0), at[2]
        )

    def desaturate(self, amount: NumberOf[Self.dtype]) -> Self:
        """This colour made less vivid by `amount`, from 0 (unchanged) to 1 (a
        grey as light as it was): `saturate` the other way."""
        return self.saturate(-_amount(amount))

    def shift_hue(self, degrees: NumberOf[Self.dtype]) -> Self:
        """This colour with its hue moved `degrees` round the colour wheel, as
        light and as vivid as before, as far as the screen can show:
        `shift_hue(180)` is its opposite. Its alpha is kept, a grey has no
        hue to move, and NaN or an infinity changes nothing.

        The hue is `oklch`'s, in degrees as in `hsv`, and wraps.
        """
        var turn = degrees._value
        if not (abs(turn) <= Scalar[Self.dtype].max_finite):
            turn = 0
        var at = self.to_oklch()
        return self._at_oklch(at[0], at[1], at[2] + turn)

    def _at_oklch(
        self,
        lightness: Scalar[Self.dtype],
        chroma: Scalar[Self.dtype],
        hue: Scalar[Self.dtype],
    ) -> Self:
        """`oklch`'s colour, with this one's alpha."""
        var color = Self.oklch(lightness, chroma, hue)
        color.alpha = self.alpha
        return color

    def lerp(self, other: Self, t: NumberOf[Self.dtype]) -> Self:
        """A new colour `t` of the way from this one to `other`; this one is
        unchanged. Not clamped, as for a number or a `Point`: `t` outside 0..1
        carries on past either end, as far as each channel's 0 to 255 allows.
        A `t` of NaN gives `TRANSPARENT`. Mixes in sRGB, like a paint program's
        gradient, not perceptually uniform, but what the eye expects from two
        swatches.

        Each colour counts by how much of it shows, as in a `Gradient`: a
        fade to `TRANSPARENT` keeps its colour as it goes, rather than
        darkening towards the transparent colour's black."""
        _refuse_color_on_gpu[Self.dtype, "Color.lerp"]()
        var tt = t._value
        # How far the red, green, and blue go: `other`'s share of the mixed
        # alpha, which is `tt` itself when both have the same alpha.
        var share = tt
        if self.alpha != other.alpha:
            var start = Scalar[Self.dtype](Int(self.alpha))
            var end = Scalar[Self.dtype](Int(other.alpha))
            var mixed = start + (end - start) * tt
            if mixed > 0.0:
                share = end * tt / mixed
        return Self(
            _mix(self.red, other.red, share),
            _mix(self.green, other.green, share),
            _mix(self.blue, other.blue, share),
            _mix(self.alpha, other.alpha, tt),
        )

    comptime TRANSPARENT = Self(0, 0, 0, 0)

    comptime BLACK = Self(0)
    comptime WHITE = Self(255)

    comptime DARK_GRAY = Self(0x40)
    comptime GRAY = Self(0x80)
    comptime LIGHT_GRAY = Self(0xC0)

    comptime RED = Self(255, 0, 0)
    comptime GREEN = Self(0, 255, 0)
    comptime BLUE = Self(0, 0, 255)

    comptime CYAN = Self(0, 255, 255)
    comptime MAGENTA = Self(255, 0, 255)
    comptime YELLOW = Self(255, 255, 0)

    comptime ORANGE = Self(255, 128, 0)
    comptime PINK = Self(255, 128, 192)
    comptime PURPLE = Self(128, 0, 255)
    comptime BROWN = Self(128, 64, 0)
