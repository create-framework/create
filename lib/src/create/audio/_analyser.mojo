"""Measuring sound: its loudness and its spectrum, from its latest samples.

A source, such as the device's mix, a playback, or the microphone, writes its
samples into a `_Ring` on the audio thread. The main thread copies the ring
into an `_Analyser`, under the lock the source shares with it, and works out
the level and the spectrum from the copy, without the lock.
"""

from std.math import cos, log10, sqrt

from create._native import Slot, address, entry
from create.math import TAU
from ._fft import _FFT

comptime _Level = def(Int) thin abi("C") -> Float64
"""`create_analyser_level`: the address of the `_Analyser`; its level."""
comptime _Spectrum = def(Int, Int, Int) thin abi("C") -> None
"""`create_analyser_spectrum`: the address of the `_Analyser`, the number of
bands, and the address of the `List[Float64]` to write them into."""

comptime _WINDOW = 2048
"""The samples a spectrum is worked out from, and the ring holds."""
comptime _LEVEL_WINDOW = 1024
"""The latest samples a level is worked out from."""
comptime _LOWEST = 20.0
"""The lowest frequency the bands cover, in hertz: about the lowest people
hear."""
comptime _HIGHEST = 20000.0
"""The highest frequency the bands cover, in hertz, unless half the sample
rate is lower."""
comptime _QUIETEST_DB = -90.0
"""The decibels a band reads 0 at: anything quieter reads 0 too."""
comptime _LOUDEST_DB = -10.0
"""The decibels a band reads 1 at, below a full-scale sine's 0 dB, so music,
whose strength is spread over many frequencies, still reaches it."""
comptime _DEFAULT_SMOOTHING = 0.05


struct _Ring(Movable):
    """The latest `_WINDOW` samples of a source, mono, written on the audio
    thread. Allocated when it is made, so writing allocates nothing."""

    var samples: List[Float32]
    var head: Int
    """Where the next sample goes."""
    var written: Int
    """Samples written so far, all told: the source's own clock."""

    def __init__(out self):
        self.samples = List[Float32](length=_WINDOW, fill=0.0)
        self.head = 0
        self.written = 0

    @always_inline
    def write(mut self, sample: Float32):
        self.samples[self.head] = sample
        self.head = (self.head + 1) % _WINDOW
        self.written += 1


struct _Bands(Copyable, Movable):
    """The last spectrum of one number of bands, which the next is smoothed
    from."""

    var values: List[Float64]
    var written: Int
    """The source's `written` when it was worked out."""

    def __init__(out self, var values: List[Float64], written: Int):
        self.values = values^
        self.written = written


struct _Analyser(Movable):
    """The main thread's side of measuring a source: a copy of its ring, and
    the level and spectrum worked out from the copy, smoothed over time."""

    var sample_rate: Float64
    var smoothing: Float64
    """The half-life, in seconds, of the smoothing: how long a reading takes
    to move half way to a new value. 0 is no smoothing."""
    var samples: List[Float64]
    """The ring's samples when last read, oldest first."""
    var written: Int
    """The ring's `written` when last read."""
    var level_value: Float64
    var level_written: Int
    """`written` when the level was last worked out; -1 before it was."""
    var spectra: List[_Bands]
    """The last spectrum of each number of bands asked for, so spectra of
    different sizes are smoothed apart."""
    var fft: _FFT
    var window: List[Float64]
    """The Hann window, which fades the samples in and out at the edges of
    the transform, so the sound doesn't seem to jump there."""
    var real: List[Float64]
    var imaginary: List[Float64]

    def __init__(out self, sample_rate: Int):
        self.sample_rate = Float64(sample_rate)
        self.smoothing = _DEFAULT_SMOOTHING
        self.samples = List[Float64](length=_WINDOW, fill=0.0)
        self.written = 0
        self.level_value = 0.0
        self.level_written = -1
        self.spectra = List[_Bands]()
        self.fft = _FFT(_WINDOW)
        self.window = List[Float64](capacity=_WINDOW)
        for i in range(_WINDOW):
            self.window.append(
                0.5 - 0.5 * cos(TAU * Float64(i) / Float64(_WINDOW - 1))
            )
        self.real = List[Float64](length=_WINDOW, fill=0.0)
        self.imaginary = List[Float64](length=_WINDOW, fill=0.0)

    def read(mut self, ring: _Ring, gain: Float64 = 1.0):
        """Copy `ring`, oldest sample first, each sample times `gain`. The
        caller holds the lock the ring's writer runs under."""
        for i in range(_WINDOW):
            self.samples[i] = gain * Float64(
                ring.samples[(ring.head + i) % _WINDOW]
            )
        self.written = ring.written

    def _kept(mut self, since: Int) -> Float64:
        """The fraction of an old reading kept, moving towards a new one, for
        the samples written since `since`."""
        if since < 0 or self.smoothing == 0.0:
            return 0.0
        var seconds = Float64(self.written - since) / self.sample_rate
        return 0.5 ** (seconds / self.smoothing)

    def level(mut self) -> Float64:
        """The loudness of the latest samples, from `0.0` to `1.0`: their root
        mean square, so a full-scale sine reads about `0.707`."""
        var total = 0.0
        for i in range(_WINDOW - _LEVEL_WINDOW, _WINDOW):
            total += self.samples[i] * self.samples[i]
        var raw = min(sqrt(total / Float64(_LEVEL_WINDOW)), 1.0)
        var kept = self._kept(self.level_written)
        self.level_value = raw + (self.level_value - raw) * kept
        self.level_written = self.written
        return self.level_value

    def spectrum(mut self, count: Int) -> List[Float64]:
        """The strength of the latest samples in `count` bands of frequency,
        low to high, each from `0.0` to `1.0`. The bands are spaced
        logarithmically, as hearing is, from 20 Hz to 20 kHz or half the
        sample rate, so each octave has as many."""
        for i in range(_WINDOW):
            self.real[i] = self.samples[i] * self.window[i]
            self.imaginary[i] = 0.0
        self.fft.transform(self.real, self.imaginary)

        # A full-scale sine's bin, through the Hann window, has a magnitude of
        # a quarter of the window's length: that is 0 dB.
        var scale = 4.0 / Float64(_WINDOW)
        var bin_width = self.sample_rate / Float64(_WINDOW)
        var highest = min(_HIGHEST, self.sample_rate / 2.0)
        var last_bin = _WINDOW // 2 - 1
        var raw = List[Float64](capacity=count)
        for band in range(count):
            var low = _LOWEST * (highest / _LOWEST) ** (
                Float64(band) / Float64(count)
            )
            var high = _LOWEST * (highest / _LOWEST) ** (
                Float64(band + 1) / Float64(count)
            )
            # The strongest bin in the band; a band narrower than a bin takes
            # the bin its middle falls in.
            var first = Int(low / bin_width + 0.5)
            var end = Int(high / bin_width + 0.5)
            if end <= first:
                first = Int(sqrt(low * high) / bin_width + 0.5)
                end = first + 1
            first = min(first, last_bin)
            end = min(max(end, first + 1), last_bin + 1)
            var magnitude = 0.0
            for b in range(first, end):
                var m = sqrt(
                    self.real[b] * self.real[b]
                    + self.imaginary[b] * self.imaginary[b]
                )
                magnitude = max(magnitude, m)
            var decibels = 20.0 * log10(max(magnitude * scale, 1e-12))
            var value = (decibels - _QUIETEST_DB) / (_LOUDEST_DB - _QUIETEST_DB)
            raw.append(min(max(value, 0.0), 1.0))

        for i in range(len(self.spectra)):
            if len(self.spectra[i].values) != count:
                continue
            var kept = self._kept(self.spectra[i].written)
            ref bands = self.spectra[i].values
            for band in range(count):
                bands[band] = raw[band] + (bands[band] - raw[band]) * kept
            self.spectra[i].written = self.written
            return bands.copy()
        self.spectra.append(_Bands(raw.copy(), self.written))
        return raw^


def _level_of(mut analyser: _Analyser) raises -> Float64:
    """`analyser.level()`, worked out in the compiled library, so a program
    compiles none of it."""
    return entry[_Level, "create_analyser_level"]()(address(analyser))


def _spectrum_of(mut analyser: _Analyser, count: Int) raises -> List[Float64]:
    """`analyser.spectrum(count)`, worked out in the compiled library, so a
    program compiles none of the FFT."""
    var bands = Slot(List[Float64]())
    entry[_Spectrum, "create_analyser_spectrum"]()(
        address(analyser), count, bands.address()
    )
    return bands^.take()
