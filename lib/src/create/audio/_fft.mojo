"""The fast Fourier transform: a list of samples turned into the strength of
each frequency in it."""

from std.math import cos, sin

from create.math import TAU


struct _FFT(Movable):
    """An in-place radix-2 FFT of one size, with its twiddle factors and its
    bit-reversed order worked out once, so `transform` allocates nothing."""

    var size: Int
    var cosines: List[Float64]
    var sines: List[Float64]
    """`cos` and `-sin` of each step round the circle, `TAU * k / size`, for
    `k` below half the size."""
    var reversed: List[Int]
    """Where each index goes in bit-reversed order."""

    def __init__(out self, size: Int):
        """`size` must be a power of 2."""
        debug_assert(
            size > 1 and (size & (size - 1)) == 0,
            "an FFT's size must be a power of 2, got ",
            size,
        )
        self.size = size
        self.cosines = List[Float64](capacity=size // 2)
        self.sines = List[Float64](capacity=size // 2)
        for k in range(size // 2):
            var angle = TAU * Float64(k) / Float64(size)
            self.cosines.append(cos(angle))
            self.sines.append(-sin(angle))
        self.reversed = List[Int](capacity=size)
        var bits = 0
        while (1 << bits) < size:
            bits += 1
        for i in range(size):
            var r = 0
            for b in range(bits):
                if i & (1 << b):
                    r |= 1 << (bits - 1 - b)
            self.reversed.append(r)

    def transform(self, mut real: List[Float64], mut imaginary: List[Float64]):
        """Replace `real` and `imaginary`, each `size` long, with their
        Fourier transform."""
        for i in range(self.size):
            var j = self.reversed[i]
            if j > i:
                var r = real[i]
                real[i] = real[j]
                real[j] = r
                var m = imaginary[i]
                imaginary[i] = imaginary[j]
                imaginary[j] = m
        var length = 2
        while length <= self.size:
            var half = length // 2
            var step = self.size // length
            for start in range(0, self.size, length):
                for j in range(half):
                    var wr = self.cosines[j * step]
                    var wi = self.sines[j * step]
                    var a = start + j
                    var b = a + half
                    var tr = real[b] * wr - imaginary[b] * wi
                    var ti = real[b] * wi + imaginary[b] * wr
                    real[b] = real[a] - tr
                    imaginary[b] = imaginary[a] - ti
                    real[a] += tr
                    imaginary[a] += ti
            length *= 2
