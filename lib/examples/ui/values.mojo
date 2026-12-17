"""The Values page: a text field, a slider, a number field, and a progress
bar, and the same four disabled."""

from create import *
from halves import halves, state
from hint import hint, hint_labels
from line import line


struct Values(Movable):
    """Values the player types or drags: a name, a volume on a slider, and
    the voices' volume as a number, and a progress bar for a value the
    program sets."""

    var name: WidgetHandle[TextField]
    var volume: WidgetHandle[Slider]
    var voices: WidgetHandle[NumberField]
    var level: WidgetHandle[ProgressBar]
    var labels: List[WidgetHandle[Label]]

    def __init__(out self, mut ui: UI, column: WidgetHandle[Column]):
        self.labels = []
        self.name = ui.add(
            TextField(placeholder="Your name", max_length=16),
            line(ui, column, "Name", self.labels),
            width=0,
            grow=3,
        )
        self.volume = ui.add(
            Slider(0.6, 0, 1, step=0.1),
            line(ui, column, "Volume", self.labels),
            width=0,
            grow=3,
        )
        self.voices = ui.add(
            NumberField(80, 0, 100, step=5),
            line(ui, column, "Voices", self.labels),
            width=0,
            grow=3,
        )
        self.level = ui.add(
            ProgressBar(0.6),
            line(ui, column, "Shown", self.labels),
            width=0,
            grow=3,
        )

    def hints(self, mut ui: UI, shown: Bool, enabled: Bool):
        """Give each widget its tooltip while `shown`; `enabled` is false
        for the disabled half."""
        var end = state(enabled)
        hint(
            ui,
            self.name,
            "Text field: type text, and Enter submits it" + end,
            shown,
        )
        hint(
            ui,
            self.volume,
            "Slider: drag it, or step it with arrows" + end,
            shown,
        )
        hint(
            ui,
            self.voices,
            "Number field: type, or step with its buttons and arrows" + end,
            shown,
        )
        hint(
            ui,
            self.level,
            "Progress bar: a value the program sets" + end,
            shown,
        )
        hint_labels(ui, self.labels, shown, end)


struct ValuesPage(Movable):
    """The values, and beneath them the same values disabled. The progress
    bar follows the slider, to show a value the program sets."""

    var top: Values
    var bottom: Values
    var heading: WidgetHandle[Label]

    def __init__(out self, mut ui: UI, page: WidgetHandle[Column]):
        var columns = halves(ui, page)
        self.top = Values(ui, columns[0])
        self.bottom = Values(ui, columns[1])
        self.heading = columns[2]

    def hints(self, mut ui: UI, shown: Bool):
        """Give each widget its tooltip while `shown`."""
        self.top.hints(ui, shown, True)
        self.bottom.hints(ui, shown, False)
        hint_labels(ui, [self.heading], shown, "")

    def update(self, mut ui: UI) -> Optional[String]:
        """What the player did on this page this frame, to show them; the
        progress bar is set to the volume."""
        ui[self.top.level].value = ui[self.top.volume].value

        if ui[self.top.volume].just_changed():
            var percent = Int(round(ui[self.top.volume].value * 100))
            return "Volume at " + String(percent) + "%"
        if ui[self.top.name].just_submitted():
            return "Hello, " + ui[self.top.name].text()
        if ui[self.top.voices].just_changed():
            return "Voices at " + String(Int(ui[self.top.voices].value)) + "%"
        return None
