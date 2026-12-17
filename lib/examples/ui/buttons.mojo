"""The Buttons page: the four kinds of button, and the same four disabled."""

from create import *
from halves import halves, state
from hint import hint, hint_labels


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
    var labels: List[WidgetHandle[Label]]

    def __init__(out self, mut ui: UI, column: WidgetHandle[Column]):
        self.labels = [
            ui.add(Label("Four kinds, for actions of four weights"), column)
        ]

        # Four equal slots: each starts from nothing and grows alike.
        self.buttons = []
        var row = ui.add(Row(), column)
        for kind in kinds():
            self.buttons.append(
                ui.add(Button(kind[0], style=kind[1]), row, width=0, grow=1)
            )

    def hints(self, mut ui: UI, shown: Bool, enabled: Bool):
        """Give each button its tooltip while `shown`; `enabled` is false
        for the disabled half."""
        var all = kinds()
        for i in range(len(all)):
            var text = "Button: " + all[i][2]
            if enabled:
                text += ", " + all[i][3]
            hint(ui, self.buttons[i], text + state(enabled), shown)
        hint_labels(ui, self.labels, shown, state(enabled))


struct ButtonsPage(Movable):
    """The buttons, and beneath them the same buttons disabled, reacting to
    nothing."""

    var top: Buttons
    var bottom: Buttons
    var heading: WidgetHandle[Label]

    def __init__(out self, mut ui: UI, page: WidgetHandle[Column]):
        var columns = halves(ui, page)
        self.top = Buttons(ui, columns[0])
        self.bottom = Buttons(ui, columns[1])
        self.heading = columns[2]

    def hints(self, mut ui: UI, shown: Bool):
        """Give each widget its tooltip while `shown`."""
        self.top.hints(ui, shown, True)
        self.bottom.hints(ui, shown, False)
        hint_labels(ui, [self.heading], shown, "")

    def update(self, ui: UI) -> Optional[String]:
        """What the player did on this page this frame, to show them."""
        for button in self.top.buttons:
            if ui[button].just_released():
                return "Pressed " + ui[button].text
        return None

    def quit(self, ui: UI) -> Bool:
        """Whether the Quit button was clicked this frame."""
        return ui[self.top.buttons[3]].just_released()
