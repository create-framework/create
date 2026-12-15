"""Which package may import which: the layering lib/ARCHITECTURE.md#layering
describes, as data. The `layering` rule checks the imports against it, and
`layering-doc` checks that lib/ARCHITECTURE.md's table and import graph say the
same.

To change the layering, change it here, in the table and in the graph
together.
"""

# Each layer, from the outside in, and its packages.
LAYERS = [
    ("UI", ["ui"]),
    ("Application", ["app", "input"]),
    ("Drawing", ["drawing"]),
    ("Media and data", ["image", "text", "audio", "animation", "data", "files"]),
    ("Core", ["math", "color", "time", "geometry"]),
    ("Leaves", ["_bytes", "_library", "_path", "_native", "_stop"]),
]

# What each package may import from `create`, besides itself.
ALLOWED = {
    "ui": {
        "app", "drawing", "input", "geometry", "color", "text", "math",
        "_native", "_stop",
    },
    "app": {
        "input", "drawing", "image", "color", "math", "time", "_native",
        "_stop",
    },
    "input": {"math", "_stop"},
    "drawing": {
        "geometry", "color", "image", "animation", "text", "math",
        "_bytes", "_library", "_path", "_native", "_stop",
    },
    "animation": {"image", "math", "time", "_native", "_path", "_stop"},
    "image": {"color", "_bytes", "_library", "_native", "_path", "_stop"},
    "audio": {"math", "_bytes", "_library", "_native", "_path", "_stop"},
    "text": {"_bytes", "_library", "_native", "_path"},
    "data": {"_native", "_path", "_stop"},
    "files": {"_native", "_path", "_stop"},
    "math": {"_stop"},
    "time": {"math", "_stop"},
    "color": {"math"},
    "geometry": {"math", "_stop"},
    "_bytes": set(),
    "_library": set(),
    "_path": set(),
    "_native": set(),
    "_stop": set(),
}

# `app`'s platform layer, app/_window: it imports only `_library`, and only
# `app` imports it.
WINDOW = "_window"
WINDOW_ALLOWED = {"_library"}
