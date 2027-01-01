struct Orientation(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """Which way a `Panel` lays out the widgets a `UI` places in it.

    - `VERTICAL` stacks them one under the other, from the top down, as a
      `Column` does. A panel is vertical unless told otherwise.
    - `HORIZONTAL` sets them side by side, from the left, as a `Row` does.

    ```mojo
    # In `__init__`, building the `ui` field: a toolbar.
    var toolbar = ui.add(Panel(orientation=Orientation.HORIZONTAL))
    var open = ui.add(Button("Open"), toolbar)
    var save = ui.add(Button("Save"), toolbar)
    ```
    """

    var value: Int

    comptime VERTICAL = Orientation(0)
    # one under the other, from the top down
    comptime HORIZONTAL = Orientation(1)
    # side by side, from the left

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: Orientation) -> Bool:
        return self.value == other.value

    def __ne__(self, other: Orientation) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        if self == Orientation.VERTICAL:
            writer.write("Orientation.VERTICAL")
        elif self == Orientation.HORIZONTAL:
            writer.write("Orientation.HORIZONTAL")
        else:
            writer.write("Orientation(", self.value, ")")
