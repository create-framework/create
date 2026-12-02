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
    elif which == "zero-slider-step":
        var slider = Slider(0.5, 0, 1, step=0)
        var context = Context()
        var canvas = Canvas(200, 100)
        slider.update(context, canvas)
    elif which == "negative-tree-slider-step":
        var slider = ui.add(Slider(0.5, 0, 1), column)
        ui[slider].step = -2
        var context = Context()
        var canvas = Canvas(200, 100)
        ui.update(context, canvas)
    elif which == "nan-slider-step":
        var slider = Slider(0.5, 0, 1, step=Float64(0.0) / 0.0)
        var context = Context()
        var canvas = Canvas(200, 100)
        slider.update(context, canvas)
    elif which == "empty-place":
        var button = ui.add(Button("OK"), column)
        ui.place(button, Rectangle((0, 0), 0, 30))
    elif which == "removed-place":
        var button = ui.add(Button("OK"), column)
        ui.remove(button)
        ui.place(button, Rectangle((0, 0), 80, 30))
    elif which == "space-place":
        var space = ui.add(Space(), column)
        ui.place(space, Rectangle((0, 0), 80, 30))
    elif which == "fine":
        _ = ui.add(Button("OK"), column, grow=1)
