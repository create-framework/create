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


@fieldwise_init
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

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Menu:
        context.time.set_frame_mode(FrameMode.ON_DEMAND)
        var ui = UI()
        var panel = ui.add(Panel(PANEL, style=RAISED))
        var title = ui.add(
            Label("Widgets", alignment=Align.CENTER, style=Style(font_size=22)),
            panel,
        )

        var tabs = ui.add(
            Tabs(["Buttons", "Toggles", "Values", "Lists"]), panel
        )

        # A column for each tab, all in the same place: only the selected one
        # shows.
        var pages = List[WidgetHandle[Column]]()
        for i in range(4):
            pages.append(ui.add(Column(), panel))
            ui.set_visible(pages[i], i == 0)

        var buttons = ButtonsPage(ui, pages[0])
        var toggles = TogglesPage(ui, pages[1])
        var values = ValuesPage(ui, pages[2])
        var lists = ListsPage(ui, pages[3])

        # What the pages report, at the foot of the panel whatever the page.
        _ = ui.add(Space(), panel, grow=1)
        var message = ui.add(
            Label("", style=Style(text_color=ColorRole.ON_SURFACE_VARIANT)),
            panel,
        )

        var menu = Menu(
            ui^,
            panel,
            title,
            tabs,
            pages^,
            buttons^,
            toggles^,
            values^,
            lists^,
            message,
            True,
        )
        menu.hints(True)
        return menu^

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

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        # The dark theme switch picks the colours of the canvas, which the
        # menu and everything styled with a `ColorRole` follow.
        var dark = self.toggles.dark_theme(self.ui)
        canvas.set_color_scheme(
            ColorScheme.dark() if dark else ColorScheme.light()
        )
        canvas.background(canvas.color_scheme().background)

        self.ui.update(context, canvas)
        canvas.draw(self.ui)

        # Show the selected tab's page. The menu is already drawn, so ask for
        # another frame to show it at once.
        if self.ui[self.tabs].just_changed():
            var selected = self.ui[self.tabs].selected
            for i in range(len(self.pages)):
                self.ui.set_visible(self.pages[i], i == selected)
            context.time.request_frame()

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
                context.time.request_frame()

        # The Show tooltips checkbox shows or takes away every tooltip.
        var shown = self.toggles.hints_shown(self.ui)
        if shown != self.hints_shown:
            self.hints(shown)
            context.time.request_frame()

        if self.buttons.quit(self.ui):
            context.window.close()


def main() raises:
    run[Menu]("UI", width=960, height=720)
