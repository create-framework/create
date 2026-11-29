"""The calls in `ui` that stop the program, one case each, run by
test_ui_stops.mojo (see tests/README.md)."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    var ui = UI()
    var column = ui.add(Column())
    if which == "negative-grow":
        _ = ui.add(Button("OK"), column, grow=-1)
    elif which == "removed-handle":
        var button = ui.add(Button("OK"), column)
        ui.remove(button)
        ui.remove(button)
    elif which == "fine":
        _ = ui.add(Button("OK"), column, grow=1)
