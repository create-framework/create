"""`line`, the layout the Values and Lists pages share: a name on the left
and a widget beside it."""

from create import *


def line(
    mut ui: UI,
    column: WidgetHandle[Column],
    name: String,
    mut labels: List[WidgetHandle[Label]],
) -> WidgetHandle[Row]:
    """A line of `column`: `name` on the left, in a quarter of it, leaving
    the rest for the widget the caller adds to it with `width=0, grow=3`.
    The name's label is added to `labels`, for its tooltip.

    The name is as tall as a control and set against the top of the line,
    so it lines up with the widget's first row, such as a list's first
    item, and every line is at least a control tall."""
    var row = ui.add(Row(), column)
    labels.append(
        ui.add(
            Label(name),
            row,
            width=0,
            height=ui.control_height(),
            grow=1,
            align=Align.TOP,
        )
    )
    return row
