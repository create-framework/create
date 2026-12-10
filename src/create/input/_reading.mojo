"""Internal: what some of an action's bindings read, read live by `ActionMap`
for a `UI`'s navigation."""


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

