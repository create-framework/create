from create.math.point import Point
from create.math.vector import Vector

from ._claim import _Claim
from .mouse_button import MouseButton
from .mouse_event import MouseEvent
from .mouse_event_kind import MouseEventKind


struct Mouse(Copyable, Movable, Writable):
    """The mouse's state for one frame, read as `context.input.mouse`.

    `is_pressed` is true every frame a button is held. `just_pressed` and
    `just_released` report the button going down or coming up in this
    frame. Each takes `MouseButton.LEFT` unless told otherwise.

    `position` is in screen coordinates (origin at the centre, y up, so
    negative left of and below it), and camera-independent, since the loop
    reads a frame's events before the `Canvas` (and any `Camera` it sets)
    exists. Convert with `camera.to_world`, or `canvas.to_local` for the
    frame a shape is drawn in. `position` and `press_position` are
    `Point`s because they are locations; `wheel` is a `Vector` because
    a scroll is a displacement.

    `events()` lists the frame's moves, presses, releases and scrolls in
    the order they came, each with its position and time, for what the
    fields lose: the pointer's whole path, and where each of two clicks in
    one frame happened.

    It is the loop's own `Mouse`, not a copy: held buttons persist in it
    from frame to frame, and only the edges, the wheel and the events
    clear. So read it and don't write it.
    """

    var position: Point
    """Where the pointer is, in screen space."""
    var button: MouseButton
    """The most recent button pressed (`MouseButton.NONE` before any). Kept
    until the next press."""
    var movement: Vector
    """How far the pointer moved this frame, in screen units, y up: zero on
    a frame it stayed still. It keeps counting where `position` stops (at
    the screen's edge, and while the pointer is locked with
    `context.input.lock_mouse()`), so it is what a first-person camera or an endless drag
    turns by."""
    var wheel: Vector
    """This frame's scroll, zero on a frame without any."""
    var press_position: Point
    """Where the most recent press happened, in screen space. Captured from
    the press itself, so a move later in the same frame doesn't overwrite
    where a click started, and kept until the next press, so a drag is
    `position - press_position` for as long as the button is down."""
    var _held: Int
    var _just_pressed: Int
    var _just_released: Int
    var _events: List[MouseEvent]
    var _claim: _Claim
    """Which of several readers, such as two `UI`s, has the mouse."""
    # Buttons are a handful of small ints (1..5), not the sparse space keys
    # need a set for, so a bitmask is enough.

    def __init__(out self):
        self.position = Point(0, 0)
        self.button = MouseButton.NONE
        self.movement = Vector(0, 0)
        self.wheel = Vector(0, 0)
        self.press_position = Point(0, 0)
        self._held = 0
        self._just_pressed = 0
        self._just_released = 0
        self._events = []
        self._claim = _Claim()

    def is_pressed(self, button: MouseButton = MouseButton.LEFT) -> Bool:
        """Whether `button` is held right now."""
        return (self._held & button._bit()) != 0

    def just_pressed(self, button: MouseButton = MouseButton.LEFT) -> Bool:
        """Whether `button` went down this frame: true once per click.
        `press_position` is where it happened."""
        return (self._just_pressed & button._bit()) != 0

    def just_released(self, button: MouseButton = MouseButton.LEFT) -> Bool:
        """Whether `button` came up this frame: true once."""
        return (self._just_released & button._bit()) != 0

    def events(self) -> ref[self._events] List[MouseEvent]:
        """This frame's events, in the order they came: every move, press,
        release and scroll, each with the pointer's position and its time.
        Empty on a frame nothing happened.

        The fields say where the frame ended; the events keep what they
        lose. Three moves in a frame are three `MOVE`s, though `position`
        holds only the last, and two clicks in one frame are two `PRESS`es,
        each where it happened.
        """
        return self._events

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Mouse(position=",
            self.position,
            ", button=",
            self.button,
            ", movement=",
            self.movement,
            ", wheel=",
            self.wheel,
            ", press_position=",
            self.press_position,
            ")",
        )

    def _new_frame(mut self):
        """Clear the edges and the wheel, keeping what is held. Called once
        a frame, before that frame's events."""
        self._just_pressed = 0
        self._just_released = 0
        self.movement = Vector(0, 0)
        self.wheel = Vector(0, 0)
        self._events.clear()  # keeps its storage for the next frame

    def _move(
        mut self,
        position: Point,
        movement: Vector = Vector.ZERO,
        time: Float64 = 0.0,
    ):
        self.position = position
        self.movement += movement
        self._events.append(
            MouseEvent(
                MouseEventKind.MOVE, position, movement=movement, time=time
            )
        )

    def _button_down(
        mut self, button: MouseButton, position: Point, time: Float64 = 0.0
    ):
        self.button = button
        self.position = position
        self.press_position = position
        self._held |= button._bit()
        self._just_pressed |= button._bit()
        self._events.append(
            MouseEvent(MouseEventKind.PRESS, position, button=button, time=time)
        )

    def _button_up(
        mut self, button: MouseButton, position: Point, time: Float64 = 0.0
    ):
        self.position = position
        # Already up when focus loss let go of it, or held as the window
        # gained focus: no press to pair a release with.
        if not self.is_pressed(button):
            return
        self._held &= ~button._bit()
        self._just_released |= button._bit()
        self._events.append(
            MouseEvent(
                MouseEventKind.RELEASE, position, button=button, time=time
            )
        )

    def _scroll(mut self, delta: Vector, time: Float64 = 0.0):
        # Added up: a fast flick or a trackpad sends several in a frame.
        self.wheel += delta
        self._events.append(
            MouseEvent(
                MouseEventKind.WHEEL, self.position, wheel=delta, time=time
            )
        )

    def _release_all(mut self, time: Float64 = 0.0):
        """Let go of every held button, each with its released edge and a
        `RELEASE` event at `time`, as `Keyboard._release_all` does."""
        for value in range(1, 64):
            var button = MouseButton(value)
            if self._held & button._bit():
                self._events.append(
                    MouseEvent(
                        MouseEventKind.RELEASE,
                        self.position,
                        button=button,
                        time=time,
                    )
                )
        self._just_released |= self._held
        self._held = 0
