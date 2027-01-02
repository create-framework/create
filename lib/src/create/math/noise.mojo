from .number import NumberOf, _name
from .functions import _clamped
from std.math import floor, isfinite

from .point import PointOf
from .random import Random
from .util import _lerp
from create._stop import _stop
from std.reflection import SourceLocation, call_location


comptime Noise = NoiseOf[.float64]
comptime Noise32 = NoiseOf[.float32]
"""A `Noise` that calculates in `Float32`, the precision graphics cards
calculate in, for a `Shader` to hold as a field. It does everything a `Noise`
does, with `Point32` in the place of `Point`, and the same seed gives the same
field. `Noise32(noise)` makes one from a `Noise`.

Make it once, outside the shader's `color`: it works out a table of 256
numbers, which every pixel then reads."""


struct NoiseOf[dtype: DType](Copyable, Movable, Writable):
    """Smooth pseudo-random values: `.at(x)`, `.at(position)`, and
    `.at(position, time)`, each in `[0.0, 1.0]`.

    Where `Random` gives independent samples that jump from one call to the
    next, `Noise` is a field: nearby inputs give nearby values, so a terrain
    height, a wandering position, or a flow-field angle drifts instead of
    jittering. The range is `Random.float()`'s, so it swaps in wherever the
    jitter should be smooth; `lerp(-a, a, n)` makes it signed.

    `Noise()` seeds itself from the clock and `Noise(seed)` takes one; the same
    seed always gives the same field. Nothing changes after construction, so
    `.at` reads rather than advances, and a copy is the same field.

    `feature_size` is the distance, in the units passed to `.at`, over which
    the field goes from one value to an unrelated one: hills about 120 units
    across are `Noise(feature_size=120)`. It divides `x` and `position` but
    not `time`, so an animation's rate is set at the call,
    `noise.at(position, time=t * 0.3)`, independently of the spatial scale.

    `octaves` layers the field over itself at doubling frequencies, each
    layer's weight `falloff` times the last: one octave is plain, blobby
    Perlin; the default four at 0.5 add the finer detail of a coastline or a
    cloud edge. The layers are averaged by weight, so the range stays
    `[0, 1]`. Fewer than one octave, or a `falloff` or `feature_size` that
    isn't finite and more than 0, stops the program.

    Improved Perlin noise (2002). Its value at a whole-number lattice point,
    after dividing by `feature_size`, is exactly 0.5.

    A `Shader` calculates in `Float32`, so it holds a `Noise32` instead.
    """

    var _seed: Int
    var _octaves: Int
    var _falloff: Scalar[Self.dtype]
    var _feature_size: Scalar[Self.dtype]
    # Held in the value itself, so that a shader can take it to the card.
    var _permutation: Array[UInt8, 256]

    @always_inline
    def __init__(
        out self,
        *,
        octaves: Int = 4,
        falloff: NumberOf[Self.dtype] = 0.5,
        feature_size: NumberOf[Self.dtype] = 1.0,
    ):
        _check(octaves, falloff._value, feature_size._value, call_location())
        # A clock-seeded `Random` picks the seed, so two fields made back to
        # back still differ. The seed is kept, so the field can be rebuilt.
        self = Self(
            Random().seed(),
            octaves=octaves,
            falloff=falloff,
            feature_size=feature_size,
        )

    @always_inline
    def __init__(
        out self,
        seed: Int,
        *,
        octaves: Int = 4,
        falloff: NumberOf[Self.dtype] = 0.5,
        feature_size: NumberOf[Self.dtype] = 1.0,
    ):
        _check(octaves, falloff._value, feature_size._value, call_location())
        self._seed = seed
        self._octaves = octaves
        self._falloff = falloff._value
        self._feature_size = feature_size._value
        # The seed picks one of the 256! orderings.
        var order = List[UInt8](capacity=256)
        for i in range(256):
            order.append(UInt8(i))
        var random = Random(seed)
        random.shuffle(order)
        self._permutation = Array[UInt8, 256](fill=0)
        for i in range(256):
            self._permutation[i] = order[i]

    def __init__[other: DType, //](out self, noise: NoiseOf[other]):
        """The same field in this type's precision: `Noise32(noise)` rounds a
        `Noise`'s settings to `Float32`, and `Noise(noise)` turns a `Noise32`
        back."""
        self._seed = noise._seed
        self._octaves = noise._octaves
        self._falloff = noise._falloff.cast[Self.dtype]()
        self._feature_size = noise._feature_size.cast[Self.dtype]()
        self._permutation = noise._permutation.copy()

    def at(self, x: NumberOf[Self.dtype]) -> Scalar[Self.dtype]:
        """The field along a line: a value that wanders smoothly as `x` (a
        time, say) moves. NaN or infinity gives NaN, as in the other two."""
        return self._layered[1](x._value / self._feature_size, 0.0, 0.0)

    def at(self, position: PointOf[Self.dtype]) -> Scalar[Self.dtype]:
        """The field over the plane: terrain, texture, a flow-field angle."""
        return self._layered[2](
            position.x / self._feature_size,
            position.y / self._feature_size,
            0.0,
        )

    def at(
        self, position: PointOf[Self.dtype], time: NumberOf[Self.dtype]
    ) -> Scalar[Self.dtype]:
        """The plane field, animated: it evolves smoothly as `time` moves.
        `time` is not divided by `feature_size`; scale it at the call."""
        return self._layered[3](
            position.x / self._feature_size,
            position.y / self._feature_size,
            time._value,
        )

    def seed(self) -> Int:
        """The seed that decides the field: for a `Noise()`, the one taken from
        the clock, to save or show."""
        return self._seed

    def octaves(self) -> Int:
        """How many layers the field is made of."""
        return self._octaves

    def falloff(self) -> Scalar[Self.dtype]:
        """How strong each layer is compared with the one before it."""
        return self._falloff

    def feature_size(self) -> Scalar[Self.dtype]:
        """The distance over which the field goes from one value to an
        unrelated one."""
        return self._feature_size

    def write_to[W: Writer](self, mut writer: W):
        # The seed too, so a clock-seeded field can be rebuilt from its print.
        writer.write(
            _name[Self.dtype]("Noise"),
            "(seed=",
            self._seed,
            ", octaves=",
            self._octaves,
            ", falloff=",
            self._falloff,
            ", feature_size=",
            self._feature_size,
            ")",
        )

    def _layered[
        dimensions: Int
    ](
        self,
        x: Scalar[Self.dtype],
        y: Scalar[Self.dtype],
        z: Scalar[Self.dtype],
    ) -> Scalar[Self.dtype]:
        # Sum the octaves, then divide by the total weight: every kernel
        # reaches at most ±1, so the average does too, and the clamp only
        # guards rounding. Time doubles with space, so finer layers also
        # change faster.
        var total: Scalar[Self.dtype] = 0.0
        var weight: Scalar[Self.dtype] = 1.0
        var weight_sum: Scalar[Self.dtype] = 0.0
        var frequency: Scalar[Self.dtype] = 1.0
        for _ in range(self._octaves):
            comptime if dimensions == 1:
                total += weight * self._raw1(x * frequency)
            elif dimensions == 2:
                total += weight * self._raw2(x * frequency, y * frequency)
            else:
                total += weight * self._raw3(
                    x * frequency, y * frequency, z * frequency
                )
            weight_sum += weight
            weight *= self._falloff
            frequency *= 2.0
        return _clamped(0.5 + 0.5 * total / weight_sum, 0.0, 1.0)

    @staticmethod
    def _fade(t: Scalar[Self.dtype]) -> Scalar[Self.dtype]:
        # 6t⁵ − 15t⁴ + 10t³: flat first and second derivatives at 0 and 1, so
        # cells join without visible creases.
        return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)

    def _hash(self, i: Int) -> Int:
        # The mask keeps the read inside the table's 256 entries, so it skips
        # `List`'s bounds check, which cost noise as much as its arithmetic.
        return Int(self._permutation.unsafe_ptr()[unsafe_offset=i & 255])

    @staticmethod
    def _gradient1(hash: Int, x: Scalar[Self.dtype]) -> Scalar[Self.dtype]:
        return x if hash & 1 == 0 else -x

    @staticmethod
    def _gradient2(
        hash: Int, x: Scalar[Self.dtype], y: Scalar[Self.dtype]
    ) -> Scalar[Self.dtype]:
        # Eight directions: the four diagonals, then the four axes.
        var h = hash & 7
        if h < 4:
            var u = x if h & 1 == 0 else -x
            var v = y if h & 2 == 0 else -y
            return u + v
        if h == 4:
            return x
        if h == 5:
            return -x
        if h == 6:
            return y
        return -y

    @staticmethod
    def _gradient3(
        hash: Int,
        x: Scalar[Self.dtype],
        y: Scalar[Self.dtype],
        z: Scalar[Self.dtype],
    ) -> Scalar[Self.dtype]:
        # Perlin's twelve cube-edge directions, four of them repeated to
        # fill sixteen slots.
        var h = hash & 15
        var u = x if h < 8 else y
        var v = y if h < 4 else (x if h == 12 or h == 14 else z)
        return (u if h & 1 == 0 else -u) + (v if h & 2 == 0 else -v)

    def _raw1(self, x: Scalar[Self.dtype]) -> Scalar[Self.dtype]:
        var cell = floor(x)
        var i = Int(cell)
        var f = x - cell
        # Peaks at ±0.5 mid-cell; doubled to reach ±1.
        return 2.0 * _lerp(
            Self._gradient1(self._hash(i), f),
            Self._gradient1(self._hash(i + 1), f - 1.0),
            Self._fade(f),
        )

    def _raw2(
        self, x: Scalar[Self.dtype], y: Scalar[Self.dtype]
    ) -> Scalar[Self.dtype]:
        var cell_x = floor(x)
        var cell_y = floor(y)
        var i = Int(cell_x)
        var j = Int(cell_y)
        var fx = x - cell_x
        var fy = y - cell_y
        var a = self._hash(i) + j
        var b = self._hash(i + 1) + j
        var u = Self._fade(fx)
        # Diagonal gradients of length √2 reach ±1 at a cell's centre.
        return _lerp(
            _lerp(
                Self._gradient2(self._hash(a), fx, fy),
                Self._gradient2(self._hash(b), fx - 1.0, fy),
                u,
            ),
            _lerp(
                Self._gradient2(self._hash(a + 1), fx, fy - 1.0),
                Self._gradient2(self._hash(b + 1), fx - 1.0, fy - 1.0),
                u,
            ),
            Self._fade(fy),
        )

    def _raw3(
        self,
        x: Scalar[Self.dtype],
        y: Scalar[Self.dtype],
        z: Scalar[Self.dtype],
    ) -> Scalar[Self.dtype]:
        var cell_x = floor(x)
        var cell_y = floor(y)
        var cell_z = floor(z)
        var i = Int(cell_x)
        var j = Int(cell_y)
        var k = Int(cell_z)
        var fx = x - cell_x
        var fy = y - cell_y
        var fz = z - cell_z
        var a = self._hash(i) + j
        var aa = self._hash(a) + k
        var ab = self._hash(a + 1) + k
        var b = self._hash(i + 1) + j
        var ba = self._hash(b) + k
        var bb = self._hash(b + 1) + k
        var u = Self._fade(fx)
        var v = Self._fade(fy)
        return _lerp(
            _lerp(
                _lerp(
                    Self._gradient3(self._hash(aa), fx, fy, fz),
                    Self._gradient3(self._hash(ba), fx - 1.0, fy, fz),
                    u,
                ),
                _lerp(
                    Self._gradient3(self._hash(ab), fx, fy - 1.0, fz),
                    Self._gradient3(self._hash(bb), fx - 1.0, fy - 1.0, fz),
                    u,
                ),
                v,
            ),
            _lerp(
                _lerp(
                    Self._gradient3(self._hash(aa + 1), fx, fy, fz - 1.0),
                    Self._gradient3(self._hash(ba + 1), fx - 1.0, fy, fz - 1.0),
                    u,
                ),
                _lerp(
                    Self._gradient3(self._hash(ab + 1), fx, fy - 1.0, fz - 1.0),
                    Self._gradient3(
                        self._hash(bb + 1), fx - 1.0, fy - 1.0, fz - 1.0
                    ),
                    u,
                ),
                v,
            ),
            Self._fade(fz),
        )


@always_inline
def _check[
    dtype: DType, //
](
    octaves: Int,
    falloff: Scalar[dtype],
    feature_size: Scalar[dtype],
    at: SourceLocation,
):
    """Stop the program unless `Noise`'s settings describe a field: at least
    one octave, and a finite falloff and feature size more than 0."""
    if octaves < 1:
        _stop("Noise", String("octaves must be 1 or more, got ", octaves), at)
    if not (falloff > 0 and isfinite(falloff)):  # NaN included
        _stop(
            "Noise",
            String("falloff must be finite and more than 0, got ", falloff),
            at,
        )
    if not (feature_size > 0 and isfinite(feature_size)):
        _stop(
            "Noise",
            String(
                "feature_size must be finite and more than 0, got ",
                feature_size,
            ),
            at,
        )
