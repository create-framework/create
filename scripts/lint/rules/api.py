"""Rules for the shape of the public API (lib/src/CONTRIBUTING.md), read from
`mojo doc`'s JSON by `pixi run lint --api build/docs/api.json`."""

import re

from scripts.lint.core import Failure
from scripts.lint.rules import api_rule

GUIDE = "lib/src/CONTRIBUTING.md"
LOCATIONS = GUIDE + "#locations-displacements-and-extents"
NUMBERS = GUIDE + "#numbers"
SCALARS = {"Int", "Float64", "Float32", "Number", "OptionalNumber"}


def _failure(api, overload, rule: str, message: str) -> Failure:
    return Failure(overload.path, api.line(overload), rule, message)


@api_rule(
    "factory-self",
    "A static method that builds its own type declares `-> Self`, which "
    "lists it among the reference's constructors",
    "docs/CONTRIBUTING.md",
)
def factory_self(api):
    for overload in api.methods():
        if overload.owner is None or not overload.decl["isStatic"]:
            continue
        if overload.name == "__init__":
            continue
        returned = (overload.decl.get("returns") or {}).get("type", "")
        if re.match(rf"{re.escape(overload.owner.name)}(\[|$)", returned):
            yield _failure(
                api, overload, "factory-self",
                f"declare {overload.qualified} as returning Self, not "
                f"{returned}",
            )


@api_rule(
    "no-xy-params",
    "A location is a `Point`, never separate `x, y` numbers",
    LOCATIONS,
)
def no_xy_params(api):
    for overload in api.methods():
        if overload.owner and overload.owner.name in ("Point", "Vector"):
            continue  # what a point and a vector are built from
        arguments = overload.arguments
        for first, second in zip(arguments, arguments[1:]):
            if (first["name"], second["name"]) != ("x", "y"):
                continue
            # An `Int` x and y are a pixel's column and row: indices.
            if first["type"] == "Int" and second["type"] == "Int":
                continue
            yield _failure(
                api, overload, "no-xy-params",
                f"take the location {overload.qualified} needs as one Point: "
                "a bare (x, y) already fills it",
            )


def _pair_of_numbers(type_name: str) -> bool:
    match = re.fullmatch(r"Tuple\[(\w+),\s*(\w+)\]", type_name)
    return bool(match) and all(part in SCALARS for part in match.groups())


@api_rule(
    "implicit-pair",
    "Only `Point` has an @implicit constructor from a pair of numbers",
    LOCATIONS,
)
def implicit_pair(api):
    for overload in api.overloads:
        if overload.name != "__init__" or not overload.decl["isImplicitConversion"]:
            continue
        if overload.owner.name == "Point":
            continue
        arguments = overload.arguments
        if len(arguments) == 1 and _pair_of_numbers(arguments[0]["type"]):
            yield _failure(
                api, overload, "implicit-pair",
                f"make {overload.owner.name}'s constructor from "
                f"{arguments[0]['type']} explicit: a bare pair of numbers is "
                "a Point, and two types built from one make calls ambiguous",
            )


@api_rule(
    "point-add",
    "`Point` has no `__add__` taking another point: two places don't add up",
    LOCATIONS,
)
def point_add(api):
    for overload in api.overloads:
        if overload.owner is None or overload.owner.name != "Point":
            continue
        if overload.name not in ("__add__", "__radd__", "__iadd__"):
            continue
        for argument in overload.arguments:
            if argument["type"] in ("Point", "Self") or _pair_of_numbers(argument["type"]):
                yield _failure(
                    api, overload, "point-add",
                    "remove Point + Point: adding two places has no meaning, "
                    "which is why Point is a type of its own",
                )


def _paired(overload, position: int) -> bool:
    """Whether another overload takes an `Int` where this one takes a
    `Float64` or a `Float32`, or the other way round: a value whose kind of
    number matters, such as JSON's."""
    mine = overload.decl["args"][position]
    other = {"Int": "Float64", "Float64": "Int", "Float32": "Int"}.get(mine["type"])
    for sibling in overload.siblings:
        arguments = sibling["args"]
        if sibling is not overload.decl and position < len(arguments):
            if arguments[position]["name"] == mine["name"] and arguments[position]["type"] == other:
                return True
    return False


@api_rule(
    "number-params",
    "A public function takes a floating-point number as `Number` or "
    "`OptionalNumber`, so an `Int` can be passed too",
    NUMBERS,
)
def number_params(api):
    for overload in api.methods():
        if overload.owner and overload.owner.name in ("Number", "OptionalNumber"):
            continue  # the number types themselves
        for position, argument in enumerate(overload.decl["args"]):
            name, kind = argument["name"], argument["type"]
            if name.startswith("_") or kind not in ("Float64", "Float32"):
                continue  # `_` keywords are the library's own
            if _paired(overload, position):
                continue
            yield _failure(
                api, overload, "number-params",
                f"take {overload.qualified}'s {name} as a Number, which "
                f"accepts an Int as well as a {kind}, so a program never has "
                "to convert one to pass it",
            )


# The types that hold state over time, whose methods change them in place.
STATEFUL = {
    "Tween", "Animator", "Audio", "Microphone", "UI", "Random", "Table", "TableRow",
    "PixelBuffer", "Canvas", "Camera", "App", "Window", "Time", "Input",
}


def _returns(decl: dict) -> str | None:
    """The type an overload returns, or `None` if it returns nothing."""
    return (decl.get("returns") or {}).get("type")


def _is_getter(decl: dict) -> bool:
    """A read of a setting: `self` alone, left as it was, and a value
    returned."""
    return (
        [(a["name"], a["convention"]) for a in decl["args"]] == [("self", "imm")]
        and _returns(decl) is not None
    )


def _is_setter(overload, getters: set) -> bool:
    """A `set_` method of one argument beside the getter it writes."""
    if len(overload.arguments) != 1 or not overload.name.startswith("set_"):
        return False
    getter = overload.name.removeprefix("set_")
    return (overload.path, overload.owner.name, getter) in getters


@api_rule(
    "value-verbs",
    "A value's methods return a new value: only the stateful types change "
    "in place",
    GUIDE + "#verbs-on-values",
)
def value_verbs(api):
    getters = {
        (overload.path, overload.owner.name, overload.name)
        for overload in api.methods()
        if overload.owner is not None and _is_getter(overload.decl)
    }
    for overload in api.methods():
        owner = overload.owner
        if owner is None or overload.name.startswith("_"):
            continue
        if owner.name in STATEFUL or "Widget" in owner.traits:
            continue
        if overload.self_convention != "mut" or _is_setter(overload, getters):
            continue
        yield _failure(
            api, overload, "value-verbs",
            f"return a new {owner.name} from {overload.name} and leave self "
            f"as it was ({owner.name.lower()} = {owner.name.lower()}."
            f"{overload.name}(...)), or add {owner.name} to the stateful "
            "types in the guide if it holds state over time",
        )


NAMING = GUIDE + "#reading-and-setting"


@api_rule(
    "setter-names",
    "A method that writes a setting is named `set_` and the getter's name, "
    "never shared with the getter as an overload",
    NAMING,
)
def setter_names(api):
    for overload in api.methods():
        if overload.owner is None or overload.self_convention != "mut":
            continue
        if not overload.arguments or _returns(overload.decl) is not None:
            continue
        if any(_is_getter(sibling) for sibling in overload.siblings):
            yield _failure(
                api, overload, "setter-names",
                f"name the write {overload.owner.name}.set_{overload.name}, "
                f"and keep {overload.name}() for the read",
            )


# How a query that answers yes or no may start (lib/src/CONTRIBUTING.md).
QUERY_PREFIXES = ("is_", "has_", "wants_", "just_")


@api_rule(
    "bool-queries",
    "A method that answers yes or no with no arguments starts with `is_`, "
    "`has_`, `wants_` or `just_`, unless it converts to `Bool`",
    NAMING,
)
def bool_queries(api):
    for overload in api.methods():
        if overload.owner is None or not _is_getter(overload.decl):
            continue
        if _returns(overload.decl) != "Bool" or overload.name == "bool":
            continue
        if overload.name.startswith(QUERY_PREFIXES):
            continue
        yield _failure(
            api, overload, "bool-queries",
            f"name {overload.qualified} by what it reports: is_{overload.name} "
            f"for a state, just_{overload.name} for what happened this frame",
        )


# The types that don't print, by kind (lib/src/CONTRIBUTING.md#printing).
NOT_PRINTABLE = {
    # Resource handles and shared assets.
    "Image", "PixelBuffer", "Sound", "Audio", "Playback", "Microphone",
    "Animation", "Drawing",
    # The run's state and its drawing.
    "App", "Window", "Input", "Canvas", "Random",
    # A UI and the layout pieces that hold its widgets.
    "UI", "Column", "Row", "ScrollArea", "Space",
    # Containers.
    "Table", "TableRow",
}


@api_rule(
    "writable",
    "A public value type implements `Writable`, apart from the kinds the "
    "guide names",
    GUIDE + "#printing",
)
def writable(api):
    for struct in api.structs:
        if "Writable" in struct.traits or struct.name in NOT_PRINTABLE:
            continue
        if "Widget" in struct.traits:
            continue
        yield Failure(
            struct.path, api.struct_line(struct), "writable",
            f"make {struct.name} Writable, printing as it would be written "
            "in source, or name its kind among those the guide says don't "
            "print",
        )


@api_rule(
    "internal-field-names",
    "A public type's field whose type is internal has a `_` name",
    "lib/ARCHITECTURE.md#imports-and-public-surface",
)
def internal_field_names(api):
    for struct in api.structs:
        for field in struct.decl.get("fields", []):
            if field["name"].startswith("_"):
                continue
            if re.search(r"(?<![\w.])_[A-Za-z]", field["type"]):
                yield Failure(
                    struct.path, api.field_line(struct, field["name"]),
                    "internal-field-names",
                    f"name {struct.name}.{field['name']} _{field['name']}: its "
                    f"type, {field['type']}, is internal",
                )


# The types a `Style` keyword's type stands for: what a program may pass it.
STYLE_TYPES = {
    "OptionalColor": {"Color", "ColorRole"},
    "OptionalFill": {"Color", "ColorRole", "Gradient"},
    "OptionalNumber": {"Number"},
}


def _passable(kind: str) -> set:
    """The types a keyword or an argument of type `kind` accepts."""
    if kind in STYLE_TYPES:
        return STYLE_TYPES[kind]
    optional = re.fullmatch(r"Optional\[(.+)\]", kind)
    return {optional.group(1)} if optional else {kind}


def _struct_methods(api, name: str) -> dict:
    """A public struct's overloads by method name, `_` names left out."""
    found: dict = {}
    for overload in api.methods():
        if overload.owner is not None and overload.owner.name == name:
            found.setdefault(overload.name, []).append(overload)
    return found


def _style_keywords(api):
    """`Style.__init__`'s overload, or `None` where there is no `Style`."""
    for overload in api.overloads:
        if overload.owner and overload.owner.name == "Style" and overload.name == "__init__":
            return overload
    return None


def _first_positional(overload):
    """The first argument a call can be given without its keyword, or
    `None` where every argument is keyword-only."""
    for argument in overload.arguments:
        if argument.get("passingKind") != "kw":
            return argument
    return None


@api_rule(
    "style-calls",
    "The canvas's style calls are named after `Style`'s keywords, take "
    "what each keyword takes, and a switch has its verbs beside its call",
    NAMING,
)
def style_calls(api):
    style = _style_keywords(api)
    canvas = _struct_methods(api, "Canvas")
    if style is None or not canvas:
        return
    keywords = {argument["name"]: argument["type"] for argument in style.arguments}
    for name, overloads in canvas.items():
        if name.startswith("set_") and name.removeprefix("set_") in keywords:
            keyword = name.removeprefix("set_")
            yield _failure(
                api, overloads[0], "style-calls",
                f"name Canvas.{name} Canvas.{keyword}, after its Style keyword",
            )
    for keyword, kind in keywords.items():
        if keyword in canvas:
            call = f"Canvas.{keyword}"
            accepted = set()
            for overload in canvas[keyword]:
                first = _first_positional(overload)
                if first is not None:
                    accepted |= _passable(first["type"])
            at = canvas[keyword][0]
        else:
            part, _, detail = keyword.partition("_")
            details = [
                argument
                for overload in canvas.get(part, [])
                for argument in overload.arguments
                if argument["name"] == detail
            ]
            if not details:
                ways = [f"Canvas.{keyword}"]
                if detail:
                    ways.append(f"a {detail}= keyword on Canvas.{part}")
                yield _failure(
                    api, style, "style-calls",
                    f"give Style({keyword}=) a call on the canvas: "
                    + ", or ".join(ways),
                )
                continue
            call = f"Canvas.{part}({detail}=)"
            accepted = set().union(*(_passable(a["type"]) for a in details))
            at = canvas[part][0]
        missing = sorted(_passable(kind) - accepted)
        if missing:
            yield _failure(
                api, at, "style-calls",
                f"let {call} take {' and '.join(missing)}, as "
                f"Style({keyword}=) does",
            )
        # A switch is a keyword taking a `Bool` with a call of its own; a
        # `Bool` detail of a part, such as `shadow_inset`, is not one.
        if kind == "Optional[Bool]" and keyword in canvas:
            switch = keyword.removesuffix("_enabled")
            verbs = [f"enable_{switch}", f"disable_{switch}"]
            if not all(verb in canvas for verb in verbs):
                yield _failure(
                    api, at, "style-calls",
                    f"turn {call}'s switch with verbs too: "
                    f"Canvas.{verbs[0]} and Canvas.{verbs[1]}",
                )
