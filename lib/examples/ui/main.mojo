"""A menu made with a `UI` that shows every kind of widget, on four tabs:
Buttons, the four kinds of button; Toggles, a checkbox, a switch, and a
choice group; Values, a text field, a slider, a number field, and a progress
bar; and Lists, a dropdown and a list in a scroll area. Labels and panels
sit around them. Each page shows its widgets twice: as a menu in its top
half, and as the same menu disabled in its bottom half. Every widget has a
tooltip saying what kind it is, shown while Show tooltips is ticked.

Each page is built in a file of its own (`buttons.mojo`, `toggles.mojo`,
`values.mojo`, and `lists.mojo`), as a struct that adds its widgets to the
`UI` and reports what the player did to them. This file builds the panel,
the tabs, and a column for each tab's page, which the tabs show while it is
selected, and shows what the pages report in a line at the foot.

A menu changes only when the player does something, so it runs frames only
then (`FrameMode.ON_DEMAND`): while nothing happens, it uses no CPU.

Click the enabled widgets, or Tab through them and use Enter, Space, and the
arrows; a gamepad's d-pad and A button work too. Left and right switch the
tabs.
Up and down move the choice group's choice, step the number field, and move
through the dropdown's list once Enter opens it; Escape closes it. On a
gamepad, left and right change the choice group and the number field, and up
and down move past them. Rest the pointer on a widget with a tooltip, or give it focus from the keyboard, to
see it. Turn the mouse wheel over the levels, or drag their scroll bar, to
see the rest.
"""

from create import *
from buttons import ButtonsPage
from toggles import TogglesPage
from values import ValuesPage
from lists import ListsPage
from halves import LABEL

# The menu's panel, tall enough for its tallest page, both halves of it.
comptime PANEL = Rectangle((0, 0), 500, 640)

# A raised surface with a soft shadow, lifting the panel off the background.
comptime RAISED = Style(
    fill=ColorRole.SURFACE_RAISED,
    shadow=Color(0, 0, 0, 60),
    shadow_offset=Vector(0, -3),
    shadow_blur=12,
)


struct Menu(Program):
    var ui: UI
    var panel: WidgetHandle[Panel]
    var buttons: ButtonsPage
    var toggles: TogglesPage
    var values: ValuesPage
    var lists: ListsPage
    var message: WidgetHandle[Label]

    def __init__(out self, mut app: App, mut canvas: Canvas):
        app.time.set_frame_mode(FrameMode.ON_DEMAND)
        self.ui = UI()
        self.panel = self.ui.add(Panel(PANEL, style=RAISED))
        self.ui.set_tooltip(
            self.panel, "Panel: a surface for other widgets to sit on"
        )
        var title = self.ui.add(
            Label(
                "Widgets", alignment=TextAlign.CENTER, style=Style(font_size=22)
            ),
            self.panel,
        )
        self.ui.set_tooltip(title, LABEL)

        var tabs = self.ui.add(
            Tabs(["Buttons", "Toggles", "Values", "Lists"]), self.panel
        )
        self.ui.set_tooltip(tabs, "Tabs: pick the page that shows")

        # A column for each tab, its page: the tabs show the selected one
        # beneath them.
        var pages = List[WidgetHandle[Column]]()
        for i in range(4):
            pages.append(self.ui.add(Column(), tabs, page=i))

        self.buttons = ButtonsPage(self.ui, pages[0])
        # The dark theme switch starts as the run's scheme is, which
        # `--dark` or `--light` picks.
        var dark = canvas.color_scheme().background.luminance() < 0.18
        self.toggles = TogglesPage(self.ui, pages[1], dark)
        self.values = ValuesPage(self.ui, pages[2])
        self.lists = ListsPage(self.ui, pages[3])

        # What the pages report, at the foot of the panel whatever the page.
        _ = self.ui.add(Space(), self.panel, grow=1)
        self.message = self.ui.add(
            Label("", style=Style(text_color=ColorRole.ON_SURFACE_VARIANT)),
            self.panel,
        )
        self.ui.set_tooltip(self.message, LABEL)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        # The dark theme switch picks the colours of the canvas, which the
        # background, the menu, and everything styled with a `ColorRole`
        # follow.
        var dark = self.toggles.dark_theme(self.ui)
        canvas.set_color_scheme(
            ColorScheme.dark() if dark else ColorScheme.light()
        )

        self.ui.update(app, canvas)
        canvas.draw(self.ui)

        # Each page reports what the player did to it, if anything.
        var reports = [
            self.buttons.update(self.ui),
            self.toggles.update(self.ui),
            self.values.update(self.ui),
            self.lists.update(self.ui),
        ]
        for report in reports:
            if report:
                self.ui[self.message].text = report.value()

        # The Show tooltips checkbox switches every tooltip on or off.
        self.ui.set_tooltips_enabled(self.toggles.tooltips_shown(self.ui))

        if self.buttons.quit(self.ui):
            app.window.close()


def main() raises:
    run[Menu]("UI", width=960, height=720)
