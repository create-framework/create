"""Internal: the values SVG writes in its attributes: colours, lengths,
and transforms. A transform stays in the SVG's own coordinates, y pointing
down, as the rest of reading an SVG does until the end."""

from std.math import cos, sin, tan
from create.color import Color
from create.math import PI, Transform
from ._svg_scan import _Scanner, _is_letter, _is_space

comptime _NAMED_COLORS = (
    ";aliceblue:f0f8ff;antiquewhite:faebd7;aqua:00ffff"
    ";aquamarine:7fffd4;azure:f0ffff;beige:f5f5dc;bisque:ffe4c4"
    ";black:000000;blanchedalmond:ffebcd;blue:0000ff;blueviolet:8a2be2"
    ";brown:a52a2a;burlywood:deb887;cadetblue:5f9ea0;chartreuse:7fff00"
    ";chocolate:d2691e;coral:ff7f50;cornflowerblue:6495ed"
    ";cornsilk:fff8dc;crimson:dc143c;cyan:00ffff;darkblue:00008b"
    ";darkcyan:008b8b;darkgoldenrod:b8860b;darkgray:a9a9a9"
    ";darkgreen:006400;darkgrey:a9a9a9;darkkhaki:bdb76b"
    ";darkmagenta:8b008b;darkolivegreen:556b2f;darkorange:ff8c00"
    ";darkorchid:9932cc;darkred:8b0000;darksalmon:e9967a"
    ";darkseagreen:8fbc8f;darkslateblue:483d8b;darkslategray:2f4f4f"
    ";darkslategrey:2f4f4f;darkturquoise:00ced1;darkviolet:9400d3"
    ";deeppink:ff1493;deepskyblue:00bfff;dimgray:696969;dimgrey:696969"
    ";dodgerblue:1e90ff;firebrick:b22222;floralwhite:fffaf0"
    ";forestgreen:228b22;fuchsia:ff00ff;gainsboro:dcdcdc"
    ";ghostwhite:f8f8ff;gold:ffd700;goldenrod:daa520;gray:808080"
    ";green:008000;greenyellow:adff2f;grey:808080;honeydew:f0fff0"
    ";hotpink:ff69b4;indianred:cd5c5c;indigo:4b0082;ivory:fffff0"
    ";khaki:f0e68c;lavender:e6e6fa;lavenderblush:fff0f5"
    ";lawngreen:7cfc00;lemonchiffon:fffacd;lightblue:add8e6"
    ";lightcoral:f08080;lightcyan:e0ffff;lightgoldenrodyellow:fafad2"
    ";lightgray:d3d3d3;lightgreen:90ee90;lightgrey:d3d3d3"
    ";lightpink:ffb6c1;lightsalmon:ffa07a;lightseagreen:20b2aa"
    ";lightskyblue:87cefa;lightslategray:778899;lightslategrey:778899"
    ";lightsteelblue:b0c4de;lightyellow:ffffe0;lime:00ff00"
    ";limegreen:32cd32;linen:faf0e6;magenta:ff00ff;maroon:800000"
    ";mediumaquamarine:66cdaa;mediumblue:0000cd;mediumorchid:ba55d3"
    ";mediumpurple:9370db;mediumseagreen:3cb371;mediumslateblue:7b68ee"
    ";mediumspringgreen:00fa9a;mediumturquoise:48d1cc"
    ";mediumvioletred:c71585;midnightblue:191970;mintcream:f5fffa"
    ";mistyrose:ffe4e1;moccasin:ffe4b5;navajowhite:ffdead;navy:000080"
    ";oldlace:fdf5e6;olive:808000;olivedrab:6b8e23;orange:ffa500"
    ";orangered:ff4500;orchid:da70d6;palegoldenrod:eee8aa"
    ";palegreen:98fb98;paleturquoise:afeeee;palevioletred:db7093"
    ";papayawhip:ffefd5;peachpuff:ffdab9;peru:cd853f;pink:ffc0cb"
    ";plum:dda0dd;powderblue:b0e0e6;purple:800080;rebeccapurple:663399"
    ";red:ff0000;rosybrown:bc8f8f;royalblue:4169e1;saddlebrown:8b4513"
    ";salmon:fa8072;sandybrown:f4a460;seagreen:2e8b57;seashell:fff5ee"
    ";sienna:a0522d;silver:c0c0c0;skyblue:87ceeb;slateblue:6a5acd"
    ";slategray:708090;slategrey:708090;snow:fffafa;springgreen:00ff7f"
    ";steelblue:4682b4;tan:d2b48c;teal:008080;thistle:d8bfd8"
    ";tomato:ff6347;turquoise:40e0d0;violet:ee82ee;wheat:f5deb3"
    ";white:ffffff;whitesmoke:f5f5f5;yellow:ffff00;yellowgreen:9acd32;"
)
"""The CSS named colours, each as `;name:rrggbb`, sorted by name."""


def _hex_digit(byte: UInt8) raises -> Int:
    var c = Int(byte)
    if c >= ord("0") and c <= ord("9"):
        return c - ord("0")
    var lower = c | 0x20
    if lower >= ord("a") and lower <= ord("f"):
        return lower - ord("a") + 10
    raise Error("expected a hex digit")


def _parse_color(text: String, current: Color) raises -> Optional[Color]:
    """A colour as SVG and CSS write it: `none` is no colour,
    `currentColor` is `current`, and otherwise `#rgb`, `#rgba`, `#rrggbb`,
    `#rrggbbaa`, `rgb(…)` or `rgba(…)` with numbers or percentages,
    `hsl(…)`, `hsla(…)` or `hwb(…)`, or one of CSS's named colours, in any
    case. Anything else raises."""
    var value = String(text.strip()).lower()
    if value == "none":
        return None
    if value == "currentcolor":
        return current
    if value == "transparent":
        return Color(0, 0, 0, 0)
    if value.startswith("#"):
        return _parse_hex(value)
    if value.startswith("rgb(") or value.startswith("rgba("):
        return _parse_rgb(value)
    if (
        value.startswith("hsl(")
        or value.startswith("hsla(")
        or value.startswith("hwb(")
    ):
        return _parse_hue_color(value)
    var key = String(";", value, ":")
    var table = String(_NAMED_COLORS)
    guard case .some(at) = table.find(key) else:
        raise Error("unknown colour '", text, "'")
    var start = at + key.byte_length()
    return _parse_hex(String("#", table[byte = start : start + 6]))


def _parse_hex(value: String) raises -> Color:
    var bytes = value.as_bytes()
    var n = len(bytes) - 1
    if n != 3 and n != 4 and n != 6 and n != 8:
        raise Error("bad colour '", value, "'")
    var channels = List[Int]()
    try:
        if n <= 4:
            for i in range(n):
                channels.append(_hex_digit(bytes[1 + i]) * 17)
        else:
            for i in range(n // 2):
                channels.append(
                    _hex_digit(bytes[1 + 2 * i]) * 16
                    + _hex_digit(bytes[2 + 2 * i])
                )
    except:
        raise Error("bad colour '", value, "'")
    var alpha = channels[3] if len(channels) == 4 else 255
    return Color(
        UInt8(channels[0]), UInt8(channels[1]), UInt8(channels[2]), UInt8(alpha)
    )


def _parse_rgb(value: String) raises -> Color:
    var scanner = _Scanner(value, "colour")
    _ = scanner.word()
    scanner.expect("(")
    var channels = List[Float64]()
    while not scanner.at_end() and scanner.peek() != UInt8(ord(")")):
        if scanner.peek() == UInt8(ord("/")):
            scanner.position += 1
            scanner.skip_spaces()
            continue
        var n = scanner.number()
        var percent = False
        if not scanner.at_end() and scanner.peek() == UInt8(ord("%")):
            percent = True
            scanner.position += 1
            scanner.skip_separator()
        if len(channels) < 3:
            channels.append(n * 255.0 / 100.0 if percent else n)
        else:
            channels.append((n / 100.0 if percent else n) * 255.0)
    scanner.expect(")")
    if len(channels) != 3 and len(channels) != 4:
        raise scanner.fail("expected 3 or 4 channels")
    if len(channels) == 3:
        channels.append(255.0)
    return Color(
        _channel(channels[0]),
        _channel(channels[1]),
        _channel(channels[2]),
        _channel(channels[3]),
    )


def _parse_hue_color(value: String) raises -> Color:
    """`hsl(…)`, `hsla(…)`, or `hwb(…)`: a hue, in degrees unless it has a
    unit (`deg`, `rad`, `grad`, or `turn`), then two percentages, then an
    optional alpha after a comma or a `/`."""
    var scanner = _Scanner(value, "colour")
    var name = scanner.word()
    scanner.expect("(")
    var hue = scanner.number()
    var unit = String()
    if not scanner.at_end() and _is_letter(scanner.peek()):
        unit = scanner.word()
    if unit == "rad":
        hue *= 180.0 / PI
    elif unit == "grad":
        hue *= 0.9
    elif unit == "turn":
        hue *= 360.0
    elif unit != "" and unit != "deg":
        raise scanner.fail(String("unknown angle unit '", unit, "'"))
    scanner.skip_separator()
    var rest = List[Float64]()
    while not scanner.at_end() and scanner.peek() != UInt8(ord(")")):
        if scanner.peek() == UInt8(ord("/")):
            scanner.position += 1
            scanner.skip_spaces()
            continue
        var n = scanner.number()
        var percent = False
        if not scanner.at_end() and scanner.peek() == UInt8(ord("%")):
            percent = True
            scanner.position += 1
            scanner.skip_separator()
        # A percentage of 1, and a bare number as a percentage, except
        # the alpha, where a bare number is already a fraction.
        rest.append(n / 100.0 if percent or len(rest) < 2 else n)
    scanner.expect(")")
    if len(rest) != 2 and len(rest) != 3:
        raise scanner.fail("expected a hue and 2 or 3 more values")
    var alpha = rest[2] if len(rest) == 3 else 1.0
    var a = min(max(rest[0], 0.0), 1.0)
    var b = min(max(rest[1], 0.0), 1.0)
    # As hue, saturation, and value, which `Color.hsv` takes.
    var saturation: Float64
    var brightness: Float64
    if name == "hwb":
        # Whiteness `a` and blackness `b`: grey when they add up to 1 or
        # more, scaled down to add up to 1.
        if a + b >= 1.0:
            var total = a + b
            a /= total
            b /= total
        brightness = 1.0 - b
        saturation = 0.0 if brightness == 0.0 else 1.0 - a / brightness
    else:
        # Saturation `a` and lightness `b`.
        brightness = b + a * min(b, 1.0 - b)
        saturation = 0.0 if brightness == 0.0 else 2.0 * (1.0 - b / brightness)
    return Color.hsv(hue, saturation, brightness).with(
        alpha=_channel(alpha * 255.0)
    )


def _channel(value: Float64) -> UInt8:
    return UInt8(Int(min(max(value, 0.0), 255.0) + 0.5))


def _parse_length(text: String) raises -> Float64:
    """A length in user units: a number, with no unit or `px`, or `pt`,
    `pc`, `mm`, `cm`, or `in`, at 96 user units to the inch. A percentage or
    a unit of the font's size raises, since there is no box or font to
    measure it by."""
    var scanner = _Scanner(text, "length")
    scanner.skip_spaces()
    var n = scanner.number()
    var unit = scanner.word()
    if (
        unit == ""
        and not scanner.at_end()
        and scanner.peek() == UInt8(ord("%"))
    ):
        unit = "%"
        scanner.position += 1
    scanner.skip_spaces()
    if not scanner.at_end():
        raise scanner.fail("expected the end of the length")
    if unit == "" or unit == "px":
        return n
    if unit == "pt":
        return n * 96.0 / 72.0
    if unit == "pc":
        return n * 16.0
    if unit == "mm":
        return n * 96.0 / 25.4
    if unit == "cm":
        return n * 96.0 / 2.54
    if unit == "in":
        return n * 96.0
    raise Error("unsupported unit '", unit, "' in '", text, "'")


def _matrix(
    a: Float64, b: Float64, c: Float64, d: Float64, e: Float64, f: Float64
) -> Transform:
    """SVG's `matrix(a b c d e f)`: x' = a x + c y + e, y' = b x + d y + f."""
    return Transform(_xx=a, _xy=c, _x0=e, _yx=b, _yy=d, _y0=f)


def _parse_transform(text: String) raises -> Transform:
    """A `transform` attribute's list of `matrix`, `translate`, `scale`,
    `rotate`, `skewX`, and `skewY`, composed so the first applies last, as
    SVG nests them. Angles are in degrees."""
    var scanner = _Scanner(text, "transform")
    scanner.skip_separator()
    var result = Transform()
    while not scanner.at_end():
        var name = scanner.word()
        if name == "":
            raise scanner.fail("expected a transform")
        scanner.expect("(")
        var args = List[Float64]()
        while not scanner.at_end() and scanner.peek() != UInt8(ord(")")):
            args.append(scanner.number())
        scanner.expect(")")
        scanner.skip_separator()
        var n = len(args)
        var t: Transform
        if name == "matrix" and n == 6:
            t = _matrix(args[0], args[1], args[2], args[3], args[4], args[5])
        elif name == "translate" and (n == 1 or n == 2):
            t = _matrix(1, 0, 0, 1, args[0], args[1] if n == 2 else 0.0)
        elif name == "scale" and (n == 1 or n == 2):
            t = _matrix(args[0], 0, 0, args[1] if n == 2 else args[0], 0, 0)
        elif name == "rotate" and (n == 1 or n == 3):
            var angle = args[0] * PI / 180.0
            var c = cos(angle)
            var s = sin(angle)
            t = _matrix(c, s, -s, c, 0, 0)
            if n == 3:
                t = (
                    _matrix(1, 0, 0, 1, args[1], args[2])
                    @ t
                    @ _matrix(1, 0, 0, 1, -args[1], -args[2])
                )
        elif name == "skewX" and n == 1:
            t = _matrix(1, 0, tan(args[0] * PI / 180.0), 1, 0, 0)
        elif name == "skewY" and n == 1:
            t = _matrix(1, tan(args[0] * PI / 180.0), 0, 1, 0, 0)
        else:
            raise scanner.fail(
                String("'", name, "' can't take ", n, " numbers")
            )
        result = result @ t
    return result
