"""The layering lib/ARCHITECTURE.md#layering describes, as data: the layers in
order, and the few imports the order allows but the design doesn't. The
`layering` rule checks the imports against it, and `layering-doc` checks that
lib/ARCHITECTURE.md's table says the same and that its import graph shows the
imports the source makes.

A package may import a package in its own layer or in a layer further in, as
long as the imports form no cycle. To change the layering, change it here and
in the table together.
"""

# Each layer, from the outside in, and its packages. The leaves are the
# innermost layer, so every layer may import them.
LAYERS = [
    ("UI", ["ui"]),
    ("Application", ["app", "input"]),
    ("Drawing", ["drawing"]),
    ("Media and data", ["image", "text", "audio", "animation", "data", "files"]),
    ("Core", ["math", "color", "time", "geometry"]),
    ("Leaves", ["_bytes", "_library", "_path", "_native", "_running", "_stop"]),
]

# Imports the layers' order allows but the design rules out: each entry is
# the importers, what they may not import, and why.
FORBIDDEN = [
    (
        {"math", "color", "time", "geometry"},
        {"_library", "_native"},
        "Core loads no libraries and holds no platform code",
    ),
]

# `app`'s platform layer, app/_platform: it imports only `_library`, and only
# `app` imports it.
PLATFORM = "_platform"
PLATFORM_ALLOWED = {"_library"}


def layer_of(package: str) -> int | None:
    """The place of `package`'s layer, counted from the outside in, or None
    when it is in no layer."""
    for place, (_, packages) in enumerate(LAYERS):
        if package in packages:
            return place
    return None


def forbidden(importer: str, imported: str) -> str | None:
    """Why `importer` may not import `imported` though the layers allow it,
    or None when nothing rules it out."""
    for importers, banned, reason in FORBIDDEN:
        if importer in importers and imported in banned:
            return reason
    return None
