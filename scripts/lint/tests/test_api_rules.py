"""The rules over the public API, on trimmed `mojo doc` JSON."""

import unittest

from scripts.lint.api import Api
from scripts.lint.core import file_from_text
from scripts.lint.rules.api import (
    bool_queries,
    factory_self,
    implicit_pair,
    internal_field_names,
    no_xy_params,
    number_params,
    point_add,
    setter_names,
    style_calls,
    value_verbs,
    writable,
)

SOURCE = '''struct Ring(Writable):
    var radius: Float64

    def __init__(out self, radius: Number):
        pass

    @staticmethod
    def unit() -> Self:
        return Self(1)

    def grow(self, amount: Number) -> Self:
        return self
'''


def argument(name: str, kind: str, convention: str = "imm", passing: str = "pos_or_kw") -> dict:
    return {"name": name, "type": kind, "convention": convention, "passingKind": passing}


def overload(*arguments, static=False, implicit=False, returns="Self", self_="imm") -> dict:
    """An overload returning `returns`, or nothing when it is `None`."""
    found = list(arguments)
    if not static:
        found.append(argument("self", "Self", self_))
    return {
        "args": found,
        "isStatic": static,
        "isImplicitConversion": implicit,
        "returns": {"type": returns} if returns else None,
    }


def method(name: str, *overloads) -> dict:
    return {"name": name, "overloads": list(overloads)}


def ring(*functions, traits=("Writable",), fields=None, name="Ring") -> dict:
    """A struct with a constructor and a factory that pass every rule, and
    the functions given."""
    return {
        "name": name,
        "parentTraits": [{"name": trait} for trait in traits],
        "fields": fields or [{"name": "radius", "type": "Float64"}],
        "functions": [
            method(
                "__init__",
                overload(argument("radius", "Number"), argument("self", "Self", "out"), static=True),
            ),
            method("unit", overload(static=True)),
            method("grow", overload(argument("amount", "Number"))),
            *functions,
        ],
    }


def api(*structs, functions=()) -> Api:
    document = {
        "decl": {
            "packages": [
                {
                    "name": "geometry",
                    "modules": [
                        {"name": "ring", "structs": list(structs), "functions": list(functions)}
                    ],
                }
            ]
        }
    }
    exported = ", ".join([s["name"] for s in structs] + [f["name"] for f in functions])
    files = [
        file_from_text("lib/src/create/geometry/__init__.mojo", f"from .ring import {exported}\n"),
        file_from_text("lib/src/create/geometry/ring.mojo", SOURCE),
    ]
    return Api(document, files)


def messages(check, found: Api) -> list:
    return [failure.message for failure in check(found)]


ALL = (
    factory_self, no_xy_params, implicit_pair, point_add, number_params,
    value_verbs, setter_names, bool_queries, writable, internal_field_names,
    style_calls,
)


class ApiRulesTest(unittest.TestCase):
    def test_a_good_type_passes_every_rule(self):
        for check in ALL:
            with self.subTest(check.__name__):
                self.assertEqual(messages(check, api(ring())), [])

    def test_a_failure_names_the_line_of_its_def(self):
        bad = method("grow", overload(argument("amount", "Float64")))
        found = list(number_params(api(ring(bad))))
        line = SOURCE.splitlines().index("    def grow(self, amount: Number) -> Self:")
        self.assertEqual(found[0].line, line + 1)

    def test_an_unexported_type_is_not_checked(self):
        private = Api(
            {
                "decl": {
                    "packages": [
                        {"name": "geometry", "modules": [{"name": "ring", "structs": [ring(traits=())]}]}
                    ]
                }
            },
            [file_from_text("lib/src/create/geometry/__init__.mojo", "")],
        )
        self.assertEqual(messages(writable, private), [])

    def test_a_factory_returning_its_type_by_name_fails(self):
        bad = method("of", overload(static=True, returns="Ring"))
        self.assertEqual(len(messages(factory_self, api(ring(bad)))), 1)

    def test_x_and_y_numbers_fail_but_pixel_indices_pass(self):
        bad = method("at", overload(argument("x", "Number"), argument("y", "Number")))
        self.assertEqual(len(messages(no_xy_params, api(ring(bad)))), 1)
        pixel = method("at", overload(argument("x", "Int"), argument("y", "Int")))
        self.assertEqual(messages(no_xy_params, api(ring(pixel))), [])

    def test_an_implicit_pair_of_numbers_fails_on_any_type_but_point(self):
        init = method(
            "__init__",
            overload(argument("t", "Tuple[Int, Int]"), static=True, implicit=True),
        )
        self.assertEqual(len(messages(implicit_pair, api(ring(init)))), 1)
        self.assertEqual(messages(implicit_pair, api(ring(init, name="Point"))), [])
        stop = method(
            "__init__",
            overload(argument("t", "Tuple[Float64, Color]"), static=True, implicit=True),
        )
        self.assertEqual(messages(implicit_pair, api(ring(stop))), [])

    def test_adding_two_points_fails(self):
        add = method("__add__", overload(argument("other", "Point")))
        self.assertEqual(len(messages(point_add, api(ring(add, name="Point")))), 1)
        move = method("__add__", overload(argument("v", "Vector")))
        self.assertEqual(messages(point_add, api(ring(move, name="Point"))), [])

    def test_a_float_fails(self):
        for kind in ("Float64", "Float32"):
            with self.subTest(kind):
                bad = method("scale", overload(argument("amount", kind)))
                self.assertEqual(len(messages(number_params, api(ring(bad)))), 1)

    def test_ints_paired_overloads_and_library_keywords_pass(self):
        functions = [
            method("rows", overload(argument("count", "Int"))),
            method(
                "set",
                overload(argument("value", "Int")),
                overload(argument("value", "Float64")),
                overload(argument("value", "Float32")),
            ),
            method("__init__", overload(argument("_scale", "Float64"), static=True)),
        ]
        self.assertEqual(messages(number_params, api(ring(*functions))), [])

    def test_a_value_changed_in_place_fails(self):
        bad = method("grow", overload(argument("amount", "Number"), self_="mut"))
        self.assertEqual(len(messages(value_verbs, api(ring(bad)))), 1)

    def test_setters_stateful_types_and_widgets_change_in_place(self):
        getter = method("zoom", overload(returns="Float64"))
        setter = method("set_zoom", overload(argument("value", "Number"), self_="mut"))
        self.assertEqual(messages(value_verbs, api(ring(getter, setter))), [])
        self.assertEqual(len(messages(value_verbs, api(ring(setter)))), 1)
        play = method("play", overload(self_="mut"))
        self.assertEqual(messages(value_verbs, api(ring(play, name="Tween"))), [])
        widget = ring(play, traits=("Widget",))
        self.assertEqual(messages(value_verbs, api(widget)), [])

    def test_a_write_sharing_its_getters_name_fails(self):
        zoom = method(
            "zoom",
            overload(returns="Float64"),
            overload(argument("value", "Number"), returns=None, self_="mut"),
        )
        found = messages(setter_names, api(ring(zoom)))
        self.assertEqual(len(found), 1)
        self.assertIn("set_zoom", found[0])

    def test_commands_guards_and_set_methods_pass_the_setter_names(self):
        functions = [
            # a command with a read of the same name that takes arguments
            method(
                "float",
                overload(returns="Float64", self_="mut"),
                overload(argument("high", "Number"), returns="Float64", self_="mut"),
            ),
            # a guard, returned by both forms
            method(
                "transform",
                overload(returns="_Guard", self_="mut"),
                overload(argument("t", "Transform"), returns="_Guard", self_="mut"),
            ),
            method("zoom", overload(returns="Float64")),
            method("set_zoom", overload(argument("value", "Number"), returns=None, self_="mut")),
        ]
        self.assertEqual(messages(setter_names, api(ring(*functions, name="Tween"))), [])

    def test_a_yes_or_no_query_is_named_by_what_it_reports(self):
        bad = method("playing", overload(returns="Bool"))
        found = messages(bool_queries, api(ring(bad)))
        self.assertEqual(len(found), 1)
        self.assertIn("is_playing", found[0])
        functions = [
            method(name, overload(returns="Bool"))
            for name in ("is_playing", "has_focus", "wants_mouse", "just_changed", "bool")
        ]
        # a relation, which takes an argument
        functions.append(method("contains", overload(argument("p", "Point"), returns="Bool")))
        self.assertEqual(messages(bool_queries, api(ring(*functions))), [])

    def test_a_type_that_does_not_print_fails_unless_its_kind_is_named(self):
        self.assertEqual(len(messages(writable, api(ring(traits=())))), 1)
        self.assertEqual(messages(writable, api(ring(traits=(), name="Image"))), [])
        self.assertEqual(messages(writable, api(ring(traits=("Widget",)))), [])

    def test_a_public_field_of_an_internal_type_fails(self):
        fields = [{"name": "theme", "type": "_Theme"}]
        found = messages(internal_field_names, api(ring(fields=fields)))
        self.assertEqual(len(found), 1)
        self.assertIn("_theme", found[0])
        fields = [{"name": "items", "type": "List[_Entry]"}]
        self.assertEqual(len(messages(internal_field_names, api(ring(fields=fields)))), 1)


def style(*keywords) -> dict:
    """A `Style` whose constructor takes `keywords`, each a (name, type)."""
    init = overload(
        *[argument(name, kind) for name, kind in keywords],
        argument("self", "Self", "out"),
        static=True,
    )
    found = ring(name="Style")
    found["functions"] = [method("__init__", init)]
    return found


STYLE = style(
    ("fill", "OptionalFill"),
    ("fill_enabled", "Optional[Bool]"),
    ("stroke", "OptionalColor"),
    ("stroke_thickness", "OptionalNumber"),
    ("italic", "Optional[Bool]"),
)


def canvas(*functions, without=()) -> dict:
    """A `Canvas` whose style calls match `STYLE`, the functions given
    replacing those of the same name, and the calls named in `without` left
    out."""
    calls = {
        "fill": method(
            "fill",
            overload(argument("color", "Color"), returns=None, self_="mut"),
            overload(argument("role", "ColorRole"), returns=None, self_="mut"),
            overload(argument("gradient", "Gradient"), returns=None, self_="mut"),
        ),
        "stroke": method(
            "stroke",
            overload(argument("color", "OptionalColor"), returns=None, self_="mut"),
            overload(argument("thickness", "Number", passing="kw"), returns=None, self_="mut"),
        ),
        "fill_enabled": method(
            "fill_enabled", overload(argument("enabled", "Bool"), returns=None, self_="mut")
        ),
        "enable_fill": method("enable_fill", overload(returns=None, self_="mut")),
        "disable_fill": method("disable_fill", overload(returns=None, self_="mut")),
        "italic": method(
            "italic", overload(argument("enabled", "Bool"), returns=None, self_="mut")
        ),
        "enable_italic": method("enable_italic", overload(returns=None, self_="mut")),
        "disable_italic": method("disable_italic", overload(returns=None, self_="mut")),
    }
    for function in functions:
        calls[function["name"]] = function
    for name in without:
        del calls[name]
    return ring(*calls.values(), name="Canvas")


class StyleCallsTest(unittest.TestCase):
    def test_calls_matching_the_keywords_pass(self):
        self.assertEqual(messages(style_calls, api(STYLE, canvas())), [])

    def test_a_set_method_named_after_a_keyword_fails(self):
        bad = method("set_fill", overload(argument("color", "Color"), returns=None, self_="mut"))
        found = messages(style_calls, api(STYLE, canvas(bad)))
        self.assertEqual(len(found), 1)
        self.assertIn("name Canvas.set_fill Canvas.fill", found[0])

    def test_a_keyword_with_no_call_fails(self):
        found = messages(style_calls, api(style(("opacity", "OptionalNumber")), canvas()))
        self.assertEqual(len(found), 1)
        self.assertIn("Canvas.opacity", found[0])

    def test_a_call_that_takes_less_than_its_keyword_fails(self):
        color_only = method(
            "fill", overload(argument("color", "Color"), returns=None, self_="mut")
        )
        found = messages(style_calls, api(STYLE, canvas(color_only)))
        self.assertEqual(len(found), 1)
        self.assertIn("ColorRole and Gradient", found[0])

    def test_a_switch_needs_both_verbs(self):
        found = messages(style_calls, api(STYLE, canvas(without=("enable_italic",))))
        self.assertEqual(len(found), 1)
        self.assertIn("Canvas.enable_italic and Canvas.disable_italic", found[0])

    def test_an_enabled_switch_needs_the_verbs_of_its_part(self):
        found = messages(style_calls, api(STYLE, canvas(without=("disable_fill",))))
        self.assertEqual(len(found), 1)
        self.assertIn("Canvas.enable_fill and Canvas.disable_fill", found[0])

    def test_a_switch_with_no_call_of_its_own_fails(self):
        found = messages(style_calls, api(STYLE, canvas(without=("fill_enabled",))))
        self.assertEqual(len(found), 1)
        self.assertIn("give Style(fill_enabled=) a call", found[0])

    def test_a_keyword_only_argument_is_not_what_the_call_takes(self):
        opacity = method(
            "opacity",
            overload(argument("value", "Number", passing="kw"), returns=None, self_="mut"),
        )
        found = messages(
            style_calls, api(style(("opacity", "OptionalNumber")), canvas(opacity))
        )
        self.assertEqual(len(found), 1)
        self.assertIn("let Canvas.opacity take Number", found[0])


if __name__ == "__main__":
    unittest.main()
