from ._layout import _CrossAlign, _SetsAcross


struct RowAlign(
    Copyable, Equatable, ImplicitlyCopyable, Movable, Writable, _SetsAcross
):
    """Where a widget sits across the `Row` it is in, which sets its widgets
    side by side.

    | Alignment | Widget |
    |---|---|
    | `TOP` | Against the top, as tall as it prefers |
    | `CENTER` | In the middle, as tall as it prefers |
    | `BOTTOM` | Against the bottom, as tall as it prefers |
    | `STRETCH` | Across the whole height (the default) |

    Set it for every widget with the row's `align`, or for one with
    `ui.add`'s:

    ```mojo
    # In `__init__`, building the `ui` field: a name level with the middle
    # of a tall picture.
    var line = ui.add(Row(align=RowAlign.CENTER))
    var portrait = ui.add(Picture(image), line, height=120)
    var name = ui.add(Label("Ada"), line)
    ```

    A widget added with a `height` keeps it, so `STRETCH` centres it. A
    `Column`, `Panel`, or `ScrollArea` sets its widgets at its left or right
    instead, with a `ColumnAlign`.
    """

    var value: Int

    comptime TOP = RowAlign(0)
    comptime CENTER = RowAlign(1)
    comptime BOTTOM = RowAlign(2)
    comptime STRETCH = RowAlign(3)

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: RowAlign) -> Bool:
        return self.value == other.value

    def __ne__(self, other: RowAlign) -> Bool:
        return self.value != other.value

    def _across(self) -> _CrossAlign:
        if self == RowAlign.TOP:
            return _CrossAlign.START
        if self == RowAlign.CENTER:
            return _CrossAlign.CENTER
        if self == RowAlign.BOTTOM:
            return _CrossAlign.END
        return _CrossAlign.STRETCH

    def write_to[W: Writer](self, mut writer: W):
        if self == RowAlign.TOP:
            writer.write("RowAlign.TOP")
        elif self == RowAlign.CENTER:
            writer.write("RowAlign.CENTER")
        elif self == RowAlign.BOTTOM:
            writer.write("RowAlign.BOTTOM")
        elif self == RowAlign.STRETCH:
            writer.write("RowAlign.STRETCH")
        else:
            writer.write("RowAlign(", self.value, ")")
