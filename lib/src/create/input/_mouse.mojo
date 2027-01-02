from std.math import trunc

from create.math.point import Point
from create.math.vector import Vector

from ._claim import _Claim
from ._modifiers import _Modifiers
from .mouse import Mouse, _FIRST_WHEEL_BIT
from .mouse_event import MouseEvent, _MouseEventKind


struct _MouseState(Copyable, Movable):
    """The mouse's buttons for `Input`: which are held, which went down or
    came up this frame, and the frame's events in order. Held buttons
    persist from frame to frame; the edges and the events clear. The
    pointer's position, movement, and wheel are `Input`'s own fields, which
    `Input` updates as it hands each event on."""

    var _held: Int
    var _just_pressed: Int
    var _just_released: Int
    var _events: List[MouseEvent]
    var _claim: _Claim
    """Which of several readers, such as two `UI`s, has the mouse."""
    var _press_positions: List[Point]
    """Where each button's most recent press happened, by `Mouse.value`, as
    far as the highest button pressed."""
    var _turned: Vector
    """How far the wheel has turned since its last whole notch, each way."""
    # Buttons are a handful of small ints (1..5), not the sparse space keys
    # need a set for, so a bitmask is enough.

    def __init__(out self):
        self._held = 0
        self._just_pressed = 0
        self._just_released = 0
        self._events = []
        self._claim = _Claim()
        self._press_positions = []
        self._turned = Vector.ZERO

    def press_position(self, button: Mouse) -> Point:
        """Where `button` was last pressed; the origin before it was."""
        if 0 <= button.value < len(self._press_positions):
            return self._press_positions[button.value]
        return Point(0, 0)

    def is_pressed(self, button: Mouse) -> Bool:
        """Whether `button` is held right now."""
        return (self._held & button._bit()) != 0

    def just_pressed(self, button: Mouse) -> Bool:
        """Whether `button` went down this frame: true once per click."""
        return (self._just_pressed & button._bit()) != 0

    def just_released(self, button: Mouse) -> Bool:
        """Whether `button` came up this frame: true once."""
        return (self._just_released & button._bit()) != 0

    def wheel_turn(self, way: Mouse) -> Float64:
        """How far the wheel turned this frame, in notches, the way `way` is
        named for; 0 when it turned the other way or not at all."""
        var turn = Vector.ZERO
        for ref event in self._events:
            turn = turn + event.wheel
        if way == Mouse.WHEEL_UP:
            return max(turn.y, 0.0)
        if way == Mouse.WHEEL_DOWN:
            return max(-turn.y, 0.0)
        if way == Mouse.WHEEL_LEFT:
            return max(-turn.x, 0.0)
        return max(turn.x, 0.0)

    def events(self) -> ref[self._events] List[MouseEvent]:
        """This frame's events, in the order they came: every move, press,
        release, and scroll, each with the pointer's position and its time.
        Empty on a frame nothing happened.

        The fields say where the frame ended; the events keep what they
        lose. Three moves in a frame are three events, though `position`
        holds only the last, and two clicks in one frame are two presses,
        each where it happened.
        """
        return self._events

    def _new_frame(mut self):
        """Clear the edges and the events, keeping what is held. Called once
        a frame, before that frame's events."""
        self._just_pressed = 0
        self._just_released = 0
        self._events.clear()  # keeps its storage for the next frame

    def _move(
        mut self,
        position: Point,
        movement: Vector = Vector.ZERO,
        time: Float64 = 0.0,
        modifiers: _Modifiers = _Modifiers(),
    ):
        self._events.append(
            MouseEvent(
                _kind=_MouseEventKind.MOVE,
                _position=position,
                _movement=movement,
                _modifiers=modifiers,
                _time=time,
            )
        )

    def _button_down(
        mut self,
        button: Mouse,
        position: Point,
        time: Float64 = 0.0,
        clicks: Int = 1,
        modifiers: _Modifiers = _Modifiers(),
    ):
        self._held |= button._bit()
        self._just_pressed |= button._bit()
        while len(self._press_positions) <= button.value:
            self._press_positions.append(Point(0, 0))
        self._press_positions[button.value] = position
        self._events.append(
            MouseEvent(
                _kind=_MouseEventKind.PRESS,
                _position=position,
                _button=button,
                _clicks=clicks,
                _modifiers=modifiers,
                _time=time,
            )
        )

    def _button_up(
        mut self,
        button: Mouse,
        position: Point,
        time: Float64 = 0.0,
        clicks: Int = 1,
        modifiers: _Modifiers = _Modifiers(),
    ):
        # Already up when focus loss let go of it, or held as the window
        # gained focus: no press to pair a release with.
        if not self.is_pressed(button):
            return
        self._held &= ~button._bit()
        self._just_released |= button._bit()
        self._events.append(
            MouseEvent(
                _kind=_MouseEventKind.RELEASE,
                _position=position,
                _button=button,
                _clicks=clicks,
                _modifiers=modifiers,
                _time=time,
            )
        )

    def _scroll(
        mut self,
        delta: Vector,
        position: Point,
        time: Float64 = 0.0,
        modifiers: _Modifiers = _Modifiers(),
    ):
        self._turned = Vector(
            self._count_notches(
                self._turned.x, delta.x, Mouse.WHEEL_LEFT, Mouse.WHEEL_RIGHT
            ),
            self._count_notches(
                self._turned.y, delta.y, Mouse.WHEEL_DOWN, Mouse.WHEEL_UP
            ),
        )
        self._events.append(
            MouseEvent(
                _kind=_MouseEventKind.WHEEL,
                _position=position,
                _wheel=delta,
                _modifiers=modifiers,
                _time=time,
            )
        )

    def _count_notches(
        mut self, turned: Float64, delta: Float64, back: Mouse, forward: Mouse
    ) -> Float64:
        """Press and let go of `forward` or `back` when `delta` more takes
        the wheel, `turned` so far, to a whole notch; return what is left over.
        A trackpad scrolls by many small amounts, each of which would
        otherwise be a press. Turning back starts afresh."""
        var total = delta if turned * delta < 0 else turned + delta
        if abs(total) < 1:
            return total
        var bit = (forward if total > 0 else back)._bit()
        self._just_pressed |= bit
        self._just_released |= bit
        return total - trunc(total)

    def _release_all(
        mut self,
        position: Point,
        time: Float64 = 0.0,
        modifiers: _Modifiers = _Modifiers(),
    ):
        """Let go of every held button, each with its released edge and a
        release event at `position` and `time`, as
        `_KeyboardState._release_all` does."""
        for value in range(1, _FIRST_WHEEL_BIT):
            var button = Mouse(value)
            if self._held & button._bit():
                self._events.append(
                    MouseEvent(
                        _kind=_MouseEventKind.RELEASE,
                        _position=position,
                        _button=button,
                        _clicks=1,
                        _modifiers=modifiers,
                        _time=time,
                    )
                )
        self._just_released |= self._held
        self._held = 0
