"""`hint`, how every page of the menu gives a widget its tooltip: shown
while the Show tooltips checkbox is ticked, and taken away while it isn't."""

from create import *


def hint[
    W: Copyable
](mut ui: UI, handle: WidgetHandle[W], text: String, shown: Bool):
    """Give the widget `handle` names `text` as its tooltip while `shown`,
    and no tooltip otherwise."""
    if shown:
        ui.set_tooltip(handle, text)
    else:
        ui.set_tooltip(handle, None)


def hint_labels(
    mut ui: UI, labels: List[WidgetHandle[Label]], shown: Bool, end: String
):
    """Give each of `labels` its tooltip while `shown`, ending with `end`."""
    for label in labels:
        hint(ui, label, "Label: text, placed in a rectangle" + end, shown)
