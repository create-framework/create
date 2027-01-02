"""`Clickable`: a widget that can be pressed and clicked."""

from .hoverable import Hoverable


trait Clickable(Hoverable):
    """A widget that can be pressed and clicked. `is_pressed` reports whether it is held.
    `just_pressed` and `just_clicked` report events from its most recent
    `update`."""

    def just_pressed(self) -> Bool:
        """Whether it was pressed this frame: the left button went down over
        it. In a `UI`, a widget that Enter, Space, or a gamepad's south
        button press as a click does (a button, checkbox, switch, or
        dropdown) reports that too, in the same frame as its click."""
        ...

    def is_pressed(self) -> Bool:
        """Whether it is held: pressed on it, and the button not let go
        since, wherever the pointer has moved. It is not whether a checkbox
        is ticked or a switch is on: those are `checked` and `on`."""
        ...

    def just_clicked(self) -> Bool:
        """Whether it was clicked this frame: let go over it, after being
        pressed on it. A press that starts elsewhere doesn't count. In a
        `UI`, a widget that Enter, Space, or a gamepad's south button press
        as a click does (a button, checkbox, switch, or dropdown) reports
        that too."""
        ...
