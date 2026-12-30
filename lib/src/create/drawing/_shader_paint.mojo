"""How a program's own `Shader` reaches the replay in the compiled library.

A canvas records in the program and replays in the compiled library, which
was compiled without the program's shader type (see `create/_native.mojo`).
So the generic recording call wraps the shader in a `_ShaderPaint`: the
shader, moved into a heap cell, and three C functions compiled into the
program: `_shade_row[S]`, which shades a run of pixels with it on the CPU,
`_shade_on_gpu[S]`, which shades a rectangle with it on the graphics card, and
`_drop_shader[S]`, which frees the cell. The replay calls `_shade_row` once
per run of pixels, never once per pixel, and the loop over the run's pixels is
the program's own code, compiled and inlined there.
"""

from std.memory import ArcPointer
from std.sys import size_of

from create._native import Slot, address, at, hand_over, take
from create.color.color import Color
from create.image._source import _Source
from create.image.pixel import Pixel
from create.image.shader import Shader, _check_fields
from create.math._transform32 import _Transform32
from create.math.point import Point32
from ._gpu_shading import shade


comptime _ShadeCallback = def(Int, Int) thin abi("C") -> None
"""`_shade_row[S]`: the shader's and the `_ShadeRow`'s addresses."""
comptime _ShadeOnGPUCallback = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`_shade_on_gpu[S]`: the shader's, the `_ShadeRect`'s, the pixels', and an
error `String`'s addresses."""
comptime _DropCallback = def(Int) thin abi("C") -> None
"""`_drop_shader[S]`: the shader cell's address."""


struct _ShadeRow(Movable):
    """A run of pixels for a shader to shade, and where to write their
    colours.

    The run is the pixels `x` to `x + count - 1` of device row `y`; each
    pixel's centre, `(x + i + 0.5, y + 0.5)`, maps through `to_position` to
    the `Pixel`'s `position` and through `to_local` to its `local`. `source`,
    if it has pixels, is as large as the device's, so the pixel is over the
    one in the same column and row of it. The colours go to `colors`, four
    bytes each, red, green, blue, and alpha, straight rather than
    premultiplied, as `Color` holds them."""

    var y: Int
    var x: Int
    var count: Int
    var to_position: _Transform32
    var to_local: _Transform32
    var source: _Source
    var colors: Pointer[UInt8, MutUntrackedOrigin]

    def __init__(
        out self,
        *,
        y: Int,
        x: Int,
        count: Int,
        to_position: _Transform32,
        to_local: _Transform32,
        source: _Source,
        colors: Pointer[UInt8, MutUntrackedOrigin],
    ):
        self.y = y
        self.x = x
        self.count = count
        self.to_position = to_position
        self.to_local = to_local
        self.source = source
        self.colors = colors


def _shade_row[S: Shader](shader: Int, row: Int) abi("C"):
    ref s = at[S](shader)
    ref r = at[_ShadeRow](row)
    var cy = Float32(r.y) + 0.5
    for i in range(r.count):
        # Each pixel mapped on its own rather than stepped from the last, so
        # a pixel's numbers don't depend on where its run starts.
        var center = Point32(Float32(r.x + i) + 0.5, cy)
        var c = s.color(
            Pixel(
                _position=r.to_position.apply(center),
                _local=r.to_local.apply(center),
                _column=r.x + i,
                _row=r.y,
                _source=r.source,
            )
        )
        var off = i * 4
        r.colors[unsafe_offset=off] = c.red
        r.colors[unsafe_offset=off + 1] = c.green
        r.colors[unsafe_offset=off + 2] = c.blue
        r.colors[unsafe_offset=off + 3] = c.alpha


@fieldwise_init
struct _ShadeRect(ImplicitlyCopyable, Movable):
    """A rectangle of pixels for a shader to shade on the graphics card: the
    `width` x `height` device pixels from `(x, y)`, placed as a `_ShadeRow`'s
    are. Its bytes are copied to the card, and the pixels of its `source`, if
    it has any, separately, since an address in main memory means nothing
    there."""

    var x: Int
    var y: Int
    var width: Int
    var height: Int
    var to_position: _Transform32
    var to_local: _Transform32
    var source: _Source


def _gpu_pixel[
    S: Shader
](shader: Int, rect: Int, source: Int, i: Int) -> UInt32:
    """The colour of pixel `i` of a `_ShadeRect`, row by row from the top, as
    `_gpu_shading` runs it on the card: the pixel `_shade_row` would shade
    there. `source` is where the card holds the pixels of the rectangle's
    source, if it has one."""
    ref r = at[_ShadeRect](rect)
    var there = r.source
    if there.pixels:
        there.pixels = Pointer[UInt8, MutUntrackedOrigin](
            unsafe_from_address=source
        )
    var column = r.x + i % r.width
    var row = r.y + i // r.width
    var center = Point32(Float32(column) + 0.5, Float32(row) + 0.5)
    var c = at[S](shader).color(
        Pixel(
            _position=r.to_position.apply(center),
            _local=r.to_local.apply(center),
            _column=column,
            _row=row,
            _source=there,
        )
    )
    return (
        UInt32(c.red)
        | UInt32(c.green) << 8
        | UInt32(c.blue) << 16
        | UInt32(c.alpha) << 24
    )


def _shade_on_gpu[
    S: Shader
](shader: Int, rect: Int, pixels: Int, error: Int) abi("C") -> Bool:
    ref r = at[_ShadeRect](rect)
    var source = 0
    var source_size = 0
    if r.source.pixels:
        source = Int(r.source.pixels.value())
        source_size = r.source.width * r.source.height * 4
    try:
        return shade[_gpu_pixel[S]](
            shader,
            size_of[S](),
            rect,
            size_of[_ShadeRect](),
            source,
            source_size,
            r.width * r.height,
            pixels,
        )
    except e:
        at[String](error) = String(e)
        return False


def _drop_shader[S: Shader](shader: Int) abi("C"):
    _ = take[S](shader)


struct _ShaderCell(Movable):
    """The shader's heap cell, freed by the program's own destructor for it
    when the last `_ShaderPaint` sharing it goes, on whichever side of the
    boundary that is: both allocate through the Mojo runtime's shared
    allocator."""

    var shader: Int
    var drop: _DropCallback

    def __init__(out self, shader: Int, drop: _DropCallback):
        self.shader = shader
        self.drop = drop

    def __deinit__(deinit self):
        self.drop(self.shader)


struct _ShaderPaint(Copyable, Equatable, ImplicitlyCopyable, Movable):
    """A program's shader, as a command paints with it: a share of its
    heap cell and the functions that shade pixels with it.

    Copies share the cell, so copying one, and the `Paint` holding it, is a
    reference count. Two compare equal when they share a cell: the copies of
    one `canvas.fill(shader)`, not two calls with equal shaders."""

    var _cell: ArcPointer[_ShaderCell]
    var _shade: _ShadeCallback
    var _shade_on_gpu: _ShadeOnGPUCallback

    @staticmethod
    def of[S: Shader](shader: S) -> _ShaderPaint:
        """A copy of `shader`, to paint with."""
        _check_fields[S]()
        var cell = _ShaderCell(hand_over(shader.copy()), _drop_shader[S])
        return _ShaderPaint(
            _cell=ArcPointer(cell^),
            _shade=_shade_row[S],
            _shade_on_gpu=_shade_on_gpu[S],
        )

    def __init__(
        out self,
        *,
        _cell: ArcPointer[_ShaderCell],
        _shade: _ShadeCallback,
        _shade_on_gpu: _ShadeOnGPUCallback,
    ):
        self._cell = _cell
        self._shade = _shade
        self._shade_on_gpu = _shade_on_gpu

    def shade(self, mut row: _ShadeRow):
        """Write the colours of `row`'s pixels to `row.colors`."""
        self._shade(self._cell[].shader, address(row))

    def shade_on_gpu(self, rect: _ShadeRect, pixels: Int) raises -> Bool:
        """Write the colours of `rect`'s pixels to the `rect.width *
        rect.height * 4` bytes at `pixels`, row by row, shaded on the graphics
        card. Return whether they were: `False` when there is no card to use.
        Raise if there is one and it can't run the shader."""
        var placed = Slot(rect)
        var error = Slot(String())
        var shaded = self._shade_on_gpu(
            self._cell[].shader, placed.address(), pixels, error.address()
        )
        _ = placed^
        var message = error^.take()
        if message:
            raise Error(message)
        return shaded

    def __eq__(self, other: Self) -> Bool:
        return self._cell[].shader == other._cell[].shader

    def __ne__(self, other: Self) -> Bool:
        return not self == other


@fieldwise_init
struct _ShaderFill(Copyable, ImplicitlyCopyable, Movable):
    """A `_ShaderPaint` as a command paints it: the shader and the style's
    tint."""

    var shader: _ShaderPaint
    var tint: Color
    """The style's tint, its alpha scaled by opacity, which multiplies every
    colour the shader gives, since they are known only when it is replayed.
    White until the command folds the style's in."""

    def _visible(self) -> Bool:
        """Whether it may paint anything: the tint isn't transparent."""
        return self.tint.alpha > 0
