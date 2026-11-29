from std.testing import TestSuite, assert_true, assert_equal
from create.math.random import Random


def test_float_in_unit_interval() raises -> None:
    # float() is half-open [0, 1), matching int(low, high)'s convention
    var rng = Random(42)
    var out_of_range = 0
    for _ in range(1000):
        var v = rng.float()
        if not (v >= 0.0 and v < 1.0):
            out_of_range += 1
    assert_equal(out_of_range, 0, "renders outside [0, 1) out of 1000")


def test_float_range() raises -> None:
    # float(low, high) inherits float()'s half-open convention
    var rng = Random(1)
    var out_of_range = 0
    for _ in range(1000):
        var v = rng.float(5.0, 10.0)
        if not (v >= 5.0 and v < 10.0):
            out_of_range += 1
    assert_equal(out_of_range, 0, "renders outside [5, 10) out of 1000")


def test_int_range() raises -> None:
    # int(low, high) is half-open — the convention float() now matches
    var rng = Random(7)
    var out_of_range = 0
    for _ in range(1000):
        var v = rng.int(3, 8)
        if not (v >= 3 and v < 8):
            out_of_range += 1
    assert_equal(out_of_range, 0, "renders outside [3, 8) out of 1000")


def test_bool_roughly_half() raises -> None:
    var rng = Random(99)
    var true_count = 0
    for _ in range(1000):
        if rng.bool():
            true_count += 1
    # Expect ~500 of 1000; tolerate a 100-render (10 percentage point) band
    var deviation = abs(true_count - 500)
    assert_true(
        deviation <= 100,
        "true_count=" + String(true_count) + ", deviation=" + String(deviation),
    )


def test_deterministic_seed() raises -> None:
    var a = Random(12345)
    var b = Random(12345)
    assert_equal(a.float(), b.float())


def test_different_seeds_differ() raises -> None:
    var a = Random(1)
    var b = Random(2)
    # Astronomically unlikely to match
    assert_equal(a.float() == b.float(), False)


def test_float_golden_vectors() raises -> None:
    # First eight float() outputs for seed 42 — pins SplitMix64 seeding and
    # the xoroshiro128+ step so a change to either fails loudly instead of
    # staying "deterministic".
    var rng = Random(42)
    assert_equal(rng.float(), 0.09216857653620136)
    assert_equal(rng.float(), 0.3780919777020453)
    assert_equal(rng.float(), 6.4189222747979e-05)
    assert_equal(rng.float(), 0.6636138713760317)
    assert_equal(rng.float(), 0.8932261481311832)
    assert_equal(rng.float(), 0.461576336210219)
    assert_equal(rng.float(), 0.9560477333629563)
    assert_equal(rng.float(), 0.28366761234964777)


def test_float_below_one_at_largest_draw() raises -> None:
    # A state whose next raw draw is UInt64.MAX, the one most likely to round
    # up to 1.0 when it becomes a Float64
    var rng = Random(0)
    rng._s0 = 0
    rng._s1 = UInt64.MAX
    var v = rng.float()
    assert_true(v < 1.0, "v=" + String(v))


def test_entropy_seeded_default_ctor_differs() raises -> None:
    var a = Random()
    var b = Random()
    # Made back to back: the clock alone can repeat (Apple silicon ticks
    # every ~42 ns), so this checks the per-generator count in the seed
    assert_equal(a.float() == b.float(), False)


def test_int_golden_vectors() raises -> None:
    # First eight int(0, 1_000_000) outputs for seed 42
    var rng = Random(42)
    assert_equal(rng.int(0, 1000000), 92168)
    assert_equal(rng.int(0, 1000000), 378091)
    assert_equal(rng.int(0, 1000000), 64)
    assert_equal(rng.int(0, 1000000), 663613)
    assert_equal(rng.int(0, 1000000), 893226)
    assert_equal(rng.int(0, 1000000), 461576)
    assert_equal(rng.int(0, 1000000), 956047)
    assert_equal(rng.int(0, 1000000), 283667)


def test_int_unbiased_over_a_large_span() raises -> None:
    # 2^64 is about 2.67 spans of 0x6000000000000000, so taking a draw
    # modulo the span would make the lower half come up about 56% of the
    # time; an unbiased int gives 50%
    var rng = Random(5)
    var span = 0x6000000000000000
    var lower = 0
    var count = 10000
    for _ in range(count):
        if rng.int(0, span) < span // 2:
            lower += 1
    var share = Float64(lower) / Float64(count)
    assert_true(abs(share - 0.5) < 0.02, "lower half=" + String(share))


def test_gaussian_mean_and_deviation() raises -> None:
    # 10,000 draws: the sample mean and deviation land near 0 and 1, and
    # about 68% fall within one deviation of the mean
    var rng = Random(3)
    var count = 10000
    var total = 0.0
    var squares = 0.0
    var within_one = 0
    for _ in range(count):
        var v = rng.gaussian()
        total += v
        squares += v * v
        if abs(v) < 1.0:
            within_one += 1
    var mean = total / Float64(count)
    var deviation = (squares / Float64(count) - mean * mean) ** 0.5
    assert_true(abs(mean) < 0.05, "mean=" + String(mean))
    assert_true(abs(deviation - 1.0) < 0.05, "deviation=" + String(deviation))
    var share = Float64(within_one) / Float64(count)
    assert_true(abs(share - 0.6827) < 0.02, "within one=" + String(share))


def test_gaussian_scaled() raises -> None:
    # gaussian(mean, deviation) is gaussian() moved and stretched
    var a = Random(8)
    var b = Random(8)
    for _ in range(100):
        var expected = 50.0 + a.gaussian() * 10.0
        assert_true(abs(b.gaussian(50, 10) - expected) < 1e-9)


def test_gaussian_finite() raises -> None:
    var rng = Random(11)
    for _ in range(10000):
        var v = rng.gaussian()
        assert_true(v == v and abs(v) < 10.0, "v=" + String(v))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
