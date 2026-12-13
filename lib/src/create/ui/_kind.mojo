"""Internal: `_Kind`, the number each kind of widget a `UI` holds is known
by."""


trait _Kind:
    """A kind of widget a `UI` can hold, known by its place among the kinds
    `_Widget` holds.

    The number is how a widget's kind crosses into the compiled library
    (see `_kind_of`). Finding the place by comparing the type with each of
    `_Widget`'s instead would make the compiler work through every kind of
    widget in every program that adds one."""

    comptime _KIND: Int
    """The widget's place among the kinds `_Widget` holds."""
