"""The Buttons page: the four kinds of button, and the same four disabled."""

from create import *
from halves import LABEL, halves, state


def kinds() -> List[Tuple[String, Style, String, String]]:
    """Each kind of button, from the most prominent to the quietest: its
    text, its style, its name, and what it is for, for its tooltip."""
    return [
        ("Play", Button.FILLED, "filled", "for the main action"),
        ("Load", Button.TONAL, "tonal", "for a second action"),
        ("Credits", Button.OUTLINED, "outlined", "for a lesser action"),
        ("Quit", Button.TEXT, "text", "for the quietest action"),
    ]


struct Buttons(Movable):
    """A button of each kind, from the most prominent to the quietest, in
    four equal slots of a row beneath a label."""

    var buttons: List[WidgetHandle[Button]]

    def __init__(out self, mut ui: UI, column: WidgetHandle[Column]):
        var end = state(ui, column)
        var label = ui.add(
            Label("Four kinds, for actions of four weights"), column
        )
        ui.set_tooltip(label, LABEL + end)

        # Four equal slots: each starts from nothing and grows alike. A
        # disabled button's tooltip leaves out what it is for.
        self.buttons = []
        var row = ui.add(Row(), column)
        for kind in kinds():
            var button = ui.add(
                Button(kind[0], style=kind[1]), row, width=0, grow=1
            )
            var tooltip = "Button: " + kind[2]
            if ui.is_enabled(column):
                tooltip += ", " + kind[3]
            ui.set_tooltip(button, tooltip + end)
            self.buttons.append(button)


struct ButtonsPage(Movable):
    """The buttons, and beneath them the same buttons disabled, reacting to
    nothing."""

    var top: Buttons
    var bottom: Buttons

    def __init__(out self, mut ui: UI, page: WidgetHandle[Column]):
        var columns = halves(ui, page)
        self.top = Buttons(ui, columns[0])
        self.bottom = Buttons(ui, columns[1])

    def update(self, ui: UI) -> Optional[String]:
        """What the player did on this page this frame, to show them."""
        for button in self.top.buttons:
            if ui[button].just_released():
                return "Pressed " + ui[button].text
        return None

    def quit(self, ui: UI) -> Bool:
        """Whether the Quit button was clicked this frame."""
        return ui[self.top.buttons[3]].just_released()
