struct Autoscale(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """How the program's design size maps onto the window.

    The design size is the coordinate space a program is authored in:
    the size passed to `run`, or pinned by `app.window.set_design_size`. It is a property of
    the program, not of the display, and a resize or a fullscreen toggle never
    changes it. What changes is how it lands on the window:

    - `FIT` scales uniformly by `min(w, h)`, centres the design, and paints the
      leftover with `app.window.set_letterbox_color` after the frame is rendered,
      which also clips anything rendered past the design bounds.
      `canvas.width()`/`height()` never move, so a layout written against them
      survives any window size.
    - `EXTEND` uses the same scale factor but anchors at the origin and paints
      no bars, so the leftover becomes extra world: `canvas.width()`/`height()` grow
      with the window. Layout must anchor to the origin or to
      `canvas.left()`/`right()`/`bottom()`/`top()`, since design coordinates no
      longer describe the edges.
    - `OFF` does not scale the design: `canvas.width()`/`height()` are the
      window's logical pixels, so everything appears at the size the
      system's display settings ask for, on every platform. They are the
      same at any `pixel_density`, and the design size goes unused, so layout has to survive any window size on its own.

    `run` starts programs in `FIT`, because `OFF` punishes the obvious way to
    write a program: coordinates laid out against the size the author had,
    silently rearranged on any other display. `__init__` can pass either other
    mode to `app.window.set_autoscale`.

    `FIT` pins `canvas.width()`/`height()` to the design size, so a rectangle at a
    fixed x is always inside the world by the same margin. `EXTEND` and `OFF`
    let a resize move `right()`/`left()`/`top()`/`bottom()` themselves, which
    can carry them past an entity between frames: code that reacts to a
    boundary under either mode must set an entity's state (position, sign of
    velocity) from the boundary, not toggle it, or a window shrunk past the
    entity toggles it every frame forever instead of correcting it.
    """

    var value: Int

    comptime OFF = Autoscale(0)
    # the window is the world; a resize moves the extent
    comptime FIT = Autoscale(1)
    # uniform scale to fit, centred, bars on the short axis
    comptime EXTEND = Autoscale(2)
    # same scale as FIT, no bars: leftover becomes extra world

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: Autoscale) -> Bool:
        return self.value == other.value

    def __ne__(self, other: Autoscale) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        comptime for i in range(len(_NAMED_AUTOSCALES)):
            comptime entry = _NAMED_AUTOSCALES[i]
            if self == entry[0]:
                writer.write("Autoscale.", entry[1])
                return
        writer.write("Autoscale(", self.value, ")")

    @staticmethod
    def from_name(name: String) -> Optional[Autoscale]:
        """The mode whose constant is `name`, in upper or lower case:
        `"fit"`, `"extend"`. `None` for an unknown name: for a setting read
        from a file, where a misspelled constant would have failed to
        compile.
        """
        var upper = name.upper()
        comptime for i in range(len(_NAMED_AUTOSCALES)):
            comptime entry = _NAMED_AUTOSCALES[i]
            if upper == entry[1]:
                return entry[0]
        return None


# Every `Autoscale` constant with its name, for printing and `from_name`.
comptime _NAMED_AUTOSCALES = [
    (Autoscale.OFF, StaticString("OFF")),
    (Autoscale.FIT, StaticString("FIT")),
    (Autoscale.EXTEND, StaticString("EXTEND")),
]
