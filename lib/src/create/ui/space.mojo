"""`Space`: room left empty in a column or a row of a `UI`."""

from create.math import OptionalNumber
from ._kind import _Kind


struct Space(Copyable, Movable, _Kind):
    """Room left empty in a column, or a row, such as to set one group of
    widgets apart from the next: twice the `UI`'s `spacing` unless given an
    `amount`."""

    comptime _KIND = 15
    """Its kind's number (see `_Kind`)."""

    var amount: OptionalNumber

    def __init__(out self, amount: OptionalNumber = None):
        self.amount = amount._value
