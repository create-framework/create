"""`hint`, how every page of the menu gives a widget its tooltip: shown
while the Show tooltips checkbox is ticked, and taken away while it isn't."""

from create import *


def hint[
    W: Copyable
](mut ui: UI, handle: WidgetHandle[W], text: String, shown: Bool):
    """Give the widget `handle` names `text` as its tooltip while `shown`,
    and no tooltip otherwise."""
    if shown:
        ui.tooltip(handle, text)
    else:
        ui.tooltip(handle, None)
