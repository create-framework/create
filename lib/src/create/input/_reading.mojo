"""Internal: what some of an action's bindings read, shared by `_ActionMapState`
and a `UI`'s navigation."""

# The system repeats a held key. A button or a stick, which it doesn't,
# repeats at these.
comptime _REPEAT_DELAY = 0.4
"""Seconds a button is held before it repeats."""
comptime _REPEAT_INTERVAL = 0.1
"""Seconds between repeats while it stays held after that."""


struct _Reading(Copyable, ImplicitlyCopyable, Movable):
    """What some of an action's bindings read right now: one held, one
    went down this frame, or one went down or repeated as a held key
    does."""

    var held: Bool
    var just_pressed: Bool
    var typed: Bool

    def __init__(out self):
        self.held = False
        self.just_pressed = False
        self.typed = False

    def merge(mut self, other: _Reading):
        """Add what `other` read, as a second set of bindings would."""
        self.held = self.held or other.held
        self.just_pressed = self.just_pressed or other.just_pressed
        self.typed = self.typed or other.typed
