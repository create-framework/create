"""Internal: focus as a `UI` hands it to a widget, the readings of the
built-in `UI_` actions that move it, and the geometry it moves by."""

from create.app import App
from create.input import Action
from create.input._reading import _Reading
from create.input.keyboard_event import KeyboardEvent
from create.geometry import Rectangle
from create.math import Point, Vector


@fieldwise_init
struct _Focus(Copyable, ImplicitlyCopyable, Movable):
    """What a widget's focus means for it this frame, as the tree it is in
    decides it.

    A widget on its own gets `_Focus.standalone()`: no tree decides for it,
    so a text field takes focus by its own clicks."""

    var in_tree: Bool
    """Whether a tree decides its focus; when not, the fields below are
    unused."""
    var focused: Bool
    var keys: Bool
    """Whether keys act on it: focused from the keyboard or code, not by a
    click or a gamepad, so a game's own keys still work after a click."""
    var activated: Bool
    """Enter or Space while keys act on it, or a gamepad's south button
    while it has focus shown: a press, as a click is."""
    var push: Vector
    """Which way a gamepad pushed on it this frame, while it has focus
    shown: up, down, left, or right, for a widget to step along the axis it
    takes, as a slider does left and right; `Vector.ZERO` otherwise, and in
    the frame a push moved focus onto it."""
    var back: Bool
    """Escape or a gamepad's east button while it captures the keys, such
    as a dropdown with its list open: for it to back out of, rather than
    the tree taking its focus away."""
    var arrived: Bool
    """Whether an arrow moved focus onto it this frame, for a widget that
    reads the keyboard whether or not `keys` is set, such as a text field or
    a number field, to leave that key alone."""
    var events_from: Int
    """When it `arrived`, the first of the frame's keyboard events that is
    its to read: those before came before focus did, or are the arrow's own
    press and text."""

    @staticmethod
    def standalone() -> Self:
        return Self(
            in_tree=False,
            focused=False,
            keys=False,
            activated=False,
            push=Vector.ZERO,
            back=False,
            arrived=False,
            events_from=0,
        )


def _keys(app: App, action: Action) -> _Reading:
    """What the keyboard and the mouse read for the built-in `action`, by
    every player's bindings of them: the keyboard is everyone's."""
    var reading = _Reading()
    for ref actions in app.input._actions:
        reading.merge(
            actions._keyboard_reading(
                action, app.input._keyboard, app.input._mouse
            )
        )
    return reading


def _players(app: App, player: Optional[Int]) -> List[Int]:
    """The slots of the pads that may drive a tree: its player's, or every
    one. A player with no slot yet has no pad to drive it. The callers read
    the pads in place: a copy of a pad copies its list of events."""
    var players = List[Int]()
    var slots = len(app.input._gamepads._slots)
    if player:
        if player.value() < slots:
            players.append(player.value())
        return players^
    for slot in range(slots):
        players.append(slot)
    return players^


def _pad(app: App, player: Optional[Int], action: Action) -> _Reading:
    """What the pads that drive a tree read for the built-in `action`, each
    by its own player's bindings."""
    var reading = _Reading()
    for slot in _players(app, player):
        ref pad = app.input._gamepads._slots[slot]
        if pad.connected and slot < len(app.input._actions):
            reading.merge(
                app.input._actions[slot]._gamepad_reading(
                    action, app.input._keyboard, pad
                )
            )
    return reading^


comptime _REPEAT_DELAY = 0.4
"""Seconds a direction is held on a gamepad before it pushes again."""
comptime _REPEAT_INTERVAL = 0.1
"""Seconds between pushes while a direction stays held after that."""


struct _PadRepeat(Copyable, ImplicitlyCopyable, Movable):
    """The direction held on a tree's gamepads, kept between frames, and
    when a held direction pushes next."""

    var direction: Vector
    var next: Float64
    """The real time, in seconds, it pushes again while still held."""

    def __init__(out self):
        self.direction = Vector.ZERO
        self.next = 0.0


def _pad_push(
    app: App, player: Optional[Int], mut repeat: _PadRepeat
) -> Vector:
    """This frame's push on a pad's `UI_UP`, `UI_DOWN`, `UI_LEFT`, or
    `UI_RIGHT` buttons (the d-pad by default), or the left stick tipped past
    halfway. A push comes once when a direction is pressed, and again every
    `_REPEAT_INTERVAL` once it has been held for `_REPEAT_DELAY`, by the
    real clock, so a paused game's menu repeats too."""
    var now = app.time.real_elapsed()
    var up = _pad(app, player, Action.UI_UP)
    var down = _pad(app, player, Action.UI_DOWN)
    var left = _pad(app, player, Action.UI_LEFT)
    var right = _pad(app, player, Action.UI_RIGHT)
    var pressed = _direction(
        up=up.just_pressed,
        down=down.just_pressed,
        left=left.just_pressed,
        right=right.just_pressed,
    )
    if pressed != Vector.ZERO:
        repeat.direction = pressed
        repeat.next = now + _REPEAT_DELAY
        return pressed
    var held = _direction(
        up=up.held, down=down.held, left=left.held, right=right.held
    )
    for slot in _players(app, player):
        ref pad = app.input._gamepads._slots[slot]
        if not pad.connected or held != Vector.ZERO:
            continue
        if pad.left_stick.magnitude() > 0.5:
            var s = pad.left_stick
            if abs(s.x) > abs(s.y):
                held = Vector.RIGHT if s.x > 0 else Vector.LEFT
            else:
                held = Vector.UP if s.y > 0 else Vector.DOWN
        if held != Vector.ZERO:
            break
    if held != repeat.direction:
        repeat.direction = held
        repeat.next = now + _REPEAT_DELAY
        return held  # nothing, when let go
    if held != Vector.ZERO and now >= repeat.next:
        repeat.next = now + _REPEAT_INTERVAL
        return held
    return Vector.ZERO


def _direction(*, up: Bool, down: Bool, left: Bool, right: Bool) -> Vector:
    """The direction of whichever of the four is true, up first; none when
    none is."""
    if up:
        return Vector.UP
    if down:
        return Vector.DOWN
    if left:
        return Vector.LEFT
    if right:
        return Vector.RIGHT
    return Vector.ZERO


def _arrow_push(app: App) -> Vector:
    """The direction typed this frame on the keys of `UI_UP`, `UI_DOWN`,
    `UI_LEFT`, and `UI_RIGHT` (the arrows by default): typed, so a held key
    repeats as the system's key repeat does."""
    return _direction(
        up=_keys(app, Action.UI_UP).typed,
        down=_keys(app, Action.UI_DOWN).typed,
        left=_keys(app, Action.UI_LEFT).typed,
        right=_keys(app, Action.UI_RIGHT).typed,
    )


def _presses(app: App, action: Action, event: KeyboardEvent) -> Bool:
    """Whether `event` is a key of the built-in `action` going down or
    repeating, by every player's bindings of it, as `_keys` reads them."""
    for ref actions in app.input._actions:
        if actions._pressed_by(action, event):
            return True
    return False


def _after_arrow(app: App, arrow: Vector) -> Int:
    """Where the frame's keyboard events go on after the key that typed
    `arrow` and the text it typed: the next key to go down. After them all
    when no key typed it, such as a mouse button bound to the action."""
    var action = Action.UI_RIGHT
    if arrow == Vector.UP:
        action = Action.UI_UP
    elif arrow == Vector.DOWN:
        action = Action.UI_DOWN
    elif arrow == Vector.LEFT:
        action = Action.UI_LEFT
    ref events = app.input.keyboard_events()
    for i in range(len(events)):
        if _presses(app, action, events[i]):
            return _next_press(app, i + 1)
    return len(events)


def _next_press(app: App, start: Int) -> Int:
    """The first of the frame's keyboard events from the one counted `start`
    that is a key going down or repeating, past the text of the key before
    it; how many events there are when none is."""
    ref events = app.input.keyboard_events()
    for i in range(start, len(events)):
        if events[i].is_press() or events[i].is_repeat():
            return i
    return len(events)


def _arrow_axis(rect: Rectangle, forward: Vector) -> Vector:
    """The arrow, `Vector.RIGHT`, `LEFT`, `UP`, or `DOWN`, that steps a widget
    forward: its own `forward` direction, as if `rect` were upright, turned
    with `rect`, and rounded to the nearest arrow. So an arrow steps a
    turned widget the way it points on the screen."""
    var turned = forward.rotate(rect.rotation)
    if abs(turned.x) >= abs(turned.y):
        return Vector.RIGHT if turned.x > 0 else Vector.LEFT
    return Vector.UP if turned.y > 0 else Vector.DOWN


def _step_along(
    axis: Vector,
    app: App,
    focus: _Focus,
    *,
    push_axis: Optional[Vector] = None,
) -> Int:
    """Which way this frame steps a widget whose forward arrow is `axis`
    (see `_arrow_axis`): 1 forward, -1 back, 0 neither. A gamepad's push
    along `push_axis` counts, or along `axis` without one, and a direction
    typed along `axis` while keys act on the widget; one across it is the
    tree's, to move focus."""
    var push = focus.push.dot(push_axis.or_else(axis))
    if push != 0:
        return 1 if push > 0 else -1
    if not focus.keys:
        return 0
    var forward: Action
    var back: Action
    if axis == Vector.RIGHT:
        forward = Action.UI_RIGHT
        back = Action.UI_LEFT
    elif axis == Vector.LEFT:
        forward = Action.UI_LEFT
        back = Action.UI_RIGHT
    elif axis == Vector.UP:
        forward = Action.UI_UP
        back = Action.UI_DOWN
    else:
        forward = Action.UI_DOWN
        back = Action.UI_UP
    if _keys(app, forward).typed:
        return 1
    if _keys(app, back).typed:
        return -1
    return 0


def _nearest(
    at: Optional[Point], direction: Vector, centres: List[Point]
) -> Optional[Int]:
    """Which of `centres` focus moves to from `at` in `direction`: the
    nearest ahead, where one straight ahead beats a nearer one off to the
    side. From no focus (`at` is `None`), the first."""
    if not centres:
        return None
    if not at:
        return 0
    var best = Optional[Int](None)
    var best_score = 0.0
    for i in range(len(centres)):
        var offset = centres[i] - at.value()
        var ahead = offset.dot(direction)
        if ahead <= 1:
            continue
        var aside = abs(offset.x * direction.y - offset.y * direction.x)
        var score = ahead + 2 * aside
        if not best or score < best_score:
            best = i
            best_score = score
    return best
