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
    elif which == "repeated-column":
        _ = Table(["a", "b", "a"])
    elif which == "table-format":
        _ = Table(["a"]).format(separator="")
    elif which == "json-format":
        _ = JSON.object().format(indent=-1)
    elif which == "xml-format":
        _ = XML("a").format(indent=-2)
    elif which == "xml-indent":
        XML("a").save("unused.xml", indent=-1)
    elif which == "xml-name":
        _ = XML("1st")
    elif which == "xml-append":
        _ = XML("a").append("two words")
    elif which == "xml-set":
        XML("a").set("x=", 1)
    elif which == "xml-attributes":
        _ = XML("a", {"x": 1, "y=": 2})
    elif which == "xml-append-attributes":
        _ = XML("a").append("b", {"two words": 1})
    elif which == "xml-remove":
        var a = XML("a")
        a.remove(XML("b"))
