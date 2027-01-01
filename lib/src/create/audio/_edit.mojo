"""Combining two sounds' samples, for `Sound.join` and `Sound.mix`.

Two sounds are brought to one format first: as many channels as the one with
more, and the higher of the two sample rates, so neither loses anything.
"""

from std.math import ceil, cos, sin

from create.math import PI
from .sound import Sound

comptime _REACH = 16
"""How many samples on either side of a new one it is worked out from."""


def _joined(first: Sound, second: Sound) -> Sound:
    """`first`, then `second`."""
    var channels = max(first._channels, second._channels)
    var rate = max(first._sample_rate, second._sample_rate)
    var samples = _converted(first, channels, rate)
    samples.extend(_converted(second, channels, rate))
    return Sound(_samples=samples^, _channels=channels, _sample_rate=rate)


def _mixed(sound: Sound, other: Sound, at: Float64, volume: Float64) -> Sound:
    """`sound` with `other` added to it, times `volume`, from `at` seconds
    in. The sum is clipped to what a sample can hold."""
    var channels = max(sound._channels, other._channels)
    var rate = max(sound._sample_rate, other._sample_rate)
    var samples = _converted(sound, channels, rate)
    var added = _converted(other, channels, rate)
    var first = Int(round(at * Float64(rate))) * channels
    if len(added) > 0 and len(samples) < first + len(added):
        samples.resize(first + len(added), 0)
    for i in range(len(added)):
        samples[first + i] = _clipped(
            Float64(samples[first + i]) + Float64(added[i]) * volume
        )
    return Sound(_samples=samples^, _channels=channels, _sample_rate=rate)


def _clipped(sample: Float64) -> Int16:
    return Int16(min(max(round(sample), -32768.0), 32767.0))


def _converted(sound: Sound, channels: Int, rate: Int) -> List[Int16]:
    """`sound`'s samples with `channels` channels at `rate` samples a second,
    each at least its own. A mono sound plays from every channel; one with
    more is silent in those it lacks."""
    ref source = sound._samples[]
    var own = sound._channels
    var frames = sound.frame_count()
    if own == channels and sound._sample_rate == rate:
        return source.copy()
    var spread = List[Int16](length=frames * channels, fill=0)
    for frame in range(frames):
        for channel in range(channels):
            if own == 1:
                spread[frame * channels + channel] = source[frame]
            elif channel < own:
                spread[frame * channels + channel] = source[
                    frame * own + channel
                ]
    if sound._sample_rate == rate:
        return spread^
    return _raised(spread, channels, sound._sample_rate, rate)


def _raised(
    samples: List[Int16], channels: Int, old: Int, new: Int
) -> List[Int16]:
    """`samples`, taken `old` times a second, as they would be taken `new`
    times a second, which is more. Each new sample is a sum of the old ones
    around it, weighted by a sinc under a Hann window, which passes every
    pitch the old rate held and adds next to none of its own."""
    var frames = len(samples) // channels
    var count = Int(ceil(Float64(frames) * Float64(new) / Float64(old)))
    var out = List[Int16](capacity=count * channels)
    var weights = List[Float64](length=2 * _REACH, fill=0.0)
    for i in range(count):
        # In whole numbers, so a long sound keeps its time.
        var whole = i * old // new
        var part = Float64(i * old % new) / Float64(new)
        var total = 0.0
        for w in range(2 * _REACH):
            # How far the old sample is from the new one, in old samples.
            var away = Float64(w - _REACH + 1) - part
            var weight = 1.0
            if away != 0.0:
                weight = sin(PI * away) / (PI * away)
            weight *= 0.5 + 0.5 * cos(PI * away / Float64(_REACH))
            weights[w] = weight
            total += weight
        for channel in range(channels):
            var sum = 0.0
            for w in range(2 * _REACH):
                var frame = whole + w - _REACH + 1
                if 0 <= frame < frames:
                    sum += weights[w] * Float64(
                        samples[frame * channels + channel]
                    )
            out.append(_clipped(sum / total))
    return out^
