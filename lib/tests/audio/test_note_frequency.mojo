from std.math import isnan, nan
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_raises,
    assert_true,
)

from create.audio import note_frequency


def test_a_number_counts_semitones_from_a4() raises:
    assert_equal(note_frequency(69), 440.0)
    assert_equal(note_frequency(81), 880.0)
    assert_equal(note_frequency(57), 220.0)
    assert_almost_equal(note_frequency(60), 261.6256, atol=1e-4)
    assert_almost_equal(note_frequency(69.5), 452.8930, atol=1e-4)
    assert_true(isnan(note_frequency(nan[DType.float64]())))


def test_a_name_gives_its_note() raises:
    assert_equal(note_frequency("A4"), 440.0)
    assert_equal(note_frequency("a4"), 440.0)
    assert_equal(note_frequency("C4"), note_frequency(60))
    assert_equal(note_frequency("B3"), note_frequency(59))
    assert_equal(note_frequency("F#3"), note_frequency(54))
    assert_equal(note_frequency("Gb3"), note_frequency(54))
    assert_equal(note_frequency("bb4"), note_frequency(70))
    assert_equal(note_frequency("Cb4"), note_frequency(59))
    assert_equal(note_frequency("C-1"), note_frequency(0))
    assert_equal(note_frequency("G9"), note_frequency(127))


def test_a_name_that_is_no_note_raises() raises:
    var names: List[String] = [
        "",
        "C",
        "4",
        "H4",
        "C10",
        "C-2",
        "C##4",
        "C4 ",
        "C#",
        "C-",
        "é4",
    ]
    for name in names:
        with assert_raises(
            contains=String(
                (
                    "note_frequency: name must be a note and its octave, such"
                    ' as "C4" or "F#3", got "'
                ),
                name,
                '"',
            )
        ):
            _ = note_frequency(name)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
