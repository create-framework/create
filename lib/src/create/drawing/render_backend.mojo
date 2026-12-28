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
    along antialiased edges. `AUTO` picks one of the two as the run starts,
    and `Window.main().backend()` says which. Compare backends with `==`. The
    command line can choose it, `--gpu` or `--cpu`, through
    `RunSettings.from_arguments`.
    """

    var value: Int

    comptime CPU = RenderBackend(0)
    """Create's own rasteriser, on the CPU."""
    # replays onto a Surface through _raster.mojo
    comptime GPU = RenderBackend(1)
    """The graphics card, through Vulkan on Linux and Metal on macOS. A run
    raises where neither is available."""
    # replays through GPURenderer: see _gpu_renderer.mojo
    comptime AUTO = RenderBackend(2)
    """`GPU` where the machine has a graphics card that can draw the frames,
    and `CPU` elsewhere: where Vulkan or Metal isn't available, or its
    driver draws on the CPU itself, which is slower than Create's own rasteriser. Without
    a window it is `CPU`, so a headless run draws the same pixels on every
    machine. The default."""
    # resolved by _run, in run.mojo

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
        elif self == RenderBackend.AUTO:
            writer.write("RenderBackend.AUTO")
        else:
            writer.write("RenderBackend(", self.value, ")")
