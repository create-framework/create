"""`_Widgets`, the widgets a `UI` holds, kept and freed by the compiled
library.

A `_Widget` is a `Variant` of every kind of widget, so naming it makes the
compiler lay out every kind, and dropping one compiles every kind's
destructor. Together that cost every program that uses a `UI` about three
seconds of its build. So a `UI` keeps its widgets apart from its nodes,
behind an address the program never reads through: the library builds the
list on the first `ui.add`, and frees it when the `UI` is dropped. The
program reaches a widget as itself, by the address the library keeps in its
node (`ui[handle]`). See `create/_native.mojo`.
"""

from std.memory import OwnedPointer

from create._native import entry, hand_over, take
from ._node import _Widget


def free_widgets(widgets: Int):
    """Drop and free the list at `widgets`: the library's half of a
    `_Widgets`'s destructor."""
    _ = take[List[OwnedPointer[_Widget]]](widgets)


comptime _FreeWidgets = def(Int) thin abi("C") -> None
"""`create_ui_widgets_free`: the address of the list to drop and free."""


struct _Widgets(Movable):
    """Owns a `UI`'s widgets, each on the heap, by node index; built and
    freed by the library. Only library code reads or changes them."""

    var _address: Int
    """The list's address, or 0 before the first widget is added."""

    def __init__(out self):
        self._address = 0

    def __deinit__(deinit self):
        if self._address == 0:
            return
        try:
            entry[_FreeWidgets, "create_ui_widgets_free"]()(self._address)
        except:
            pass  # unreachable: the library built the list

    def _list(ref self) -> ref[self] List[OwnedPointer[_Widget]]:
        """The list, with the handle's origin, so that the handle can't be
        dropped while the reference is in use."""
        return Pointer[List[OwnedPointer[_Widget]], origin_of(self)](
            unsafe_from_address=self._address
        )[]

    def __getitem__(ref self, index: Int) -> ref[self] _Widget:
        """The widget of the node at `index`."""
        var widget = Int(Pointer(to=self._list()[index][]))
        return Pointer[_Widget, origin_of(self)](unsafe_from_address=widget)[]

    def put(mut self, index: Int, var widget: _Widget):
        """Keep `widget` for the node at `index`: a new node's, at the end,
        or in place of the widget a removed node left."""
        if self._address == 0:
            self._address = hand_over(List[OwnedPointer[_Widget]]())
        if index == len(self._list()):
            self._list().append(OwnedPointer(widget^))
        else:
            self._list()[index] = OwnedPointer(widget^)

    def address_of(self, index: Int) -> Int:
        """Where the widget of the node at `index` is, as its own type
        rather than the `_Widget` around it: what its node keeps for
        `ui[handle]` to read."""
        ref widget = self[index]
        comptime for i in range(len(_Widget.Ts)):
            comptime T = _Widget.Ts[i]
            if widget.isa[T]():
                return Int(Pointer(to=widget[T]))
        return 0
