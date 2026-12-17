"""`Clickable`: a widget the mouse presses."""

from .hoverable import Hoverable


trait Clickable(Hoverable):
    """A widget the mouse presses. `is_pressed` reports whether it is held.
    `just_pressed` and `just_released` report events from its most recent
    `update`."""

    def just_pressed(self) -> Bool:
        """Whether the left button went down over it this frame."""
        ...

    def is_pressed(self) -> Bool:
        """Whether it is held: pressed on it, and the button not let go
        since, wherever the pointer has moved. It is not whether a checkbox
        is ticked or a switch is on: those are `checked` and `on`."""
        ...

    def just_released(self) -> Bool:
        """Whether it was clicked this frame: let go over it, after being
        pressed on it. A press that starts elsewhere doesn't count. In a
        `UI`, a widget that Enter, Space, or a gamepad's south button press
        as a click does (a button, checkbox, switch, or dropdown) reports
        that too."""
        ...
