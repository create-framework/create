"""`Container`: a widget that others can be added inside."""

from ._layout import _SetsAcross


trait Container(Copyable):
    """A widget that others can be added inside, with `ui.add(widget,
    parent)`: a `Column`, `Row`, `Panel`, `ScrollArea`, or `Tabs`.

    A function that adds to any of them takes a `WidgetHandle[P]`:

    ```mojo
    def add_volume[
        P: Container
    ](mut ui: UI, parent: WidgetHandle[P]) -> WidgetHandle[Slider]:
        _ = ui.add(Label("Volume"), parent)
        return ui.add(Slider(0.8, 0, 1), parent)
    ```
    """

    comptime Align: _SetsAcross
    """What says where a widget sits across it: a `RowAlign` for a `Row`, and
    a `ColumnAlign` for the others, which stack from the top down."""
