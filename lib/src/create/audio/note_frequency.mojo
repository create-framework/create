"""`note_frequency`: a note's frequency, by its name or its number."""

from std.math import isnan

from create.math import Number

comptime _A4 = 69.0
"""The note number of the A above middle C, which is tuned to 440 Hz."""


def note_frequency(number: Number) -> Float64:
    """The frequency, in hertz, of the note with a MIDI `number`, which
    counts semitones.

    60 is middle C, 69 the A above it, at 440 Hz, and each step of 12 an
    octave. So a tune can be written as steps from a note:

    ```mojo
    var major: List[Int] = [0, 2, 4, 5, 7, 9, 11, 12]
    var third = Oscillator.sine(note_frequency(60 + major[2]))
    ```

    A `number` between two whole ones is a pitch between their notes, and NaN
    gives NaN."""
    var octaves = (Float64(number) - _A4) / 12.0
    if isnan(octaves):
        return octaves  # which `**` would take for a number
    return 440.0 * 2.0**octaves


def note_frequency(name: String) raises -> Float64:
    """The frequency, in hertz, of the note called `name`: a letter from A to
    G, `#` for a sharp or `b` for a flat if it has one, and its octave, from
    -1 to 9. `"C4"` is middle C, `"A4"` the A above it, at 440 Hz, and
    `"F#3"` and `"Gb3"` are the same note. An octave starts at its C, and the
    letter can be in either case.

    Raises, giving the name, if it isn't a note's.
    """
    var bytes = name.as_bytes()
    var at = 0
    var number = 0
    var valid = len(bytes) >= 2
    if valid:
        # Each letter's semitones above its octave's C, from A to G.
        var steps: Array[Int, 7] = [9, 11, 0, 2, 4, 5, 7]
        var letter = Int(bytes[0] | 0x20) - ord("a")
        valid = 0 <= letter < 7
        if valid:
            number = steps[letter]
        at = 1
        if Int(bytes[at]) == ord("#"):
            number += 1
            at += 1
        elif Int(bytes[at]) == ord("b"):
            number -= 1
            at += 1
    if valid:
        var lowest = at + 2 == len(bytes) and Int(bytes[at]) == ord("-")
        if lowest and Int(bytes[at + 1]) == ord("1"):
            return note_frequency(number)
        var octave = Int(bytes[at]) - ord("0") if at + 1 == len(bytes) else -1
        if 0 <= octave <= 9:
            return note_frequency(number + 12 * (octave + 1))
    raise Error(
        (
            "note_frequency: name must be a note and its octave, such as"
            ' "C4" or "F#3", got "'
        ),
        name,
        '"',
    )
