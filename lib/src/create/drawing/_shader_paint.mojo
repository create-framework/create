"""How a program's own `Shader` reaches the replay in the compiled library.

A canvas records in the program and replays in the compiled library, which
was compiled without the program's shader type (see `create/_native.mojo`).
So the generic recording call wraps the shader in a `_ShaderPaint`: the
shader, moved into a heap cell, and two C functions compiled into the
program, `_shade_row[S]`, which shades a run of pixels with it, and
`_drop_shader[S]`, which frees the cell. The replay calls `_shade_row` once
per run of pixels, never once per pixel, and the loop over the run's pixels is
the program's own code, compiled and inlined there.
"""

from std.memory import ArcPointer

from create._native import address, at, hand_over, take
from create.color.color import Color
from create.image._source import _Source
from create.image.pixel import Pixel
from create.image.shader import Shader, _check_fields
from create.math._transform32 import _Transform32
from create.math.point import Point32


comptime _ShadeCallback = def(Int, Int) thin abi("C") -> None
"""`_shade_row[S]`: the shader's and the `_ShadeRow`'s addresses."""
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
    heap cell and the function that shades a run of pixels with it.

    Copies share the cell, so copying one, and the `Paint` holding it, is a
    reference count. Two compare equal when they share a cell: the copies of
    one `canvas.fill(shader)`, not two calls with equal shaders."""

    var _cell: ArcPointer[_ShaderCell]
    var _shade: _ShadeCallback

    @staticmethod
    def of[S: Shader](shader: S) -> _ShaderPaint:
        """A copy of `shader`, to paint with."""
        _check_fields[S]()
        var cell = _ShaderCell(hand_over(shader.copy()), _drop_shader[S])
        return _ShaderPaint(_cell=ArcPointer(cell^), _shade=_shade_row[S])

    def __init__(
        out self, *, _cell: ArcPointer[_ShaderCell], _shade: _ShadeCallback
    ):
        self._cell = _cell
        self._shade = _shade

    def shade(self, mut row: _ShadeRow):
        """Write the colours of `row`'s pixels to `row.colors`."""
        self._shade(self._cell[].shader, address(row))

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
