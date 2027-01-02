# Container

```mojo
trait Container
```

A widget that others can be added inside, with `ui.add(widget, parent)`: a `Column`, `Row`, `Panel`, `ScrollArea`, or `Tabs`.

A function that adds to any of them takes a `WidgetHandle[P]`:

```mojo
def add_volume[
    P: Container
](mut ui: UI, parent: WidgetHandle[P]) -> WidgetHandle[Slider]:
    _ = ui.add(Label("Volume"), parent)
    return ui.add(Slider(0.8, 0, 1), parent)
```

Implements `Copyable`, `Movable`.

## Constants

- `Align`: What says where a widget sits across it: a `RowAlign` for a `Row`, and a `ColumnAlign` for the others, which stack from the top down.
