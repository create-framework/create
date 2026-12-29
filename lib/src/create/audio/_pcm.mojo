"""Decoded samples as a `Sound` keeps them: 16-bit integers."""


def _append_pcm(mut samples: List[Int16], decoded: List[Float32], count: Int):
    """Append the first `count` of `decoded`, from `-1.0` to `1.0`, to
    `samples` as 16-bit integers, clipped to their range: OGG and MP3 give back
    peaks a little louder than the sound they were made from, which would wrap
    round to the other end. The scale is the one decoders divide a 16-bit
    sample by, so a lossless file's are kept exactly."""
    for i in range(count):
        var scaled = round(decoded[i] * 32768.0)
        samples.append(Int16(min(max(scaled, -32768.0), 32767.0)))
