"""Data calls that stop at the program's call."""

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


def test_a_repeated_column_stops() raises:
    assert_stops(
        "stops_data.mojo",
        "repeated-column",
        'Table: columns must not repeat a name, got "a" twice',
    )


def test_negative_json_indent_stops() raises:
    assert_stops(
        "stops_data.mojo",
        "indent",
        "JSON.save: indent must be 0 or more, got -1",
    )


def test_format_stops() raises:
    assert_stops(
        "stops_data.mojo",
        "table-format",
        'Table.format: separator must be a single-byte character, got ""',
    )
    assert_stops(
        "stops_data.mojo",
        "json-format",
        "JSON.format: indent must be 0 or more, got -1",
    )
    assert_stops(
        "stops_data.mojo",
        "xml-format",
        "XML.format: indent must be 0 or more, got -2",
    )


def test_xml_stops() raises:
    assert_stops(
        "stops_data.mojo",
        "xml-indent",
        "XML.save: indent must be 0 or more, got -1",
    )
    assert_stops(
        "stops_data.mojo",
        "xml-name",
        'XML: name must be an XML name, got "1st"',
    )
    assert_stops(
        "stops_data.mojo",
        "xml-append",
        'XML.append: name must be an XML name, got "two words"',
    )
    assert_stops(
        "stops_data.mojo",
        "xml-set",
        'XML.set: name must be an XML name, got "x="',
    )
    assert_stops(
        "stops_data.mojo",
        "xml-attributes",
        'XML: name must be an XML name, got "y="',
    )
    assert_stops(
        "stops_data.mojo",
        "xml-append-attributes",
        'XML.append: name must be an XML name, got "two words"',
    )
    assert_stops(
        "stops_data.mojo",
        "xml-remove",
        "XML.remove: element must be a child of this one, got <b>",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
