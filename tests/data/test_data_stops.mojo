"""Table separator checks that stop at the program's call."""

from std.testing import TestSuite

from _stops import assert_stops


def test_table_separator() raises:
    assert_stops(
        "stops_data.mojo",
        "parse",
        'Table.parse: separator must be a single-byte character, got "::"',
    )
    assert_stops(
        "stops_data.mojo",
        "load",
        'Table.load: separator must be a single-byte character, got ""',
    )
    assert_stops(
        "stops_data.mojo",
        "save",
        'Table.save: separator must be a single-byte character, got "::"',
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
