"""The Lists page: a dropdown and a list of levels in a scroll area, and the
same two disabled."""

from create import *
from halves import halves, state
from hint import hint, hint_labels
from line import line

# How much of the list of levels shows at once: three and a half buttons,
# so the one cut in half says there are more.
comptime LEVELS_HEIGHT = 3.5 * 40

# How far inside its surface the list of levels sits.
comptime LEVELS_PADDING = 4


struct Lists(Movable):
    """One of many options, in a dropdown, and a list too long to show
    whole: buttons stacked in a scroll area that shows a few, on a
    surface of its own so it stands out from the panel."""

    var resolution: WidgetHandle[Dropdown]
    var surface: WidgetHandle[Panel]
    var window: WidgetHandle[ScrollArea]
    var levels: List[WidgetHandle[Button]]
    var labels: List[WidgetHandle[Label]]

    def __init__(out self, mut ui: UI, column: WidgetHandle[Column]):
        self.labels = []
        self.resolution = ui.add(
            Dropdown(
                [
                    "1280 × 720",
                    "1600 × 900",
                    "1920 × 1080",
                    "2560 × 1440",
                    "3840 × 2160",
                ],
                selected=2,
            ),
            line(ui, column, "Resolution", self.labels),
            width=0,
            grow=3,
        )

        self.surface = ui.add(
            Panel(
                padding=LEVELS_PADDING,
                style=Style(fill=ColorRole.SURFACE_CONTAINER_HIGHEST),
            ),
            line(ui, column, "Level", self.labels),
            width=0,
            grow=3,
        )
        self.window = ui.add(
            ScrollArea(max_height=LEVELS_HEIGHT, gap=0), self.surface
        )

        # More levels than fit in their scroll area.
        var levels: List[String] = [
            "Forest",
            "Caves",
            "River",
            "Castle",
            "Tower",
            "Sky",
            "Moon",
        ]
        self.levels = []
        for level in levels:
            self.levels.append(
                ui.add(Button(level, style=Button.TEXT), self.window)
            )

    def hints(self, mut ui: UI, shown: Bool, enabled: Bool):
        """Give each widget its tooltip while `shown`; `enabled` is false
        for the disabled half."""
        var end = state(enabled)
        hint(
            ui,
            self.resolution,
            "Dropdown: one of many options, in a list it opens" + end,
            shown,
        )
        hint(
            ui,
            self.surface,
            "Panel: a surface for other widgets to sit on" + end,
            shown,
        )
        hint(
            ui,
            self.window,
            "Scroll area: turn the wheel, or drag its bar" + end,
            shown,
        )
        for level in self.levels:
            hint(
                ui,
                level,
                "Button: text, for the quietest action" + end,
                shown,
            )
        hint_labels(ui, self.labels, shown, end)


struct ListsPage(Movable):
    """The lists, and beneath them the same lists disabled."""

    var top: Lists
    var bottom: Lists
    var heading: WidgetHandle[Label]

    def __init__(out self, mut ui: UI, page: WidgetHandle[Column]):
        var columns = halves(ui, page)
        self.top = Lists(ui, columns[0])
        self.bottom = Lists(ui, columns[1])
        self.heading = columns[2]

    def hints(self, mut ui: UI, shown: Bool):
        """Give each widget its tooltip while `shown`."""
        self.top.hints(ui, shown, True)
        self.bottom.hints(ui, shown, False)
        hint_labels(ui, [self.heading], shown, "")

    def update(self, ui: UI) -> Optional[String]:
        """What the player did on this page this frame, to show them."""
        if ui[self.top.resolution].just_changed():
            return "Resolution: " + ui[self.top.resolution].selected_text()
        for level in self.top.levels:
            if ui[level].just_released():
                return "Level: " + ui[level].text
        return None
