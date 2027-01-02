from std.reflection import call_location

from create._stop import _stop


struct Scaling(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """How a `Picture` sizes its image in its rectangle when the two have
    different shapes, such as a wide logo in a square.

    - `FIT` scales the image evenly until it fits, so all of it shows at its
      own proportions, and the rectangle's leftover on one side stays empty.
      A picture is fitted unless told otherwise.
    - `COVER` scales the image evenly until it covers the whole rectangle,
      and cuts off what reaches past the rectangle's edges.
    - `STRETCH` scales the width and the height each on its own to fill the
      rectangle exactly, so a rectangle of another shape than the image's
      squashes or stretches it.
    - `OFF` draws the image at its own size, one unit for each of its
      pixels, and cuts off what reaches past the rectangle's edges.

    ```mojo
    # In `__init__`, with a `photo: Image`:
    var avatar = Picture(photo, Rectangle((0, 0), 64, 64), scaling=Scaling.COVER)
    ```

    Under `FIT`, `COVER`, and `OFF` the image keeps its proportions, and the
    picture's `alignment` says where in the rectangle it goes. How a
    program's whole design fits the window is a different choice, an
    `Autoscale`.
    """

    var _value: Int

    comptime FIT = Scaling(0)
    # even scale until it fits, all of it shown
    comptime COVER = Scaling(1)
    # even scale until it covers, the overflow cut off
    comptime STRETCH = Scaling(2)
    # each axis scaled on its own to fill
    comptime OFF = Scaling(3)
    # its own size, the overflow cut off

    @always_inline
    def __init__(out self, value: Int):
        """The scaling numbered `value`, from 0 to 3 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 3):
            _stop(
                "Scaling",
                String("value must be from 0 to 3, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The scaling's number, which `Scaling(value)` turns back into it."""
        return self._value

    def __eq__(self, other: Scaling) -> Bool:
        return self._value == other._value

    def __ne__(self, other: Scaling) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        if self == Scaling.FIT:
            writer.write("Scaling.FIT")
        elif self == Scaling.COVER:
            writer.write("Scaling.COVER")
        elif self == Scaling.STRETCH:
            writer.write("Scaling.STRETCH")
        else:
            writer.write("Scaling.OFF")
