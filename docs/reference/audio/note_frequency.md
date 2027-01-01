# note_frequency

```mojo
def note_frequency(number: Number) -> Float64
```

The frequency, in hertz, of the note with a MIDI `number`, which counts semitones.

60 is middle C, 69 the A above it, at 440 Hz, and each step of 12 an
octave. So a tune can be written as steps from a note:

```mojo
var major: List[Int] = [0, 2, 4, 5, 7, 9, 11, 12]
var third = Oscillator.sine(note_frequency(60 + major[2]))
```

A `number` between two whole ones is a pitch between their notes, and NaN
gives NaN.

```mojo
def note_frequency(name: String) raises -> Float64
```

The frequency, in hertz, of the note called `name`: a letter from A to G, `#` for a sharp or `b` for a flat if it has one, and its octave, from -1 to 9. `"C4"` is middle C, `"A4"` the A above it, at 440 Hz, and `"F#3"` and `"Gb3"` are the same note. An octave starts at its C, and the letter can be in either case.

Raises, giving the name, if it isn't a note's.
