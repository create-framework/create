"""The analysis behind every level and spectrum, checked offline: samples
written into a ring, as the audio thread writes them, and measured."""

from std.math import cos, log, sin
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_true,
)

from create.math import TAU
from create.audio._analyser import _Analyser, _Ring, _WINDOW
from create.audio._fft import _FFT

comptime _RATE = 44100


def _sine(frequency: Float64, amplitude: Float64 = 1.0) -> _Ring:
    var ring = _Ring()
    for i in range(_WINDOW):
        var t = Float64(i) / Float64(_RATE)
        ring.write(Float32(amplitude * sin(TAU * frequency * t)))
    return ring^


def _strongest(bands: List[Float64]) -> Int:
    var best = 0
    for i in range(len(bands)):
        if bands[i] > bands[best]:
            best = i
    return best


def test_the_fft_of_an_impulse_is_flat_and_of_a_constant_is_one_bin() raises:
    var fft = _FFT(8)
    var real: List[Float64] = [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
    var imaginary = List[Float64](length=8, fill=0.0)
    fft.transform(real, imaginary)
    for i in range(8):
        assert_almost_equal(real[i], 1.0, atol=1e-12)
        assert_almost_equal(imaginary[i], 0.0, atol=1e-12)
    real = List[Float64](length=8, fill=1.0)
    imaginary = List[Float64](length=8, fill=0.0)
    fft.transform(real, imaginary)
    assert_almost_equal(real[0], 8.0, atol=1e-12)
    for i in range(1, 8):
        assert_almost_equal(real[i], 0.0, atol=1e-12)


def test_the_fft_finds_a_cosine_in_its_bin() raises:
    var fft = _FFT(64)
    var real = List[Float64](capacity=64)
    for i in range(64):
        real.append(cos_at(i, 5, 64))
    var imaginary = List[Float64](length=64, fill=0.0)
    fft.transform(real, imaginary)
    assert_almost_equal(real[5], 32.0, atol=1e-9)
    assert_almost_equal(real[59], 32.0, atol=1e-9)
    assert_almost_equal(real[6], 0.0, atol=1e-9)


def cos_at(i: Int, cycles: Int, size: Int) -> Float64:
    return cos(TAU * Float64(cycles * i) / Float64(size))


def test_silence_reads_nothing() raises:
    var analyser = _Analyser(_RATE)
    analyser.read(_Ring())
    assert_equal(analyser.level(), 0.0)
    for band in analyser.spectrum(32):
        assert_equal(band, 0.0)


def test_a_full_scale_sine_reads_its_root_mean_square() raises:
    var analyser = _Analyser(_RATE)
    analyser.read(_sine(440))
    assert_almost_equal(analyser.level(), 0.7071, atol=0.01)
    var quiet = _Analyser(_RATE)
    quiet.read(_sine(440, amplitude=0.25))
    assert_almost_equal(quiet.level(), 0.177, atol=0.01)


def test_a_sine_peaks_in_its_own_band() raises:
    var analyser = _Analyser(_RATE)
    analyser.read(_sine(1000))
    var bands = analyser.spectrum(64)
    assert_equal(len(bands), 64)
    var peak = _strongest(bands)
    # The band holding 1 kHz, of 64 from 20 Hz to 20 kHz.
    var expected = Int(64.0 * log(1000.0 / 20.0) / log(1000.0))
    assert_true(abs(peak - expected) <= 1, String(peak, " ", expected))
    assert_true(bands[peak] > 0.9)
    assert_true(bands[peak - 3] < bands[peak] * 0.5)
    assert_true(bands[peak + 3] < bands[peak] * 0.5)
    for band in bands:
        assert_true(band >= 0.0 and band <= 1.0)


def test_smoothing_moves_half_way_in_a_half_life() raises:
    var analyser = _Analyser(_RATE)
    analyser.smoothing = 0.05
    var ring = _Ring()
    analyser.read(ring)
    assert_equal(analyser.level(), 0.0)
    # A constant 1.0 has a level of 1; write a half-life's worth of it.
    for _ in range(Int(0.05 * Float64(_RATE))):
        ring.write(1.0)
    analyser.read(ring)
    assert_almost_equal(analyser.level(), 0.5, atol=0.01)
    # Read again with nothing new written: the level holds.
    assert_almost_equal(analyser.level(), 0.5, atol=0.01)


def test_spectra_of_two_sizes_are_each_smoothed() raises:
    var analyser = _Analyser(_RATE)
    analyser.read(_Ring())
    _ = analyser.spectrum(8)
    _ = analyser.spectrum(32)
    # A half-life's worth of a full-scale sine moves the strongest band of
    # each half way.
    var ring = _Ring()
    for i in range(Int(0.05 * Float64(_RATE))):
        ring.write(Float32(sin(TAU * 1000.0 * Float64(i) / Float64(_RATE))))
    analyser.read(ring)
    for count in [8, 32]:
        var bands = analyser.spectrum(count)
        assert_equal(len(bands), count)
        assert_almost_equal(bands[_strongest(bands)], 0.5, atol=0.01)


def test_no_smoothing_reads_at_once() raises:
    var analyser = _Analyser(_RATE)
    analyser.smoothing = 0.0
    analyser.read(_Ring())
    _ = analyser.level()
    analyser.read(_sine(440))
    assert_almost_equal(analyser.level(), 0.7071, atol=0.01)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
