from create._native import Slot, address, at, check, entry
from create.drawing.canvas import Canvas

comptime _Open = def(Int, Int, Int, Int, Int) thin abi("C") -> Bool
comptime _CanvasOf = def(Int, Int) thin abi("C") -> Int
comptime _Ask = def(Int, Int) thin abi("C") -> Bool
comptime _Close = def(Int) thin abi("C") -> None


struct ExtraWindow(ImplicitlyCopyable, Movable):
    """PROTOTYPE of #311: what `Window("Inspector", 400, 800)` would be. A
    handle to a window that Create owns: copies name the same window, and
    dropping one closes nothing."""

    var _id: Int

    def __init__(out self, title: String, width: Int, height: Int) raises:
        """Open the window."""
        var id = Slot(0)
        var error = Slot(String())
        var ok = entry[_Open, "create_open_extra_window"]()(
            address(title), width, height, id.address(), error.address()
        )
        try:
            check(ok, error^)
        except e:
            raise Error("ExtraWindow: ", e)
        self._id = id^.take()

    def canvas(self) raises -> ref[MutUntrackedOrigin] Canvas:
        """The window's canvas for this frame: the same one however often it
        is asked for. A window whose canvas isn't asked for in a frame keeps
        its last image. Bind it with `ref`; it is gone after the frame."""
        var error = Slot(String())
        var canvas = entry[_CanvasOf, "create_extra_window_canvas"]()(
            self._id, error.address()
        )
        check(canvas != 0, error^)
        return at[Canvas](canvas)

    def is_open(self) raises -> Bool:
        return entry[_Ask, "create_ask_extra_window"]()(self._id, 0)

    def is_hovered(self) raises -> Bool:
        return entry[_Ask, "create_ask_extra_window"]()(self._id, 1)

    def is_focused(self) raises -> Bool:
        return entry[_Ask, "create_ask_extra_window"]()(self._id, 2)

    def close(self) raises:
        """Close it once the frame ends."""
        entry[_Close, "create_close_extra_window"]()(self._id)
