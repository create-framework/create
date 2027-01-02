"""Compile benchmark: the `ui` package, used as programs use it.

A `UI` holding every kind of widget in columns, rows, a panel, and a scroll
area, with a theme, a tooltip, and styles, updated and drawn for a few frames
headless; and a lone `Button` updated and drawn by hand. See
lib/scripts/benchmark_compile.py. Calls only need to compile, so the layout makes
no sense.
"""

from create import *


struct Menu(Program):
    var ui: UI
    var button: Button
    var volume: WidgetHandle[Slider]
    var done: WidgetHandle[Button]
    var name: WidgetHandle[TextField]
    var tabs: WidgetHandle[Tabs]
    var general: WidgetHandle[Column]
    var audio: WidgetHandle[Column]

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var ui = UI()
        ui.set_color_scheme(ColorScheme.dark())
        ui.set_corner_radius(6)
        ui.set_spacing(8)
        ui.set_control_height(36)
        var ring = FocusRing()
        ring.thickness = 3
        ui.set_focus_ring(ring)
        ui.set_state_layers(StateLayers())
        ui.disable_cursors()
        ui.set_style(button=Style(font_size=18), panel=Style(corner_radius=12))

        var column = ui.add(Column())
        var card = ui.add(
            Panel(padding=12, gap=6, align=ColumnAlign.LEFT), column
        )
        _ = ui.add(Label("Settings", style=Style(font_size=22)), card)
        _ = ui.add(Picture(Image.solid(16, 16, Color.WHITE)), card)
        var line = ui.add(Row(), card)
        _ = ui.add(Label("Volume"), line, width=80)
        var volume = ui.add(Slider(0.8, 0, 1, step=0.1), line, grow=1)
        _ = ui.add(Space(), card)
        var tabs = ui.add(Tabs(["General", "Audio"]), column)
        var general = ui.add(Column(), column)
        var name = ui.add(TextField(placeholder="Your name"), general)
        _ = ui.add(Checkbox("Fullscreen", checked=True), general)
        _ = ui.add(Switch("Music", on=True), general)
        var difficulty = ui.add(ChoiceGroup(["Easy", "Hard"]), general)
        ui.set_tooltip(difficulty, "How hard the enemies hit")
        var audio = ui.add(Column(), column)
        _ = ui.add(NumberField(3, 0, 10, decimals=1), audio)
        _ = ui.add(Dropdown(["Low", "High"], selected=1), audio)
        _ = ui.add(ProgressBar(0.4), audio)
        ui.hide(audio)
        var window = ui.add(ScrollArea(max_height=120), column)
        for level in ["Forest", "Caves", "Castle"]:
            _ = ui.add(Button(level, style=Button.OUTLINED), window)
        var buttons = ui.add(Row(), column)
        _ = ui.add(Space(), buttons, grow=1)
        var done = ui.add(Button("Done"), buttons, width=100)
        var close = ui.add(Button("x", Rectangle((105, 55), 24, 24)), card)
        ui.place(close, Rectangle((100, 50), 24, 24))
        ui.scroll_to(close)
        ui.focus(name)
        var button = Button(
            "Click me", Rectangle((0, -200), 160, 48), style=Button.TONAL
        )
        self.ui = ui^
        self.button = button^
        self.volume = volume
        self.done = done
        self.name = name
        self.tabs = tabs
        self.general = general
        self.audio = audio

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.ui.update(app, canvas)
        canvas.draw(self.ui)
        if self.ui[self.volume].just_changed():
            print(self.ui[self.volume].value)
        if self.ui[self.tabs].just_changed():
            var selected = self.ui[self.tabs].selected
            self.ui.set_visible(self.general, selected == 0)
            self.ui.set_visible(self.audio, selected == 1)
        if (
            self.ui[self.done].just_clicked()
            or self.ui[self.name].just_submitted()
        ):
            self.ui.disable(self.done)
            self.ui.set_enabled(self.done, True)
            self.ui.clear_focus()
        print(self.ui.get(self.done).rect, self.ui.is_focused(self.name))
        print(
            self.ui.wants_keyboard(app),
            self.ui.wants_mouse(app),
            self.ui.color_scheme().primary,
        )
        print(self.ui[self.name].text(), self.ui.is_visible(self.audio))
        self.button.update(app, canvas)
        canvas.draw(self.button)
        if self.button.just_pressed() or self.button.is_hovered():
            self.ui.remove(self.audio)


def exercise() raises:
    print(run_headless[Menu](480, 360, frames=3).width())


def main() raises:
    exercise()
