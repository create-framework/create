from std.reflection import call_location

from create._stop import _stop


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

    var _value: Int

    comptime VERTICAL = Orientation(0)
    # one under the other, from the top down
    comptime HORIZONTAL = Orientation(1)
    # side by side, from the left

    @always_inline
    def __init__(out self, value: Int):
        """The orientation numbered `value`, from 0 to 1 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 1):
            _stop(
                "Orientation",
                String("value must be from 0 to 1, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The orientation's number, which `Orientation(value)` turns back into it.
        """
        return self._value

    def __eq__(self, other: Orientation) -> Bool:
        return self._value == other._value

    def __ne__(self, other: Orientation) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        if self == Orientation.VERTICAL:
            writer.write("Orientation.VERTICAL")
        else:
            writer.write("Orientation.HORIZONTAL")
