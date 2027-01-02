"""`Column`: widgets one under the other in a `UI`."""

from create.geometry import Rectangle
from create.math import OptionalNumber
from ._layout import _UNSIZED
from ._kind import _Kind
from .container import Container
from .column_align import ColumnAlign


struct Column(Container, Copyable, Movable, _Kind):
    """Widgets one under the other, from the top down, each across the
    column's whole width and as tall as it prefers, or as the `height` it
    was added with: a button or a slider the `UI`'s `control_height`, a
    label one and a half times its text's size. A `gap` is left between
    each and the next. The room left over goes to the widgets added with a
    `grow`, shared in proportion to it, so a growing `Space` pushes what
    comes after it to the bottom.

    ```mojo
    # In `__init__`, building the `ui` field: a menu down the left.
    var menu = ui.add(Column(Rectangle((-500, 0), 200, 300)))
    _ = ui.add(Label("Paused"), menu)
    var resume = ui.add(Button("Resume"), menu)
    var quit = ui.add(Button("Quit"), menu)
    ```

    `Column(align=ColumnAlign.CENTER)` sets each widget at the width it
    prefers instead, centred; `ColumnAlign.LEFT` and `ColumnAlign.RIGHT` set
    them against a side. A widget added with an `align` of its own goes by that instead.

    It fills the slot a column, row, panel, or scroll area gives it: in a
    column, a panel, or a scroll area, a strip across it as tall as what is
    inside it, or all the height left over when added with a `grow`.
    Elsewhere, with no `rect` of its own, it is as big as what is inside
    it, centred on its `rect`'s position. It draws nothing itself, and the
    pointer passes through it.
    """

    comptime _KIND = 13
    """Its kind's number (see `_Kind`)."""
    comptime Align = ColumnAlign
    """What its `align` is, and that of a widget added inside it."""

    var rect: Rectangle
    """Where it is: given, or set by what it is in. A turned `rect` turns
    everything it places with it."""
    var align: ColumnAlign
    """Where its widgets sit across it: at the left, centre, or right, each
    as wide as it prefers, or stretched across it."""
    var gap: OptionalNumber
    """What is left between each widget and the next: the `UI`'s `spacing`
    when `None`."""

    def __init__(
        out self,
        rect: Rectangle = _UNSIZED,
        *,
        gap: OptionalNumber = None,
        align: ColumnAlign = ColumnAlign.STRETCH,
    ):
        self.rect = rect
        self.gap = gap._value
        self.align = align
