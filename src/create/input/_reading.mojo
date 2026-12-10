"""Internal: what some of an action's bindings read, shared by `ActionMap`
and a `UI`'s navigation."""


struct _Reading(Copyable, ImplicitlyCopyable, Movable):
    """What some of an action's bindings read right now: one held, one
    went down this frame, or one went down or repeated as a held key
    does."""

    var down: Bool
    var pressed: Bool
    var typed: Bool

    def __init__(out self):
        self.down = False
        self.pressed = False
        self.typed = False

    def merge(mut self, other: _Reading):
        """Add what `other` read, as a second set of bindings would."""
        self.down = self.down or other.down
        self.pressed = self.pressed or other.pressed
        self.typed = self.typed or other.typed
