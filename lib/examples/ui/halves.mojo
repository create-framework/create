"""`halves`, the layout every page of the menu shares: its menu in the top
half, and the same menu again, disabled, in the bottom half."""

from create import *

comptime LABEL = "Label: text, placed in a rectangle"
"""Every label's tooltip."""


def halves(
    mut ui: UI, page: WidgetHandle[Column]
) -> Tuple[WidgetHandle[Column], WidgetHandle[Column]]:
    """Two columns of `page`, for the caller to build the same menu in: the
    top one as it is, and the bottom one, beneath a Disabled heading,
    disabled with everything in it."""
    var top = ui.add(Column(), page)
    _ = ui.add(Space(), page)
    var heading = ui.add(
        Label("Disabled", style=Style(text_color=ColorRole.ON_SURFACE_VARIANT)),
        page,
    )
    ui.set_tooltip(heading, LABEL)
    var bottom = ui.add(Column(), page)
    ui.disable(bottom)
    return (top, bottom)


def state(ui: UI, column: WidgetHandle[Column]) -> String:
    """What a tooltip adds for a widget built in `column`, one of the two
    columns `halves` gives: nothing in the top half, and ", disabled" in
    the bottom half."""
    return "" if ui.is_enabled(column) else ", disabled"
