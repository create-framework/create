from ._layout import _CrossAlign, _SetsAcross


struct ColumnAlign(
    Copyable, Equatable, ImplicitlyCopyable, Movable, Writable, _SetsAcross
):
    """Where a widget sits across the `Column`, `Panel`, or `ScrollArea` it is
    in, which stacks its widgets from the top down.

    | Alignment | Widget |
    |---|---|
    | `LEFT` | Against the left side, as wide as it prefers |
    | `CENTER` | In the middle, as wide as it prefers |
    | `RIGHT` | Against the right side, as wide as it prefers |
    | `STRETCH` | Across the whole width (the default) |

    Set it for every widget with the container's `align`, or for one with
    `ui.add`'s:

    ```mojo
    # In `__init__`, building the `ui` field: centred, but for the last.
    var menu = ui.add(Column(align=ColumnAlign.CENTER))
    var title = ui.add(Label("Paused"), menu)
    var resume = ui.add(Button("Resume"), menu, align=ColumnAlign.STRETCH)
    ```

    A widget added with a `width` keeps it, so `STRETCH` centres it. A `Row`
    sets its widgets at its top or bottom instead, with a `RowAlign`.
    """

    var value: Int

    comptime LEFT = ColumnAlign(0)
    comptime CENTER = ColumnAlign(1)
    comptime RIGHT = ColumnAlign(2)
    comptime STRETCH = ColumnAlign(3)

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: ColumnAlign) -> Bool:
        return self.value == other.value

    def __ne__(self, other: ColumnAlign) -> Bool:
        return self.value != other.value

    def _across(self) -> _CrossAlign:
        if self == ColumnAlign.LEFT:
            return _CrossAlign.START
        if self == ColumnAlign.CENTER:
            return _CrossAlign.CENTER
        if self == ColumnAlign.RIGHT:
            return _CrossAlign.END
        return _CrossAlign.STRETCH

    def write_to[W: Writer](self, mut writer: W):
        if self == ColumnAlign.LEFT:
            writer.write("ColumnAlign.LEFT")
        elif self == ColumnAlign.CENTER:
            writer.write("ColumnAlign.CENTER")
        elif self == ColumnAlign.RIGHT:
            writer.write("ColumnAlign.RIGHT")
        elif self == ColumnAlign.STRETCH:
            writer.write("ColumnAlign.STRETCH")
        else:
            writer.write("ColumnAlign(", self.value, ")")
