"""The calls in `ui` that stop the program, one case each, run by
test_ui_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *

comptime _RECT = Rectangle((0, 0), 160, 40)


def _dropped_ui_handle() -> WidgetHandle[Slider]:
    """A handle to a slider whose `UI` is gone."""
    var ui = UI()
    return ui.add(Slider(0.5, 0, 1))


def main() raises:
    var which = String(argv()[1])
    var ui = UI()
    var column = ui.add(Column())
    if which == "negative-grow":
        _ = ui.add(Button("OK"), column, grow=-1)
    elif which == "corner-radius":
        ui.set_corner_radius(-1)
    elif which == "nan-spacing":
        ui.set_spacing(Float64(0.0) / 0.0)
    elif which == "control-height":
        ui.set_control_height(0)
    elif which == "focus-ring":
        ui.set_focus_ring(FocusRing(2, Float64(0.0) / 0.0, None))
    elif which == "state-layers":
        var layers = StateLayers()
        layers.pressed = Float64(0.0) / 0.0
        ui.set_state_layers(layers)
    elif which == "tabs-without-page":
        var tabs = ui.add(Tabs(["General"]), column)
        _ = ui.add(Column(), tabs)
    elif which == "page-outside-tabs":
        _ = ui.add(Column(), column, page=0)
    elif which == "negative-page":
        var tabs = ui.add(Tabs(["General"]), column)
        _ = ui.add(Column(), tabs, page=-1)
    elif which == "nan-width":
        _ = ui.add(Button("OK"), column, width=Float64(0.0) / 0.0)
    elif which == "removed-handle":
        var button = ui.add(Button("OK"), column)
        ui.remove(button)
        ui.remove(button)
    elif which == "dropped-ui-handle":
        # Each `UI` dropped leaves its memory to the next, which must not
        # take the first one's handles for its own.
        var stale = _dropped_ui_handle()
        for _ in range(50):
            var other = UI()
            _ = other.add(Button("OK"))
            _ = other[stale].value
    elif which == "zero-slider-step":
        var slider = Slider(0.5, 0, 1, _RECT, step=0)
        var app = App()
        var canvas = Canvas(200, 100)
        slider.update(app, canvas)
    elif which == "negative-tree-slider-step":
        var slider = ui.add(Slider(0.5, 0, 1), column)
        ui[slider].step = -2
        var app = App()
        var canvas = Canvas(200, 100)
        ui.update(app, canvas)
    elif which == "nan-slider-step":
        var slider = Slider(0.5, 0, 1, _RECT, step=Float64(0.0) / 0.0)
        var app = App()
        var canvas = Canvas(200, 100)
        slider.update(app, canvas)
    elif which == "infinite-slider-range":
        var slider = Slider(0.5, 0, Float64(1.0) / 0.0, _RECT)
        var app = App()
        var canvas = Canvas(200, 100)
        slider.update(app, canvas)
    elif which == "zero-number-step":
        var number = NumberField(1, 0, 9, _RECT, step=0)
        var app = App()
        var canvas = Canvas(200, 100)
        number.update(app, canvas)
    elif which == "nan-number-range":
        var number = NumberField(1, 0, Float64(0.0) / 0.0, _RECT)
        var app = App()
        var canvas = Canvas(200, 100)
        number.update(app, canvas)
    elif which == "small-number-step":
        var number = ui.add(NumberField(1, 0, 9), column)
        ui[number].step = 0.05
        ui[number].decimals = 1
        var app = App()
        var canvas = Canvas(200, 100)
        ui.update(app, canvas)
    elif which == "grow-by-hand":
        _ = ui.add(Button("OK", _RECT), column, grow=1)
    elif which == "align-by-hand":
        _ = ui.add(Button("OK", _RECT), column, align=Align.LEFT)
    elif which.startswith("no-rect-"):
        # One for each way the library reads a widget's rect.
        var app = App()
        var canvas = Canvas(200, 100)
        if which == "no-rect-button":
            var button = Button("OK")
            button.update(app, canvas)
        elif which == "no-rect-panel":
            var panel = Panel()
            panel.update(app, canvas)
        elif which == "no-rect-dropdown":
            var dropdown = Dropdown(["A", "B"])
            dropdown.update(app, canvas)
        elif which == "no-rect-number":
            var number = NumberField(1, 0, 9)
            number.update(app, canvas)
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
    elif which.startswith("stale-"):
        # Every method that takes a handle stops on one whose widget is gone.
        var button = ui.add(Button("OK"), column)
        ui.remove(button)
        if which == "stale-getitem":
            _ = ui[button].copy()
        elif which == "stale-get":
            _ = ui.get(button)
        elif which == "stale-visible":
            _ = ui.is_visible(button)
        elif which == "stale-set-visible":
            ui.set_visible(button, False)
        elif which == "stale-enabled":
            _ = ui.is_enabled(button)
        elif which == "stale-set-enabled":
            ui.set_enabled(button, False)
        elif which == "stale-show":
            ui.show(button)
        elif which == "stale-hide":
            ui.hide(button)
        elif which == "stale-enable":
            ui.enable(button)
        elif which == "stale-disable":
            ui.disable(button)
        elif which == "stale-tooltip":
            _ = ui.tooltip(button)
        elif which == "stale-set-tooltip":
            ui.set_tooltip(button, String("Gone"))
        elif which == "stale-scroll-to":
            ui.scroll_to(button)
        elif which == "stale-focus":
            ui.focus(button)
        elif which == "stale-has-focus":
            _ = ui.is_focused(button)
    elif which == "fine":
        _ = ui.add(Button("OK"), column, grow=1)
