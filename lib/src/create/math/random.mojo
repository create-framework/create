from .constants import TAU
from .number import Number
from .vector import Vector
from create._stop import _stop
from std.atomic import Atomic
from std.reflection import call_location
from std.math import cos, log, sqrt
from std.ffi import _Global
from std.time import perf_counter_ns


def _new_random_count() -> Atomic[UInt64]:
    return Atomic[UInt64](0)


comptime _RANDOM_COUNT = _Global["create_random_count", _new_random_count]
"""Process-wide count of clock-seeded generators, mixed into each seed."""


struct Random(Movable):
    """A seeded pseudo-random generator: `.float()`, `.int()`, `.bool()`,
    `.gaussian()`, `.direction()`, `.choice()`, and `.shuffle()`.

    `Random()` seeds itself from the clock and `Random(seed)` takes one, which
    is the difference that matters: a seeded generator replays the same
    sequence every run, so a procedurally generated level or a particle burst
    can be reproduced exactly while it is being tuned. `seed()` gives the seed
    back, whichever it came from.

    xoroshiro128++: fast and well-distributed, not cryptographic. Don't render
    keys or tokens from it.
    """

    var _seed: Int
    var _s0: UInt64
    var _s1: UInt64

    def __init__(out self):
        # The clock alone can repeat: on Apple silicon it ticks every ~42 ns,
        # so two generators made back to back would share a seed. The count
        # of generators made so far, spread by the golden-ratio constant,
        # keeps every one in the process distinct.
        var count: UInt64 = 0
        try:
            count = _RANDOM_COUNT.get_or_create_ptr()[].fetch_add(1)
        except:
            pass
        var mixed = UInt64(perf_counter_ns()) + count * 0x9E3779B97F4A7C15
        # Without the top bit, so the seed is never a negative number.
        self = Self(Int(mixed & 0x7FFFFFFFFFFFFFFF))

    def __init__(out self, seed: Int):
        """Started from `seed`, which can be any whole number: the same one
        always gives the same numbers in the same order."""
        self._seed = seed
        # SplitMix64 to initialise state from seed, which avoids bad zero states
        var z = UInt64(seed) + 0x9E3779B97F4A7C15
        z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) * 0x94D049BB133111EB
        self._s0 = z ^ (z >> 31)
        z = self._s0 + 0x9E3779B97F4A7C15
        z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) * 0x94D049BB133111EB
        self._s1 = z ^ (z >> 31)

    @staticmethod
    def _rotl(x: UInt64, k: Int) -> UInt64:
        return (x << UInt64(k)) | (x >> UInt64(64 - k))

    def _next(mut self) -> UInt64:
        var s0 = self._s0
        var s1 = self._s1
        var result = Self._rotl(s0 + s1, 17) + s0
        s1 ^= s0
        self._s0 = Self._rotl(s0, 49) ^ s1 ^ (s1 << 21)
        self._s1 = Self._rotl(s1, 28)
        return result

    def seed(self) -> Int:
        """The seed it started from: `Random(random.seed())` gives the same
        numbers again from the first one. For a `Random()`, it is the one
        taken from the clock, to save or show."""
        return self._seed

    def float(mut self) -> Float64:
        """A number in `[0.0, 1.0)`: 1.0 itself is never returned."""
        # The top 53 bits, which a `Float64` holds exactly. Dividing all 64
        # would round the largest values up to 2^64, and so to 1.0.
        return Float64(self._next() >> 11) * (1.0 / 9007199254740992.0)

    @always_inline
    def float(mut self, low: Number, high: Number) -> Float64:
        """A number in `[low, high)`. A `high` less than `low` stops the
        program."""
        var start = Float64(low)
        var end = Float64(high)
        if end < start:
            _stop(
                "Random.float",
                String(
                    "high must be at least low, got low=", start, ", high=", end
                ),
                call_location(),
            )
        return start + self.float() * (end - start)

    @always_inline
    def int(mut self, low: Int, high: Int) -> Int:
        """A whole number in `[low, high)`: `high` is excluded, so
        `r.int(0, len(items))` indexes a list without going off the end. A
        `high` that isn't more than `low` leaves nothing to pick from, and
        stops the program."""
        if high <= low:
            _stop(
                "Random.int",
                String(
                    "high must be more than low, got low=", low, ", high=", high
                ),
                call_location(),
            )
        return self._int(low, high)

    def _int(mut self, low: Int, high: Int) -> Int:
        """`int`, with `high` known to be more than `low`."""
        # Lemire's method: the high half of draw * span is in [0, span), and
        # redrawing the few draws whose low half falls under `threshold`
        # makes every result equally likely. Taking the draw modulo the span
        # would favour the low results whenever span doesn't divide 2^64.
        var span = UInt64(high - low)
        var product = (
            self._next().cast[DType.uint128]() * span.cast[DType.uint128]()
        )
        if product.cast[DType.uint64]() < span:
            var threshold = (0 - span) % span  # 2^64 mod span
            while product.cast[DType.uint64]() < threshold:
                product = (
                    self._next().cast[DType.uint128]()
                    * span.cast[DType.uint128]()
                )
        return low + Int((product >> 64).cast[DType.uint64]())

    def gaussian(mut self) -> Float64:
        """A number on a bell curve around 0, with a standard deviation of 1:
        about two in three fall between -1 and 1, and almost all between -3
        and 3."""
        # Box-Muller: two uniform numbers make one normally distributed one.
        # `1 - float()` is in (0, 1], so the logarithm never sees zero.
        var radius = sqrt(-2.0 * log(1.0 - self.float()))
        return radius * cos(TAU * self.float())

    @always_inline
    def gaussian(mut self, mean: Number, deviation: Number) -> Float64:
        """A number on a bell curve around `mean`: about two in three fall
        within `deviation` of it, and almost all within three times that. A
        `deviation` below 0 stops the program."""
        var spread = Float64(deviation)
        if not spread >= 0:  # NaN included
            _stop(
                "Random.gaussian",
                String("deviation must be 0 or more, got ", spread),
                call_location(),
            )
        return Float64(mean) + self.gaussian() * spread

    def bool(mut self) -> Bool:
        """A coin flip: `True` half the time."""
        return self._next() & 1 == 1

    @always_inline
    def bool(mut self, chance: Number) -> Bool:
        """`True` with the given chance, from 0 (never) to 1 (always):
        `r.bool(0.1)` is `True` one time in ten. A `chance` outside 0 to 1 stops
        the program."""
        var limit = Float64(chance)
        if not 0 <= limit <= 1:  # NaN included
            _stop(
                "Random.bool",
                String("chance must be from 0 to 1, got ", limit),
                call_location(),
            )
        return self.float() < limit

    @always_inline
    def direction(mut self, magnitude: Number = 1) -> Vector:
        """A vector of `magnitude` pointing anywhere, every direction equally
        likely: a spark's velocity, or a step for something that wanders. A
        `magnitude` below 0 stops the program."""
        var size = Float64(magnitude)
        if size < 0:
            _stop(
                "Random.direction",
                String("magnitude must be 0 or more, got ", size),
                call_location(),
            )
        return Vector.from_angle(TAU * self.float(), size)

    @always_inline
    def choice[T: Copyable](mut self, items: List[T]) -> T:
        """A copy of one of `items`, each equally likely. An empty `items`
        stops the program."""
        if len(items) == 0:
            _stop("Random.choice", "items must not be empty", call_location())
        return items[self._int(0, len(items))].copy()

    def shuffle[T: Copyable](mut self, mut items: List[T]):
        """Puts `items` in a random order, every order equally likely, as a
        dealer shuffles a deck of cards."""
        # Fisher-Yates: each place, from the last down, takes an item picked
        # from those not yet placed.
        for i in range(len(items) - 1, 0, -1):
            items.swap_elements(i, self._int(0, i + 1))
