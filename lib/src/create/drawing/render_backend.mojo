from std.reflection import call_location

from create._stop import _stop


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
    and `app.window.backend()` says which. Compare backends with `==`. The
    command line can choose it, `--gpu` or `--cpu`, through
    `RunSettings.from_arguments`.
    """

    var _value: Int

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

    @always_inline
    def __init__(out self, value: Int):
        """The backend numbered `value`, from 0 to 2 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 2):
            _stop(
                "RenderBackend",
                String("value must be from 0 to 2, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The backend's number, which `RenderBackend(value)` turns back into it.
        """
        return self._value

    def __eq__(self, other: RenderBackend) -> Bool:
        return self._value == other._value

    def __ne__(self, other: RenderBackend) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        if self == RenderBackend.CPU:
            writer.write("RenderBackend.CPU")
        elif self == RenderBackend.GPU:
            writer.write("RenderBackend.GPU")
        else:
            writer.write("RenderBackend.AUTO")
