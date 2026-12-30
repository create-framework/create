"""Runs a function that gives a pixel's colour on the graphics card, for every
pixel of a rectangle at once.

This is the only file that imports `max`, Modular's package that runs code on
the graphics card, and it imports nothing from `create`: it knows neither
`Shader` nor `Pixel`. `_shader_paint.mojo` gives it the function to run, with
the bytes that function reads. So if Create ever runs its shaders through
another package, this file is what changes (see "Layering" in
lib/ARCHITECTURE.md).

It is compiled into a program that uses a shader, never into the compiled
library, which doesn't know the shader's type. A program built on a machine
with no graphics card, or with one that Mojo has no target for, has no code for
one, and shades on the CPU everywhere.
"""

from std.ffi import _Global

from max.gpu import global_idx
from max.gpu.host import DeviceBuffer, DeviceContext
from max.gpu.host.info import try_default_accelerator_succeeds


comptime PixelBody = def(Int, Int, Int, Int) thin -> UInt32
"""Gives one pixel's colour, on the graphics card. It takes the addresses of the
settings, the placement, and the source, and the pixel's index, and returns the
colour's red, green, blue, and alpha, red in the lowest byte."""

comptime _HAS_TARGET = try_default_accelerator_succeeds()
"""Whether the program is built for a graphics card that Mojo can compile for.
`has_accelerator` is `True` for any card the compiler finds, such as an
older NVIDIA one, and compiling a kernel for one that Mojo has no target for
stops the build."""
comptime _BLOCK = 256
"""How many pixels the card shades as one group."""
comptime _PROBE_PIXELS = 1000
"""How many pixels the probe calculates: not a whole number of blocks."""


struct _Device(Movable):
    """The graphics card the process shades on, opened once."""

    var context: Optional[DeviceContext[]]
    """`None` until the first rectangle is shaded. Kept once it has failed,
    since letting go of it, or opening another, can end the program."""
    var unusable: Bool
    """Whether it couldn't be opened, calculated the probe wrongly, or
    stopped working after a kernel crashed. It stays so for the process."""
    var output: Optional[DeviceBuffer[.uint32]]
    """Where the kernels write, kept between calls and replaced by a larger
    one when a rectangle needs it."""
    var source: Optional[DeviceBuffer[.uint8]]
    """Where the kernels read a source from, kept as `output` is."""

    def __init__(out self):
        self.context = None
        self.unusable = False
        self.output = None
        self.source = None

    def open(mut self) raises:
        """Open the card, if it isn't open. Raise if it can't be used."""
        if self.context:
            return
        try:
            self.context = DeviceContext()
            self._probe()
        except e:
            self.unusable = True
            raise Error("cannot use the graphics card (", e, ")")

    def check(mut self):
        """Find out whether the card still works, after a kernel failed: one
        that crashed, such as by reading a bad address, leaves the card failing
        every kernel after it, but one the card refused doesn't."""
        try:
            self._probe()
        except:
            self.unusable = True

    def _probe(mut self) raises:
        """Raise unless the card calculates a small kernel's numbers right. A
        card can load a kernel and still run it wrongly, which nothing else
        would report."""
        var setting = Float32(0.25)
        var placement = UInt32(7)
        var pixels = List[UInt32](length=_PROBE_PIXELS, fill=0)
        self.run[_probe_pixel](
            Int(Pointer(to=setting)),
            4,
            Int(Pointer(to=placement)),
            4,
            0,
            0,
            _PROBE_PIXELS,
            Int(pixels.unsafe_ptr()),
        )
        # Both are read through their addresses alone, which don't keep them.
        _ = setting
        _ = placement
        for i in range(_PROBE_PIXELS):
            if pixels[i] != UInt32(i // 4 + 7):
                raise Error("it calculates a small test wrongly")

    def run[
        body: PixelBody
    ](
        mut self,
        settings: Int,
        settings_size: Int,
        placement: Int,
        placement_size: Int,
        source: Int,
        source_size: Int,
        count: Int,
        pixels: Int,
    ) raises:
        """`shade`, on the context, which is open."""
        ref context = self.context.value()
        # A shader with no fields has no bytes, and a buffer needs one.
        var settings_there = context.enqueue_create_buffer[.uint8](
            max(settings_size, 1)
        )
        if settings_size > 0:
            context.enqueue_copy(settings_there, _bytes(settings))
        var placement_there = context.enqueue_create_buffer[.uint8](
            placement_size
        )
        context.enqueue_copy(placement_there, _bytes(placement))
        # Without a source, the kernel is still given a buffer, which `body`
        # doesn't read.
        if not self.source or len(self.source.value()) < source_size:
            self.source = context.enqueue_create_buffer[.uint8](
                max(source_size, 1)
            )
        var source_there = self.source.value().create_sub_buffer[.uint8](
            0, max(source_size, 1)
        )
        if source_size > 0:
            context.enqueue_copy(source_there, _bytes(source))
        if not self.output or len(self.output.value()) < count:
            self.output = context.enqueue_create_buffer[.uint32](count)
        var output = self.output.value().create_sub_buffer[.uint32](0, count)

        var kernel = context.compile_function[_shade_pixels[body]]()
        context.enqueue_function(
            kernel,
            output,
            settings_there,
            placement_there,
            source_there,
            Int64(count),
            grid_dim=(count + _BLOCK - 1) // _BLOCK,
            block_dim=_BLOCK,
        )
        context.enqueue_copy(
            dst_ptr=Pointer[UInt32, MutUntrackedOrigin](
                unsafe_from_address=pixels
            ),
            src_buf=output,
        )
        context.synchronize()


def _open() -> _Device:
    return _Device()


comptime _DEVICE = _Global["create_shading_device", _open]
"""The process's device. Every build of a program that `create watch` loads
shares it, and so skips opening one of its own."""


def _bytes(address: Int) -> Pointer[UInt8, ImmUntrackedOrigin]:
    return Pointer[UInt8, ImmUntrackedOrigin](unsafe_from_address=address)


def _shade_pixels[
    body: PixelBody
](
    output: Pointer[UInt32, MutUntrackedOrigin],
    settings: Pointer[UInt8, ImmUntrackedOrigin],
    placement: Pointer[UInt8, ImmUntrackedOrigin],
    source: Pointer[UInt8, ImmUntrackedOrigin],
    count: Int64,
):
    """The kernel: one pixel, on the card."""
    var i = Int(global_idx.x)
    if i < Int(count):
        output[unsafe_offset=i] = body(
            Int(settings), Int(placement), Int(source), i
        )


def _probe_pixel(settings: Int, placement: Int, source: Int, i: Int) -> UInt32:
    var scale = Pointer[Float32, ImmUntrackedOrigin](
        unsafe_from_address=settings
    )[]
    var offset = Pointer[UInt32, ImmUntrackedOrigin](
        unsafe_from_address=placement
    )[]
    return UInt32(Float32(i) * scale) + offset


def has_device() -> Bool:
    """Whether there is a graphics card to try: one that runs Mojo, of the
    kind this program was built for, and that hasn't turned out to be
    unusable. It opens none, so it is quick, and the card may still turn out
    not to run a shader."""
    comptime if _HAS_TARGET:
        if DeviceContext.number_of_devices() == 0:
            return False
        try:
            return not _DEVICE.get_or_create_ptr()[].unusable
        except:
            return False
    else:
        return False


def shade[
    body: PixelBody
](
    settings: Int,
    settings_size: Int,
    placement: Int,
    placement_size: Int,
    source: Int,
    source_size: Int,
    count: Int,
    pixels: Int,
) raises -> Bool:
    """Write `body`'s colour for each index from 0 to `count - 1` to the
    `UInt32`s at `pixels`, calculated on the graphics card, and wait for them.
    Return whether the card did: `False` when there is none to use.

    `settings`, `placement`, and `source` are the addresses of what `body`
    reads, and their sizes in bytes. All are copied to the card, so they must
    be plain values. A `source_size` of 0 is for a `body` that reads no source.
    The caller keeps them, and `pixels`, alive.

    The first call opens the card, which takes about 0.2 s. Raise if it can't
    be opened, or can't run `body`. When that leaves the card unusable, every
    later call returns `False`. Not for several threads at once.
    """
    if count <= 0:
        return False
    comptime if _HAS_TARGET:
        # Before a context is made: with no device, that ends the program.
        if not has_device():
            return False
        ref device = _DEVICE.get_or_create_ptr()[]
        device.open()
        try:
            device.run[body](
                settings,
                settings_size,
                placement,
                placement_size,
                source,
                source_size,
                count,
                pixels,
            )
        except e:
            device.check()
            if device.unusable:
                raise Error(
                    e,
                    (
                        "\nThe graphics card can't run another shader until"
                        " the program is started again, and `create watch`"
                        " too if it runs the program"
                    ),
                )
            raise e^
        return True
    else:
        return False
