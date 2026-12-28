"""A command's shader placed in device pixels, and a rectangle of pixels
shaded with it, for both replays: the CPU's fills a shape's runs from it,
and the GPU backend uploads the rectangle as a texture (see the README's
"Shaders")."""

from create.image._source import _Source
from create.math._transform32 import _Transform32
from create.math.point import Point
from create.math.transform import Transform
from create.math.vector import Vector
from ._command import RenderCommand, _fill_box
from ._pool import claim_shared_pool, release_shared_pool, shared_pool
from ._raster import _PlacedShader


def placed_shader(c: RenderCommand, m: Transform) -> _PlacedShader:
    """`c`'s fill shader placed in device pixels, for a command mapped to
    them by `m`: its `position` in `c`'s own coordinates, and its `local`
    across its `_fill_box`. The transforms are combined in `Float64`, and
    only the results rounded."""
    var fill = c.paint._fill_shader().value()
    var to_position = m.inverse()
    return _PlacedShader(
        fill.shader,
        _Transform32(to_position),
        _Transform32(box_to_local(_fill_box(c)) @ to_position),
        _Source.none(),
        fill.tint,
    )


def box_to_local(box: Tuple[Point, Vector]) -> Transform:
    """From a command's own coordinates to `local`: `(0, 0)` at the bottom
    left of `box`, its centre and half-extents, and `(1, 1)` at its top
    right. A box with no width or height puts every point at its middle."""
    var sx = 0.5 / box[1].x if box[1].x > 0.0 else 0.0
    var sy = 0.5 / box[1].y if box[1].y > 0.0 else 0.0
    return Transform(
        _xx=sx,
        _xy=0.0,
        _x0=0.5 - box[0].x * sx,
        _yx=0.0,
        _yy=sy,
        _y0=0.5 - box[0].y * sy,
    )


comptime _SHADE_TILE_ROWS = 16
"""How many rows of a shaded rectangle one tile of the pool shades."""
comptime _SHADE_TILED_PIXELS = 64 * 64
"""The fewest pixels a rectangle has for `shade_rect` to wake the pool."""


struct _ShadeJob(Movable):
    """What each tile of `shade_rect` reads: the shader and the rectangle,
    and the buffer the rows go to."""

    var shader: _PlacedShader
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    var pixels: Int
    """The address of the first byte of the buffer."""

    def __init__(
        out self,
        shader: _PlacedShader,
        x: Int,
        y: Int,
        width: Int,
        height: Int,
        pixels: Int,
    ):
        self.shader = shader
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.pixels = pixels

    def rows(self, first: Int, last: Int):
        """Shade rows `first` to `last - 1` of the rectangle."""
        for row in range(first, last):
            var at = Pointer[UInt8, MutUntrackedOrigin](
                unsafe_from_address=self.pixels + row * self.width * 4
            )
            self.shader.shade(self.x, self.y + row, self.width, at)


def _shade_tile(context: Int, tile: Int, thread: Int) raises:
    ref job = Pointer[_ShadeJob, MutUntrackedOrigin](
        unsafe_from_address=context
    )[]
    var first = tile * _SHADE_TILE_ROWS
    job.rows(first, min(first + _SHADE_TILE_ROWS, job.height))


def shade_rect(
    shader: _PlacedShader, x: Int, y: Int, width: Int, height: Int
) raises -> List[UInt8]:
    """The `width` x `height` device pixels from `(x, y)` shaded with
    `shader`, RGBA, row by row from the top, straight rather than
    premultiplied: in tiles of rows on the process's pool of threads when it
    is large enough to gain from them and no replay holds the pool."""
    var pixels = List[UInt8](length=max(width, 0) * max(height, 0) * 4, fill=0)
    if width <= 0 or height <= 0:
        return pixels^
    var job = _ShadeJob(shader, x, y, width, height, Int(pixels.unsafe_ptr()))
    var tiles = (height + _SHADE_TILE_ROWS - 1) // _SHADE_TILE_ROWS
    var done = False
    if width * height >= _SHADE_TILED_PIXELS and tiles > 1:
        if claim_shared_pool():
            try:
                ref pool = shared_pool()
                if pool.threads() > 1:
                    pool.run[_shade_tile](Int(Pointer(to=job)), tiles)
                    done = True
            finally:
                release_shared_pool()
    if not done:
        job.rows(0, height)
    _ = job^
    return pixels^
