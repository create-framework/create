"""Internal: `_Pointer`, what the mouse did to a widget, kept between its
`update`s, and `_Clickable`, which answers `Clickable`'s queries from it."""

from create.app import App
from create.geometry import Rectangle, Region
from create.input import Input, Mouse
from create.drawing import Canvas
from ._frame import _pointer_in
from .clickable import Clickable


@fieldwise_init
struct _Pointer(Copyable, ImplicitlyCopyable, Movable):
    """A widget's interaction state: whether the pointer is over it, whether
    it is held, and this frame's edges."""

    var hovered: Bool
    var held: Bool
    """Pressed on it, and the button not let go since."""
    var just_pressed: Bool
    """The button went down over it this frame."""
    var just_released: Bool
    """The button came up over it this frame, after being pressed on it:
    a click."""
    var dragged: Bool
    """Held at some point this frame, the frame it is let go in included,
    wherever the pointer is: a slider follows the pointer while this is
    true."""
    var activated: Bool
    """Pressed as a click this frame from the keyboard or a gamepad, while
    it has focus in a `UI`: only for a widget that takes that as a click."""

    def __init__(out self):
        self.hovered = False
        self.held = False
        self.just_pressed = False
        self.just_released = False
        self.dragged = False
        self.activated = False

    def update(
        mut self,
        input: Input,
        inside: Bool,
        *,
        free: Bool,
        enabled: Bool,
        activated: Bool = False,
    ):
        """Work out this frame's state from the mouse, given whether the
        pointer is `inside` the widget. `free` is false when another widget
        is over it at the pointer, which keeps it from being hovered; a held
        widget stays held until the button comes up. `activated` is whether
        the keyboard or a gamepad pressed it as a click. A disabled widget
        lets go and reacts to nothing."""
        self.just_pressed = False
        self.just_released = False
        self.dragged = False
        self.activated = activated and enabled
        if not enabled:
            self.hovered = False
            self.held = False
            return
        self.hovered = inside and free
        if self.hovered and input.just_pressed(Mouse.LEFT):
            self.just_pressed = True
            self.held = True
        self.dragged = self.held
        if self.held and input.just_released(Mouse.LEFT):
            self.just_released = self.hovered
            self.held = False
        elif self.held and not input.is_pressed(Mouse.LEFT):
            self.held = False  # let go where its release wasn't seen

    def update_over[
        S: Region
    ](
        mut self,
        frame: Rectangle,
        shape: S,
        app: App,
        canvas: Canvas,
        *,
        free: Bool,
        enabled: Bool,
        activated: Bool = False,
    ):
        """`update` for a widget the pointer is over when it is inside
        `shape`, given in the frame where the widget's rect, `frame`, is
        upright."""
        self.update(
            app.input,
            shape.contains(_pointer_in(frame, app, canvas)),
            free=free,
            enabled=enabled,
            activated=activated,
        )

    def pressed(self) -> Bool:
        """Whether it was pressed this frame: the button went down over it,
        or the keyboard or a gamepad pressed it as a click, which is its
        press and its click at once."""
        return self.just_pressed or self.activated

    def clicked(self) -> Bool:
        """Whether it was clicked this frame: let go over it after being
        pressed on it, or pressed as a click from the keyboard or a
        gamepad."""
        return self.just_released or self.activated

    def looks_pressed(self) -> Bool:
        """Whether it is drawn pressed in: held with the pointer still over
        it."""
        return self.held and self.hovered


trait _Clickable(Clickable):
    """A widget that keeps what the mouse did to it in a `_Pointer`, which
    answers `Clickable`'s queries, written once here rather than in every
    widget."""

    def _pointer_state(self) -> _Pointer:
        """What the mouse did to it, as of its last `update`."""
        ...

    def is_hovered(self) -> Bool:
        return self._pointer_state().hovered

    def just_pressed(self) -> Bool:
        return self._pointer_state().pressed()

    def is_pressed(self) -> Bool:
        return self._pointer_state().held

    def just_clicked(self) -> Bool:
        return self._pointer_state().clicked()
