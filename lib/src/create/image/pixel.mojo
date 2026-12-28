from create.color.color import Color32
from create.math.point import Point, Point32
from ._source import _Source


struct Pixel(Copyable, ImplicitlyCopyable, Movable, Writable):
    """One pixel a `Shader` shades: where it is, and what it is drawn over.

    - `position` is where the pixel's centre is. For a fill, it is in the
      coordinates the shape was drawn in, so the shader moves and turns with
      the shape. For `canvas.background` and `canvas.filter`, it is in the
      canvas's own coordinates (centred, y up, in design units) without the
      camera. For `image.filter`, it is in the image's own, as if it were
      drawn centred on `(0, 0)` at its own size, as
      `image.pixel(point, drawn_at=(0, 0))` reads them.
    - `local` runs from `(0, 0)` at the bottom-left corner to `(1, 1)` at the
      top-right corner of what is shaded: a shape's own box for a fill, which
      moves and turns with the shape as a `Gradient` does, and the whole
      canvas or image for a filter.
    - `color` is the colour of the source at this pixel, and `sample(point)`
      reads the source at another point. The source is the image being
      filtered, or for `canvas.filter`, the canvas as it was drawn just
      before the call. **A fill has no source,** so for a fill `color` and
      `sample` are `Color32.TRANSPARENT`.

    A shader calculates in `Float32`, so the points are `Point32`s and the
    colours `Color32`s: move a point by a `Vector32`, as in
    `pixel.position + Vector32(2, 0)`.
    """

    var position: Point32
    """Where the pixel's centre is."""
    var local: Point32
    """Where the pixel is across what is shaded, from `(0, 0)` at its
    bottom-left corner to `(1, 1)` at its top-right."""
    var color: Color32
    """The source's colour at this pixel, `Color32.TRANSPARENT` for a fill."""
    var _source: _Source

    def __init__(
        out self,
        *,
        _position: Point,
        _local: Point,
        _column: Int,
        _row: Int,
        _source: _Source,
    ):
        """The pixel at `_position` and `_local`, over the one in `_column`
        of `_row` of `_source`; for the library's own use. The column and row
        are given rather than worked out from `_position`, whose rounding to
        `Float32` could pick the pixel beside this one."""
        self.position = Point32(_position)
        self.local = Point32(_local)
        self.color = _source.texel(_column, _row)
        self._source = _source

    def sample(self, point: Point32) -> Color32:
        """The source's colour at `point`, in the same coordinates as
        `position`, read smoothly between the pixels around it. Past the
        source's edge it reads the edge's colour. For a fill, which has no
        source, it is `Color32.TRANSPARENT`."""
        return self._source.sample(point)

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Pixel(position=",
            self.position,
            ", local=",
            self.local,
            ", color=",
            self.color,
            ")",
        )
