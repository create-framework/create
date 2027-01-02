from std.reflection import call_location

from create._stop import _stop


struct FrameMode(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """When the loop runs a frame: every frame, or only when something
    happens. Set with `app.time.set_frame_mode(mode)` and read
    with `app.time.frame_mode()`.

    `CONTINUOUS` is the default. Compare modes with `==`.
    """

    var _value: Int

    comptime CONTINUOUS = FrameMode(0)
    """A frame every frame, at the display's pace or the frame-rate cap,
    whether anything changed or not: for a game, or anything that moves all
    the time."""
    comptime ON_DEMAND = FrameMode(1)
    """A frame only when something happens: a key, the mouse, a gamepad, the
    window, `app.time.request_frame()`, or a change of the design size,
    autoscale, or pixel density. While nothing happens, the program uses no
    CPU or GPU. A frame whose `update` draws nothing keeps the last
    image on screen. For a tool, a still picture, or a visualisation that
    changes only when the user does something."""

    @always_inline
    def __init__(out self, value: Int):
        """The mode numbered `value`, from 0 to 1 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 1):
            _stop(
                "FrameMode",
                String("value must be from 0 to 1, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The mode's number, which `FrameMode(value)` turns back into it."""
        return self._value

    def __eq__(self, other: FrameMode) -> Bool:
        return self._value == other._value

    def __ne__(self, other: FrameMode) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        if self == FrameMode.CONTINUOUS:
            writer.write("FrameMode.CONTINUOUS")
        else:
            writer.write("FrameMode.ON_DEMAND")
