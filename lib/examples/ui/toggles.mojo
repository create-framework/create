"""The Toggles page: a checkbox, a switch, and a choice group, and the same
three disabled."""

from create import *
from halves import halves, state
from hint import hint, hint_labels


struct Toggles(Movable):
    """One of a few settings, as a choice group, and beside it settings that
    are on or off, as a switch and a checkbox."""

    var hints_box: WidgetHandle[Checkbox]
    var dark: WidgetHandle[Switch]
    var difficulty: WidgetHandle[ChoiceGroup]
    var labels: List[WidgetHandle[Label]]

    def __init__(out self, mut ui: UI, column: WidgetHandle[Column]):
        self.labels = []
        # The choice on the left, and the toggles beside it on the right.
        var row = ui.add(Row(), column)
        var left = ui.add(Column(), row, width=0, grow=1)
        var right = ui.add(Column(), row, width=0, grow=1)

        # A choice group, for one of a few options shown together, beneath
        # the name of what it chooses.
        self.labels.append(ui.add(Label("Difficulty"), left))
        self.difficulty = ui.add(
            ChoiceGroup(["Easy", "Normal", "Hard"], selected=1), left
        )

        # Settings beneath their name, lined up with the choice group's.
        self.labels.append(ui.add(Label("Settings"), right))

        # A switch, for a setting that applies the moment it is turned.
        self.dark = ui.add(Switch("Dark theme", on=True), right)

        # A checkbox, for a choice made before something else happens.
        self.hints_box = ui.add(Checkbox("Show tooltips", checked=True), right)

    def hints(self, mut ui: UI, shown: Bool, enabled: Bool):
        """Give each widget its tooltip while `shown`; `enabled` is false
        for the disabled half."""
        var end = state(enabled)
        hint(
            ui,
            self.hints_box,
            "Checkbox: ticked or not, by a click, Space or Enter" + end,
            shown,
        )
        hint(
            ui,
            self.dark,
            "Switch: on or off, by a click, Space or Enter" + end,
            shown,
        )
        hint(
            ui,
            self.difficulty,
            "Choice group: one of a few options, by a click or arrows" + end,
            shown,
        )
        hint_labels(ui, self.labels, shown, end)


struct TogglesPage(Movable):
    """The toggles, and beneath them the same toggles disabled. The Show
    tooltips checkbox shows every tooltip in the menu, and the dark theme
    switch changes the menu's colours."""

    var top: Toggles
    var bottom: Toggles
    var heading: WidgetHandle[Label]

    def __init__(out self, mut ui: UI, page: WidgetHandle[Column]):
        var columns = halves(ui, page)
        self.top = Toggles(ui, columns[0])
        self.bottom = Toggles(ui, columns[1])
        self.heading = columns[2]

    def hints(self, mut ui: UI, shown: Bool):
        """Give each widget its tooltip while `shown`."""
        self.top.hints(ui, shown, True)
        self.bottom.hints(ui, shown, False)
        hint_labels(ui, [self.heading], shown, "")

    def update(self, ui: UI) -> Optional[String]:
        """What the player did on this page this frame, to show them."""
        if ui[self.top.hints_box].just_changed():
            return "Tooltips " + ("on" if self.hints_shown(ui) else "off")
        if ui[self.top.difficulty].just_changed():
            return "Difficulty: " + ui[self.top.difficulty].selected_text()
        return None

    def hints_shown(self, ui: UI) -> Bool:
        """Whether the Show tooltips checkbox is ticked."""
        return ui[self.top.hints_box].checked

    def dark_theme(self, ui: UI) -> Bool:
        """Whether the dark theme switch is on."""
        return ui[self.top.dark].on
