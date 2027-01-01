"""Compile benchmark: the `color` package, used as programs use it.

See lib/scripts/benchmark_compile.py. Calls only need to compile, so the values
make no sense.
"""

from create import *


def exercise() raises:
    var orange = Color(255, 128, 0)
    var faded = Color(255, 0, 0, 100)
    var gray = Color(128)
    var mixed = orange.lerp(Color.BLUE, 0.5).over(faded)
    print(mixed, gray == Color.GRAY, Color.hex("#FF8800"), Color.hex("#336699"))
    print(Color.hsv(120, 0.5, 0.8), Color.oklch(0.7, 0.1, 200))
    print(orange.to_hsv()[0], orange.to_oklch()[1], orange.luminance())
    print(BlendMode.MULTIPLY, BlendMode.ADD == BlendMode.SCREEN)

    var light = ColorScheme.light()
    var dark = ColorScheme.dark(primary=Color.PURPLE)
    var seeded = ColorScheme.from_seed(orange, dark=True)
    print(light.primary, dark[ColorRole.ON_PRIMARY], seeded[ColorRole.SURFACE])
    var by_role = OptionalColor(ColorRole.PRIMARY)
    var by_color = OptionalColor(Color.RED)
    var nothing: OptionalColor = None
    print(by_role.resolve(light), by_color.or_else(Color.BLACK, dark))
    print(by_color.color().value().to_hex(), light.with(primary=orange).primary)
    print(light[ColorRole.PRIMARY.with_opacity(0.5)], Color.readable_on(orange))
    print(orange.lighten(0.1), orange.darken(0.1), orange.shift_hue(90))
    print(orange.saturate(0.5), orange.desaturate(0.5), orange * 0.5 + gray)
    print(orange.contrast(gray), Color.from_fractions(1, 0.5, 0))
    print(Bool(nothing), by_role.role().value(), by_role == by_color)


def main() raises:
    exercise()
