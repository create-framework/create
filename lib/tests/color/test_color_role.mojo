"""`ColorRole` and `OptionalColor`: a colour named by what it is for, and
the colour keywords that take either one or a `Color`."""
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *


def test_a_scheme_gives_each_role_its_colour() raises -> None:
    # Every colour differs, so a role that gives another's colour fails.
    var scheme = ColorScheme.dark()
    scheme.primary = Color(0, 0, 0)
    scheme.on_primary = Color(1, 0, 0)
    scheme.primary_container = Color(2, 0, 0)
    scheme.on_primary_container = Color(3, 0, 0)
    scheme.secondary = Color(4, 0, 0)
    scheme.on_secondary = Color(5, 0, 0)
    scheme.secondary_container = Color(6, 0, 0)
    scheme.on_secondary_container = Color(7, 0, 0)
    scheme.tertiary = Color(8, 0, 0)
    scheme.on_tertiary = Color(9, 0, 0)
    scheme.tertiary_container = Color(10, 0, 0)
    scheme.on_tertiary_container = Color(11, 0, 0)
    scheme.error = Color(12, 0, 0)
    scheme.on_error = Color(13, 0, 0)
    scheme.error_container = Color(14, 0, 0)
    scheme.on_error_container = Color(15, 0, 0)
    scheme.surface = Color(16, 0, 0)
    scheme.surface_dim = Color(17, 0, 0)
    scheme.surface_bright = Color(18, 0, 0)
    scheme.on_surface = Color(19, 0, 0)
    scheme.on_surface_variant = Color(20, 0, 0)
    scheme.surface_container_lowest = Color(21, 0, 0)
    scheme.surface_container_low = Color(22, 0, 0)
    scheme.surface_container = Color(23, 0, 0)
    scheme.surface_container_high = Color(24, 0, 0)
    scheme.surface_container_highest = Color(25, 0, 0)
    scheme.outline = Color(26, 0, 0)
    scheme.outline_variant = Color(27, 0, 0)
    scheme.background = Color(28, 0, 0)
    scheme.on_background = Color(29, 0, 0)
    scheme.surface_raised = Color(30, 0, 0)
    assert_equal(scheme[ColorRole.PRIMARY], scheme.primary)
    assert_equal(scheme[ColorRole.ON_PRIMARY], scheme.on_primary)
    assert_equal(scheme[ColorRole.PRIMARY_CONTAINER], scheme.primary_container)
    assert_equal(
        scheme[ColorRole.ON_PRIMARY_CONTAINER], scheme.on_primary_container
    )
    assert_equal(scheme[ColorRole.SECONDARY], scheme.secondary)
    assert_equal(scheme[ColorRole.ON_SECONDARY], scheme.on_secondary)
    assert_equal(
        scheme[ColorRole.SECONDARY_CONTAINER], scheme.secondary_container
    )
    assert_equal(
        scheme[ColorRole.ON_SECONDARY_CONTAINER], scheme.on_secondary_container
    )
    assert_equal(scheme[ColorRole.TERTIARY], scheme.tertiary)
    assert_equal(scheme[ColorRole.ON_TERTIARY], scheme.on_tertiary)
    assert_equal(
        scheme[ColorRole.TERTIARY_CONTAINER], scheme.tertiary_container
    )
    assert_equal(
        scheme[ColorRole.ON_TERTIARY_CONTAINER], scheme.on_tertiary_container
    )
    assert_equal(scheme[ColorRole.ERROR], scheme.error)
    assert_equal(scheme[ColorRole.ON_ERROR], scheme.on_error)
    assert_equal(scheme[ColorRole.ERROR_CONTAINER], scheme.error_container)
    assert_equal(
        scheme[ColorRole.ON_ERROR_CONTAINER], scheme.on_error_container
    )
    assert_equal(scheme[ColorRole.SURFACE], scheme.surface)
    assert_equal(scheme[ColorRole.SURFACE_DIM], scheme.surface_dim)
    assert_equal(scheme[ColorRole.SURFACE_BRIGHT], scheme.surface_bright)
    assert_equal(scheme[ColorRole.ON_SURFACE], scheme.on_surface)
    assert_equal(
        scheme[ColorRole.ON_SURFACE_VARIANT], scheme.on_surface_variant
    )
    assert_equal(
        scheme[ColorRole.SURFACE_CONTAINER_LOWEST],
        scheme.surface_container_lowest,
    )
    assert_equal(
        scheme[ColorRole.SURFACE_CONTAINER_LOW], scheme.surface_container_low
    )
    assert_equal(scheme[ColorRole.SURFACE_CONTAINER], scheme.surface_container)
    assert_equal(
        scheme[ColorRole.SURFACE_CONTAINER_HIGH], scheme.surface_container_high
    )
    assert_equal(
        scheme[ColorRole.SURFACE_CONTAINER_HIGHEST],
        scheme.surface_container_highest,
    )
    assert_equal(scheme[ColorRole.OUTLINE], scheme.outline)
    assert_equal(scheme[ColorRole.OUTLINE_VARIANT], scheme.outline_variant)
    assert_equal(scheme[ColorRole.BACKGROUND], scheme.background)
    assert_equal(scheme[ColorRole.ON_BACKGROUND], scheme.on_background)
    assert_equal(scheme[ColorRole.SURFACE_RAISED], scheme.surface_raised)


def test_a_raised_surface_is_lighter_than_the_surface() raises -> None:
    var schemes = [
        ColorScheme.light(),
        ColorScheme.dark(),
        ColorScheme.from_seed(Color.hex("#E07A2E")),
        ColorScheme.from_seed(Color.hex("#E07A2E"), dark=True),
        ColorScheme.light(surface=Color.hex("#F0E8D8")),
        ColorScheme.dark(surface=Color.hex("#202830")),
    ]
    for scheme in schemes:
        assert_true(
            scheme.surface_raised.luminance() > scheme.surface.luminance()
        )
        assert_equal(scheme[ColorRole.SURFACE_RAISED], scheme.surface_raised)
    assert_equal(String(ColorRole.SURFACE_RAISED), "ColorRole.SURFACE_RAISED")


def test_every_role_has_a_number_a_name_and_a_colour() raises -> None:
    var scheme = ColorScheme.dark()
    var names = List[String]()
    for i in range(31):
        var role = ColorRole(i)
        assert_equal(role.value(), i)
        assert_false(String(role) in names)
        names.append(String(role))
        _ = scheme[role]


def test_a_role_takes_an_alpha() raises -> None:
    var faint = ColorRole.PRIMARY.with(alpha=40)
    for scheme in [ColorScheme.light(), ColorScheme.dark()]:
        assert_equal(scheme[faint], scheme.primary.with(alpha=40))
        assert_equal(
            scheme[ColorRole.ON_SURFACE.with_opacity(0.5)],
            scheme.on_surface.with(alpha=128),
        )
    assert_equal(ColorRole.PRIMARY.with(alpha=UInt8(40)), faint)
    var far = 300
    assert_equal(
        ColorRole.PRIMARY.with(alpha=far), ColorRole.PRIMARY.with(alpha=255)
    )
    assert_equal(faint.with(), faint)
    assert_true(faint != ColorRole.PRIMARY)
    assert_true(faint != ColorRole.SECONDARY.with(alpha=40))
    assert_equal(String(faint), "ColorRole.PRIMARY.with(alpha=40)")


def test_a_role_prints_its_name() raises -> None:
    assert_equal(String(ColorRole.PRIMARY), "ColorRole.PRIMARY")
    assert_equal(String(ColorRole.ON_BACKGROUND), "ColorRole.ON_BACKGROUND")


def test_an_optional_colour_takes_a_colour_a_role_or_nothing() raises -> None:
    var scheme = ColorScheme.light()
    var color: OptionalColor = Color.RED
    var role: OptionalColor = ColorRole.SECONDARY
    var nothing: OptionalColor = None
    assert_true(Bool(color) and Bool(role))
    assert_false(Bool(nothing))
    assert_equal(color.resolve(scheme), Color.RED)
    assert_equal(role.resolve(scheme), scheme.secondary)
    assert_equal(role.role().value(), ColorRole.SECONDARY)
    assert_false(Bool(color.role()))
    assert_equal(color.color().value(), Color.RED)
    assert_false(Bool(role.color()))
    assert_false(Bool(nothing.color()))
    assert_equal(nothing.or_else(Color.BLUE, scheme), Color.BLUE)
    assert_equal(String(color), "Color(255, 0, 0, 255)")
    assert_equal(String(role), "ColorRole.SECONDARY")


def test_an_optional_colour_prints_what_it_holds() raises -> None:
    var color: OptionalColor = Color.RED
    var role: OptionalColor = ColorRole.SECONDARY
    var nothing: OptionalColor = None
    assert_equal(String(color), "Color(255, 0, 0, 255)")
    assert_equal(String(role), "ColorRole.SECONDARY")
    assert_equal(String(nothing), "None")


def test_a_scheme_prints_in_keyword_form() raises -> None:
    var printed = String(ColorScheme.light())
    assert_true(printed.startswith("ColorScheme(primary=Color("))
    assert_true(", on_primary=Color(" in printed)
    assert_true(printed.endswith(")"))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
