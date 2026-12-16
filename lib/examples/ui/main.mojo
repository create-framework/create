"""A menu made with a `UI` that shows every kind of widget, on four tabs:
Buttons, the four kinds of button; Toggles, a checkbox, a switch and a
choice group; Values, a text field, a slider, a number field and a progress
bar; and Lists, a dropdown and a list in a scroll area. Labels and panels
sit around them. Each page shows its widgets twice: as a menu in its top
half, and as the same menu disabled in its bottom half. Every widget has a
tooltip saying what kind it is, shown while Show tooltips is ticked.

Each page is built in a file of its own (`buttons.mojo`, `toggles.mojo`,
`values.mojo` and `lists.mojo`), as a struct that adds its widgets to the
`UI` and reports what the player did to them. This file builds the panel,
the tabs and a column for each page, shows the selected tab's page, and
shows what the pages report in a line at the foot.

A menu changes only when the player does something, so it runs frames only
then (`FrameMode.ON_DEMAND`): while nothing happens, it uses no CPU.

Click the enabled widgets, or Tab through them and use Enter, Space and the
arrows; a gamepad's d-pad and A button work too. Left and right switch the
tabs.
Up and down move the choice group's choice, step the number field, and move
through the dropdown's list once Enter opens it; Escape closes it. Rest the
pointer on a widget with a tooltip, or give it focus from the keyboard, to
see it. Turn the mouse wheel over the levels, or drag their scroll bar, to
see the rest.
"""

from create import *
from buttons import ButtonsPage
from toggles import TogglesPage
from values import ValuesPage
from lists import ListsPage
from hint import hint, hint_labels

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
    var title: WidgetHandle[Label]
    var tabs: WidgetHandle[Tabs]
    var pages: List[WidgetHandle[Column]]
    var buttons: ButtonsPage
    var toggles: TogglesPage
    var values: ValuesPage
    var lists: ListsPage
    var message: WidgetHandle[Label]
    var hints_shown: Bool

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        app.time.set_frame_mode(FrameMode.ON_DEMAND)
        self.ui = UI()
        self.panel = self.ui.add(Panel(PANEL, style=RAISED))
        self.title = self.ui.add(
            Label("Widgets", alignment=Align.CENTER, style=Style(font_size=22)),
            self.panel,
        )

        self.tabs = self.ui.add(
            Tabs(["Buttons", "Toggles", "Values", "Lists"]), self.panel
        )

        # A column for each tab, all in the same place: only the selected one
        # shows.
        self.pages = List[WidgetHandle[Column]]()
        for i in range(4):
            self.pages.append(self.ui.add(Column(), self.panel))
            self.ui.set_visible(self.pages[i], i == 0)

        self.buttons = ButtonsPage(self.ui, self.pages[0])
        self.toggles = TogglesPage(self.ui, self.pages[1])
        self.values = ValuesPage(self.ui, self.pages[2])
        self.lists = ListsPage(self.ui, self.pages[3])

        # What the pages report, at the foot of the panel whatever the page.
        _ = self.ui.add(Space(), self.panel, grow=1)
        self.message = self.ui.add(
            Label("", style=Style(text_color=ColorRole.ON_SURFACE_VARIANT)),
            self.panel,
        )

        # Every field is set, so `self` can be used: show the tooltips.
        self.hints_shown = True
        self.hints(True)

    def hints(mut self, shown: Bool):
        """Give every widget its tooltip while `shown`, and none otherwise."""
        hint(
            self.ui,
            self.panel,
            "Panel: a surface for other widgets to sit on",
            shown,
        )
        hint(self.ui, self.tabs, "Tabs: pick the page that shows", shown)
        self.buttons.hints(self.ui, shown)
        self.toggles.hints(self.ui, shown)
        self.values.hints(self.ui, shown)
        self.lists.hints(self.ui, shown)
        hint_labels(self.ui, [self.title, self.message], shown, "")
        self.hints_shown = shown

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        # The dark theme switch picks the colours of the canvas, which the
        # menu and everything styled with a `ColorRole` follow.
        var dark = self.toggles.dark_theme(self.ui)
        canvas.set_color_scheme(
            ColorScheme.dark() if dark else ColorScheme.light()
        )
        canvas.background(canvas.color_scheme().background)

        self.ui.update(app, canvas)
        canvas.draw(self.ui)

        # Show the selected tab's page. The menu is already drawn, so ask for
        # another frame to show it at once.
        if self.ui[self.tabs].just_changed():
            var selected = self.ui[self.tabs].selected
            for i in range(len(self.pages)):
                self.ui.set_visible(self.pages[i], i == selected)
            app.time.request_frame()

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
                app.time.request_frame()

        # The Show tooltips checkbox shows or takes away every tooltip.
        var shown = self.toggles.hints_shown(self.ui)
        if shown != self.hints_shown:
            self.hints(shown)
            app.time.request_frame()

        if self.buttons.quit(self.ui):
            app.window.close()


def main() raises:
    run[Menu]("UI", width=960, height=720)
