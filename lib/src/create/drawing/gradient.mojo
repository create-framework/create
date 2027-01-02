from std.math import abs, max, min, sqrt
from std.memory import ArcPointer
from std.sys import size_of

from create.color.color import Color, _tinted
from .gradient_stop import GradientStop
from ._lanes import ALPHA_LANES, _lanes_of_colors, _spread
from create.math import Number
from create.math.transform import Transform
from create.math.point import Point
from create.math.vector import Vector


comptime _LINEAR = 0
comptime _RADIAL = 1

comptime _DEGENERATE = 1e-9
"""Below this, a direction has no line to run along and a box no extent to
span: the gradient paints its first stop. Small rather than zero, because
normalising a vector like `Vector(1e-300, 0)` loses precision."""


def _premultiplied(c: Color) -> SIMD[DType.float64, 4]:
    var a = Float64(Int(c.alpha)) / 255.0
    return SIMD[DType.float64, 4](
        Float64(Int(c.red)) * a,
        Float64(Int(c.green)) * a,
        Float64(Int(c.blue)) * a,
        a,
    )


def _byte(v: Float64) -> UInt8:
    return UInt8(Int(min(max(v, 0.0), 255.0) + 0.5))


comptime _RAMP_SIZE = 256
"""Entries in a gradient's colour ramp, at `t = i / (_RAMP_SIZE - 1)`. Both
replays read between neighbouring entries linearly (the CPU by hand, the GPU
by texture filtering), so this is the ramp the GPU backend uploads, entry for
texel."""

comptime _BAYER = SIMD[DType.int32, 16](
    0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5
)
"""The 4x4 ordered-dither matrix, row by row: pixel `(x, y)` takes entry
`(y % 4) * 4 + x % 4`. The GPU fragment shader holds the same table."""

comptime _FRACTION_BITS = 16
"""The CPU reads between ramp entries in fixed point: a position along the
ramp, and the dither threshold added to a channel, are whole numbers of
`1 << _FRACTION_BITS`ths of a step. Integers rather than floats keep the
vectorised reading (`_raster._shade_gradient`) cheap and equal to
`Gradient._sample` bit for bit."""

comptime _ONE = Int32(1 << _FRACTION_BITS)
"""One step along the ramp, or one level of a channel, in fixed point."""


@always_inline
def _threshold(x: Int, y: Int) -> Int32:
    """The dither threshold of pixel `(x, y)`, in `_ONE`ths of a level: the
    centre of its Bayer entry's sixteenth, `(entry + 0.5) / 16`, so strictly
    between 0 and 1."""
    return (2 * _BAYER[(y & 3) * 4 + (x & 3)] + 1) * (_ONE // 32)


@always_inline
def _ramp_position[w: Int](t: SIMD[DType.float64, w]) -> SIMD[DType.int32, w]:
    """Where parameters `t` fall along the ramp, in `_ONE`ths of a step from
    its first entry: clamped to the ramp, so 0 to `(_RAMP_SIZE - 1) * _ONE`.
    The position is clamped again once whole, so a NaN `t`, which may come
    through the first clamp, still falls on the ramp: the reads that use it
    are unchecked.
    """
    var whole = (_RAMP_SIZE - 1) * Int(_ONE)
    var position = (min(max(t, 0.0), 1.0) * Float64(whole)).cast[DType.int32]()
    return min(
        max(position, SIMD[DType.int32, w](0)), SIMD[DType.int32, w](whole)
    )


@always_inline
def _dithered[
    w: Int
](
    lo: SIMD[DType.int32, w],
    hi: SIMD[DType.int32, w],
    fraction: SIMD[DType.int32, w],
    threshold: SIMD[DType.int32, w],
) -> SIMD[DType.int32, w]:
    """Channels `fraction` `_ONE`ths of the way from `lo` to `hi`, floored
    after adding the dither `threshold`. Never more than 255, since the
    threshold is less than one level."""
    return (lo * _ONE + (hi - lo) * fraction + threshold) >> _FRACTION_BITS


def _straight(p: SIMD[DType.float64, 4]) -> Color:
    """Undo `_premultiplied`: back to a straight-alpha `Color`."""
    var a = p[3]
    if a <= 0.0:
        return Color.TRANSPARENT
    return Color(
        _byte(p[0] / a), _byte(p[1] / a), _byte(p[2] / a), _byte(a * 255.0)
    )


def _color_at(stops: List[Tuple[Float64, Color]], t: Float64) -> Color:
    """The colour at parameter `t`, blended premultiplied between the stops
    either side; the end colours carry on past them. Where two stops share a
    position (a hard edge), `t` at it takes the later."""
    var n = len(stops)
    if n == 0:
        return Color.TRANSPARENT
    if t < stops[0][0]:
        return stops[0][1]
    for i in range(1, n):
        var p1 = stops[i][0]
        if t < p1:
            var p0 = stops[i - 1][0]
            var f = (t - p0) / (p1 - p0)
            var a = _premultiplied(stops[i - 1][1])
            var b = _premultiplied(stops[i][1])
            return _straight(a + (b - a) * f)
    return stops[n - 1][1]


def _tinted_ramp(
    ramp: List[Color], tint: Color, opacity: Float64
) -> List[Color]:
    """Every colour of `ramp`, a whole number of fours, as `_tinted` gives it,
    worked out four at a time."""
    comptime assert size_of[Color]() == 4, "Color must be four bytes"
    var fade = opacity * (Float64(tint.alpha) / 255.0)
    var by = _lanes_of_colors(tint, tint, tint, tint).cast[DType.uint32]()
    var out = ramp.copy()
    var bytes = out.unsafe_ptr().unsafe_bitcast[UInt8]()
    for i in range(0, len(out), 4):
        var at = bytes.unsafe_offset(i * 4)
        var colors = at.unsafe_load[width=16]().cast[DType.uint32]()
        var a = (
            SIMD[DType.float64, 4](
                Float64(colors[3]),
                Float64(colors[7]),
                Float64(colors[11]),
                Float64(colors[15]),
            )
            * fade
        )
        # 0 for NaN too, as `_tinted` leaves it.
        var alphas = a.gt(0.0).select(
            min(a, SIMD[DType.float64, 4](255.0)), SIMD[DType.float64, 4](0.0)
        )
        at.unsafe_store[width=16](
            ALPHA_LANES.select(
                _spread(alphas.cast[DType.uint32]()), (colors * by + 127) // 255
            ).cast[DType.uint8]()
        )
    return out^


@fieldwise_init
struct _DeviceMapping(Copyable, ImplicitlyCopyable, Movable):
    """A gradient's parameter as a function of device pixel position.

    `u` and `v` are affine in the device coordinates, each as `(per x, per
    y, at the origin, unused)`: for a linear gradient `u` is the parameter
    itself and `v` unused; for a radial one they are the pixel's position
    in the box's unit space, measured from `center`, and the parameter is
    their length. Affine is what lets the GPU carry `u` and `v` per vertex
    and interpolate them exactly.
    """

    var u: SIMD[DType.float64, 4]
    var v: SIMD[DType.float64, 4]
    var radial: Bool

    def t[
        w: Int = 1
    ](self, x: SIMD[DType.float64, w], y: Float64) -> SIMD[DType.float64, w]:
        """The parameter at device positions `(x, y)`, one per lane of `x`.
        One pixel and four (`_raster._shade_gradient`) share this code, so
        they work out the same parameter bit for bit."""
        var u = self.u[0] * x + self.u[1] * y + self.u[2]
        if not self.radial:
            return u
        var v = self.v[0] * x + self.v[1] * y + self.v[2]
        return sqrt(u * u + v * v)


struct Gradient(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """A smooth run of colours across a shape's fill, or across the
    background.

    ```mojo
    var sky = Gradient.linear(Color.hex(0x0B1D3A), Color.hex(0xF4A261))
    canvas.background(sky)
    canvas.fill(Gradient.radial(Color.WHITE, Color.WHITE.with(alpha=0)))
    canvas.circle((0, 0), 80)
    ```

    **Placed by the shape, not the world.** A gradient spans the bounding box
    of the shape it fills, in the shape's own coordinates, so it moves and
    turns with the shape and one `Style` looks the same on every entity.

    - `linear` runs along `direction`, top to bottom by default. The line is
      just long enough for the box's two farthest corners to land exactly on
      the first and last stop, as in CSS.
    - `radial` runs out from `center`, given in the box's own unit space
      (`(0, 0)` its middle, `(1, 1)` its top-right corner), to the box's
      edges: a circle on a square box, an ellipse on a long one. Its size
      stays put when `center` moves.

    **Stops** are positions from 0 to 1, each with a colour. Given only
    colours, they are spaced evenly; given `(position, colour)` pairs, each
    position is clamped to 0..1 and to no less than the stop before it.
    Before the first stop and after the last, the end colours carry on.
    Colours blend premultiplied, so a fade to `Color.TRANSPARENT` doesn't
    pass through grey.

    A zero `direction` has no line to run along, and a box with no width (or
    height) has nothing to span, so the gradient paints its first stop.
    `direction` is kept as given, so `==` and printing round-trip.

    Copying one is cheap: the stops are shared, never changed after
    construction.
    """

    var _kind: Int
    var _stops: ArcPointer[List[Tuple[Float64, Color]]]
    var _ramp: ArcPointer[List[Color]]
    """`_RAMP_SIZE` colours sampled evenly from the stops, built once with
    them, so neither replay walks the stops per pixel."""
    var direction: Vector
    """`linear` only: which way the colours run, first stop to last."""
    var center: Point
    """`radial` only: where the first stop sits, in the box's unit space."""

    def __init__(
        out self,
        *,
        _kind: Int,
        var _stops: List[Tuple[Float64, Color]],
        _direction: Vector,
        _center: Point,
    ):
        var stops = _stops^
        var floor = 0.0
        for i in range(len(stops)):
            var position = max(min(stops[i][0], 1.0), floor)
            stops[i] = (position, stops[i][1])
            floor = position
        var ramp = List[Color](capacity=_RAMP_SIZE)
        for i in range(_RAMP_SIZE):
            ramp.append(_color_at(stops, Float64(i) / Float64(_RAMP_SIZE - 1)))
        self._kind = _kind
        self._ramp = ArcPointer(ramp^)
        self._stops = ArcPointer(stops^)
        self.direction = _direction
        self.center = _center

    @staticmethod
    def _even(
        first: Color, rest: VariadicList[Color, _]
    ) -> List[Tuple[Float64, Color]]:
        var stops: List[Tuple[Float64, Color]] = [(0.0, first)]
        var n = len(rest)
        for i in range(n):
            stops.append((Float64(i + 1) / Float64(n), rest[i]))
        return stops^

    @staticmethod
    def _placed(stops: List[GradientStop]) -> List[Tuple[Float64, Color]]:
        var placed = List[Tuple[Float64, Color]](capacity=len(stops))
        for stop in stops:
            placed.append((stop.position, stop.color))
        return placed^

    @staticmethod
    def linear(
        first: Color, *rest: Color, direction: Vector = Vector.DOWN
    ) -> Gradient:
        """Evenly spaced colours along `direction`; one colour is a solid."""
        return Gradient(
            _kind=_LINEAR,
            _stops=Gradient._even(first, rest),
            _direction=direction,
            _center=Point(0.0, 0.0),
        )

    @staticmethod
    def linear(
        stops: List[GradientStop],
        *,
        direction: Vector = Vector.DOWN,
    ) -> Gradient:
        """Colours at the given positions along `direction`:
        `Gradient.linear([(0, Color.BLUE), (0.7, Color.PURPLE), (1, Color.ORANGE)])`.
        """
        return Gradient(
            _kind=_LINEAR,
            _stops=Gradient._placed(stops),
            _direction=direction,
            _center=Point(0.0, 0.0),
        )

    @staticmethod
    def radial(
        first: Color, *rest: Color, center: Point = Point(0.0, 0.0)
    ) -> Gradient:
        """Evenly spaced colours out from `center` to the box's edges."""
        return Gradient(
            _kind=_RADIAL,
            _stops=Gradient._even(first, rest),
            _direction=Vector.DOWN,
            _center=center,
        )

    @staticmethod
    def radial(
        stops: List[GradientStop],
        *,
        center: Point = Point(0.0, 0.0),
    ) -> Gradient:
        """Colours at the given positions out from `center` to the box's
        edges."""
        return Gradient(
            _kind=_RADIAL,
            _stops=Gradient._placed(stops),
            _direction=Vector.DOWN,
            _center=center,
        )

    def __eq__(self, other: Gradient) -> Bool:
        if self._kind != other._kind or len(self._stops[]) != len(
            other._stops[]
        ):
            return False
        if self._kind == _LINEAR and self.direction != other.direction:
            return False
        if self._kind == _RADIAL and self.center != other.center:
            return False
        for i in range(len(self._stops[])):
            if (
                self._stops[][i][0] != other._stops[][i][0]
                or self._stops[][i][1] != other._stops[][i][1]
            ):
                return False
        return True

    def __ne__(self, other: Gradient) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        # The stops form always, so the output reads back exactly.
        writer.write(
            "Gradient.linear([" if self._kind
            == _LINEAR else "Gradient.radial(["
        )
        for i in range(len(self._stops[])):
            if i > 0:
                writer.write(", ")
            writer.write(
                "(", self._stops[][i][0], ", ", self._stops[][i][1], ")"
            )
        if self._kind == _LINEAR:
            writer.write("], direction=", self.direction, ")")
        else:
            writer.write("], center=", self.center, ")")

    def color_at(self, t: Number) -> Color:
        """The colour `t` of the way along the gradient, from 0 at its start
        to 1 at its end: what a shape it fills is painted there. Before the
        first stop and after the last, and so below 0 and above 1, it is the
        end colour. Where two stops share a position, it is the later's.

        Use it to colour things by a number, such as a heat map's cells or a
        health bar:

        ```mojo
        # In `update`, with a `heat: Gradient` field and a `health` from 0 to 1:
        canvas.fill(self.heat.color_at(self.health))
        ```
        """
        var at = Float64(t)
        # Not a number counts as 0, as it does where a fill is painted.
        return _color_at(self._stops[], at if at == at else 0.0)

    def _sample(self, t: Float64, x: Int, y: Int) -> Color:
        """What pixel `(x, y)` paints at parameter `t`: read linearly between
        the two nearest ramp entries, then dithered to bytes, so a long
        gradient doesn't band. A colour the ramp holds exactly comes out
        unchanged. Read in fixed point (see `_FRACTION_BITS`)."""
        ref ramp = self._ramp[]
        var position = Int(_ramp_position[1](t))
        var i = min(position >> _FRACTION_BITS, _RAMP_SIZE - 2)
        var fraction = Int32(position - (i << _FRACTION_BITS))
        var a = ramp[i]
        var b = ramp[i + 1]
        var lo = SIMD[DType.uint8, 4](a.red, a.green, a.blue, a.alpha).cast[
            DType.int32
        ]()
        var hi = SIMD[DType.uint8, 4](b.red, b.green, b.blue, b.alpha).cast[
            DType.int32
        ]()
        var c = _dithered[4](
            lo,
            hi,
            SIMD[DType.int32, 4](fraction),
            SIMD[DType.int32, 4](_threshold(x, y)),
        ).cast[DType.uint8]()
        return Color(c[0], c[1], c[2], c[3])

    def _t_at(self, local: Point, center: Point, half: Vector) -> Float64:
        """The gradient parameter at `local`, for a box centred on `center`
        with half-extents `half`, all in the shape's own coordinates. 0 for
        a degenerate direction or box, which `_at` maps to the first stop."""
        var p = local - center
        if self._kind == _LINEAR:
            var length = self.direction.magnitude()
            if length < _DEGENERATE:
                return 0.0
            var dx = self.direction.x / length
            var dy = self.direction.y / length
            var reach = half.x * abs(dx) + half.y * abs(dy)
            if reach < _DEGENERATE:
                return 0.0
            return 0.5 + (p.x * dx + p.y * dy) / (2.0 * reach)
        if half.x < _DEGENERATE or half.y < _DEGENERATE:
            return 0.0
        var u = p.x / half.x - self.center.x
        var v = p.y / half.y - self.center.y
        return sqrt(u * u + v * v)

    def _device_mapping(
        self, inverse: Transform, center: Point, half: Vector
    ) -> _DeviceMapping:
        """`_t_at` in device pixels, for a box centred on `center` with
        half-extents `half` in the shape's own coordinates, and `inverse`
        mapping device pixels back into those coordinates."""
        # The local position is affine in the device one, row by row of
        # `inverse`: x along (m00, m01, m02), y along (m10, m11, m12),
        # each measured from the box's centre.
        var lx = SIMD[DType.float64, 4](
            inverse._xx, inverse._xy, inverse._x0 - center.x, 0.0
        )
        var ly = SIMD[DType.float64, 4](
            inverse._yx, inverse._yy, inverse._y0 - center.y, 0.0
        )
        var zero = SIMD[DType.float64, 4](0.0)
        if self._kind == _LINEAR:
            var length = self.direction.magnitude()
            if length < _DEGENERATE:
                return _DeviceMapping(zero, zero, False)
            var dx = self.direction.x / length
            var dy = self.direction.y / length
            var reach = half.x * abs(dx) + half.y * abs(dy)
            if reach < _DEGENERATE:
                return _DeviceMapping(zero, zero, False)
            var u = (lx * dx + ly * dy) / (2.0 * reach)
            u[2] += 0.5
            return _DeviceMapping(u, zero, False)
        if half.x < _DEGENERATE or half.y < _DEGENERATE:
            return _DeviceMapping(zero, zero, True)
        var u = lx / half.x
        var v = ly / half.y
        u[2] -= self.center.x
        v[2] -= self.center.y
        return _DeviceMapping(u, v, True)

    def _stops_key(self) -> Int:
        """A hash of the stops (all a ramp depends on) for caching one per
        distinct ramp. Equal stops give equal keys; a collision is told apart
        by `_same_stops`."""
        var h = len(self._stops[])
        for ref stop in self._stops[]:
            var c = stop[1]
            h = h * 1000003 ^ Int(stop[0] * 65536.0)
            h = h * 1000003 ^ (
                Int(c.red) << 24
                | Int(c.green) << 16
                | Int(c.blue) << 8
                | Int(c.alpha)
            )
        return h

    def _same_stops(self, other: Gradient) -> Bool:
        """Whether the two have the same ramp, to within the level that tinting
        one may round it by (`_tinted`)."""
        ref a = self._stops[]
        ref b = other._stops[]
        if len(a) != len(b):
            return False
        for i in range(len(a)):
            if a[i][0] != b[i][0] or a[i][1] != b[i][1]:
                return False
        return True

    def _opaque(self) -> Bool:
        """Whether every pixel it paints is opaque: every stop is."""
        ref stops = self._stops[]
        if len(stops) == 0:
            return False
        for i in range(len(stops)):
            if stops[i][1].alpha != 255:
                return False
        return True

    def _visible(self) -> Bool:
        """Whether it paints anything at all: some stop isn't transparent."""
        ref stops = self._stops[]
        for i in range(len(stops)):
            if stops[i][1].alpha > 0:
                return True
        return False

    def _tinted(self, tint: Color, opacity: Float64 = 1.0) -> Gradient:
        """The same gradient with every stop multiplied by `tint` and its
        alpha by `opacity`, as a command resolves a colour's.

        The ramp is tinted entry by entry rather than built again from the
        stops, since a program that fades its shapes does this for every one.
        Each entry is within a level of what building it would give, and one
        that lands on a stop is that stop's colour exactly. An `opacity` above
        1 can clamp an alpha, which changes how the colours between two stops
        mix, so its ramp is built."""
        var stops = self._stops[].copy()
        for i in range(len(stops)):
            stops[i] = (stops[i][0], _tinted(stops[i][1], tint, opacity))
        if opacity > 1.0:
            return Gradient(
                _kind=self._kind,
                _stops=stops^,
                _direction=self.direction,
                _center=self.center,
            )
        var out = self
        out._stops = ArcPointer(stops^)
        out._ramp = ArcPointer(_tinted_ramp(self._ramp[], tint, opacity))
        return out
