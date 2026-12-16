# A type of its own, like `WindowMode`: it keeps a backend constant from
# binding to a neighbouring `Int` parameter by position (`run_headless(w, h,
# RenderBackend.GPU)` once meant `frames=1` on the CPU, and compiled). The
# constructor is not `@implicit` for the same reason.
struct RenderBackend(
    Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """Which renderer draws a run's frames: `run`'s and `run_headless`'s
    `backend`.

    Fixed for the run. Both draw the same frame, apart from tiny differences
    along antialiased edges. Compare backends with `==`. The command line
    can choose it, `--gpu` or `--cpu`, through `RunSettings.from_arguments`.
    """

    var value: Int

    comptime CPU = RenderBackend(0)
    """Create's own rasteriser, on the CPU. The default."""
    # replays onto a Surface through _raster.mojo
    comptime GPU = RenderBackend(1)
    """OpenGL 3.3."""
    # replays through GLRenderer: see _gl_backend.mojo

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: RenderBackend) -> Bool:
        return self.value == other.value

    def __ne__(self, other: RenderBackend) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        if self == RenderBackend.CPU:
            writer.write("RenderBackend.CPU")
        elif self == RenderBackend.GPU:
            writer.write("RenderBackend.GPU")
        else:
            writer.write("RenderBackend(", self.value, ")")
