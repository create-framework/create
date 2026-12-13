"""Calls tested by test_data_stops.mojo."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    if which == "parse":
        _ = Table.parse("a\n", separator="::")
    elif which == "load":
        _ = Table.load("unused.csv", separator="")
    elif which == "save":
        Table(["a"]).save("unused.csv", separator="::")
    elif which == "indent":
        JSON.object().save("unused.json", indent=-1)
