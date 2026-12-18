"""The Toggles page: a checkbox, a switch, and a choice group, and the same
three disabled."""

from create import *
from halves import LABEL, halves, state


struct Toggles(Movable):
    """One of a few settings, as a choice group, and beside it settings that
    are on or off, as a switch and a checkbox."""

    var tooltips: WidgetHandle[Checkbox]
    var dark: WidgetHandle[Switch]
    var difficulty: WidgetHandle[ChoiceGroup]

    def __init__(
        out self, mut ui: UI, column: WidgetHandle[Column], dark: Bool
    ):
        var end = state(ui, column)
        # The choice on the left, and the toggles beside it on the right.
        var row = ui.add(Row(), column)
        var left = ui.add(Column(), row, width=0, grow=1)
        var right = ui.add(Column(), row, width=0, grow=1)

        # A choice group, for one of a few options shown together, beneath
        # the name of what it chooses.
        ui.set_tooltip(ui.add(Label("Difficulty"), left), LABEL + end)
        self.difficulty = ui.add(
            ChoiceGroup(["Easy", "Normal", "Hard"], selected=1), left
        )
        ui.set_tooltip(
            self.difficulty,
            "Choice group: one of a few options, by a click or arrows" + end,
        )

        # Settings beneath their name, lined up with the choice group's.
        ui.set_tooltip(ui.add(Label("Settings"), right), LABEL + end)

        # A switch, for a setting that applies the moment it is turned.
        self.dark = ui.add(Switch("Dark theme", on=dark), right)
        ui.set_tooltip(
            self.dark, "Switch: on or off, by a click, Space or Enter" + end
        )

        # A checkbox, for a choice made before something else happens.
        self.tooltips = ui.add(Checkbox("Show tooltips", checked=True), right)
        ui.set_tooltip(
            self.tooltips,
            "Checkbox: ticked or not, by a click, Space or Enter" + end,
        )


struct TogglesPage(Movable):
    """The toggles, and beneath them the same toggles disabled. The Show
    tooltips checkbox shows every tooltip in the menu, and the dark theme
    switch changes the menu's colours."""

    var top: Toggles
    var bottom: Toggles

    def __init__(out self, mut ui: UI, page: WidgetHandle[Column], dark: Bool):
        """The page, its dark theme switch on if `dark`."""
        var columns = halves(ui, page)
        self.top = Toggles(ui, columns[0], dark)
        self.bottom = Toggles(ui, columns[1], dark)

    def update(self, ui: UI) -> Optional[String]:
        """What the player did on this page this frame, to show them."""
        if ui[self.top.tooltips].just_changed():
            return "Tooltips " + ("on" if self.tooltips_shown(ui) else "off")
        if ui[self.top.difficulty].just_changed():
            return "Difficulty: " + ui[self.top.difficulty].selected_text()
        return None

    def tooltips_shown(self, ui: UI) -> Bool:
        """Whether the Show tooltips checkbox is ticked."""
        return ui[self.top.tooltips].checked

    def dark_theme(self, ui: UI) -> Bool:
        """Whether the dark theme switch is on."""
        return ui[self.top.dark].on
