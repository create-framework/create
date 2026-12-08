"""`halves`, the layout every page of the menu shares: its menu in the top
half, and the same menu again, disabled, in the bottom half."""

from create import *


def halves(
    mut ui: UI, page: WidgetHandle[Column]
) -> Tuple[WidgetHandle[Column], WidgetHandle[Column], WidgetHandle[Label]]:
    """Two columns of `page`, for the caller to build the same menu in: the
    top one as it is, and the bottom one, beneath a Disabled heading,
    disabled with everything in it; and the heading, for its tooltip."""
    var top = ui.add(Column(), page)
    _ = ui.add(Space(), page)
    var heading = ui.add(
        Label("Disabled", style=Style(text_color=ColorRole.ON_SURFACE_VARIANT)),
        page,
    )
    var bottom = ui.add(Column(), page)
    ui.set_enabled(bottom, False)
    return (top, bottom, heading)


def state(enabled: Bool) -> String:
    """What a tooltip adds for a widget in the disabled half."""
    return "" if enabled else ", disabled"
