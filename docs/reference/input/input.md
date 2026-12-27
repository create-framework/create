# Input

```mojo
struct Input
```

The run's input: every key, mouse button, gamepad button, and action, the mouse's and the gamepads' readings, the typed text, and the input settings, such as the mouse lock, text input, and the clipboard.

Its methods are called on the type, from anywhere:
`Input.just_pressed(Key.SPACE)`. There is one input, the run's, and each
run starts it afresh. Outside a run nothing is down, and a call that
changes it, such as `Input.bind` or `Input.lock_mouse()`, stops the
program: call it in `__init__` or `update`.

Before each `update`, the loop folds the frame's events in and reads
every player's actions, so all of it is settled for the whole frame.

**Presses.** `is_pressed` is true every frame a key or button is held.
`just_pressed` and `just_released` report it going down or coming up
in this frame. Each takes a `Key`, a `Mouse`, a `Gamepad`,
or an `Action`, so one call reads any of them:
`Input.just_pressed(Key.SPACE)`,
`Input.is_pressed(Mouse.LEFT)`. A gamepad button and an
action are read for player one unless `player=` says otherwise.

**Readings.** What belongs to one device starts with its name: the
mouse's `mouse_position` and `mouse_wheel`, the keyboard's
`keyboard_events()`, player two's `gamepad_left_stick(player=1)`.
Typed text is `typed_text`, with the shift, the keyboard layout, and
any input method already applied.

**Actions** name what the player does, such as "jump", rather than the
key that does it. Bind them with `bind`, `bind_axis`, and
`bind_vector`, and read them with the press calls, `axis`, and
`vector`.

Held keys and buttons persist from frame to frame, and the edges, the
movement, the wheel, the typed text, and the events clear.

Implements `Deinitable`, `Movable`.

## Constants

- `GAMEPAD_STICK_DEAD_ZONE = _GamepadState.STICK_DEAD_ZONE`: How far a gamepad's stick moves before it reads anything, as a fraction of full tilt. A resting stick sits up to about a quarter of the way off centre on a worn pad; 0.2 hides that on most without making small moves sluggish.
- `GAMEPAD_TRIGGER_PRESS = _GamepadState.TRIGGER_PRESS`: How far a gamepad's trigger is pulled before it reads as its button down.
- `GAMEPAD_TRIGGER_RELEASE = _GamepadState.TRIGGER_RELEASE`: How far a trigger falls back before its button reads up again: below `GAMEPAD_TRIGGER_PRESS`, so a pull resting near the line stays one press.

## Methods

### `keyboard_key`

```mojo
@staticmethod
def keyboard_key() -> Key
```

The most recent key pressed (`Key.NONE` before any). Kept until the next press; auto-repeat of a held key does not count as one.

### `typed_text`

```mojo
@staticmethod
def typed_text() -> String
```

The text typed this frame, UTF-8, as characters rather than keys: the shift, the keyboard layout, and any input method already applied. Empty on most frames, several characters when typing outpaces the frame rate. A windowed run takes typed text while `is_text_input_enabled()`, or while a `TextField` has focus.

### `mouse_position`

```mojo
@staticmethod
def mouse_position() -> Point
```

Where the pointer is, in screen space: origin at the centre, y up. It doesn't follow the camera, since the loop reads a frame's events before the `Canvas` exists. Convert it with `camera.to_world`, or `canvas.to_local` for the frame a shape is drawn in.

### `mouse_button`

```mojo
@staticmethod
def mouse_button() -> Mouse
```

The most recent mouse button pressed (`Mouse.NONE` before any). Kept until the next press.

### `mouse_movement`

```mojo
@staticmethod
def mouse_movement() -> Vector
```

How far the pointer moved this frame, in screen units, y up: zero on a frame it stayed still. It keeps counting where `mouse_position` stops (at the screen's edge, and while the pointer is locked with `lock_mouse()`), so it is what a first-person camera or an endless drag turns by.

### `mouse_wheel`

```mojo
@staticmethod
def mouse_wheel() -> Vector
```

This frame's scroll, zero on a frame without any.

### `mouse_press_position`

```mojo
@staticmethod
def mouse_press_position() -> Point
```

Where the most recent mouse press happened, in screen space. Captured from the press itself, so a move later in the same frame doesn't overwrite where a click started, and kept until the next press, so a drag is `mouse_position - mouse_press_position` for as long as the button is down.

### `is_pressed`

```mojo
@staticmethod
def is_pressed(key: Key) -> Bool
```

Whether `key` is held right now: true every frame it stays down.

```mojo
@staticmethod
def is_pressed(button: Mouse) -> Bool
```

Whether the mouse's `button` is held right now.

```mojo
@staticmethod
def is_pressed(button: Gamepad, *, player: Int = Int(0)) -> Bool
```

Whether player `player`'s gamepad holds `button` right now. A slot no pad holds reads as nothing down. A negative `player` stops the program.

```mojo
@staticmethod
def is_pressed(action: Action, *, player: Int = Int(0)) -> Bool
```

Whether one of player `player`'s bindings of `action` is held right now: true every frame it stays down. An action never bound, or bound as an axis or a vector, stops the program.

### `just_pressed`

```mojo
@staticmethod
def just_pressed(key: Key) -> Bool
```

Whether `key` went down this frame: true once per press.

```mojo
@staticmethod
def just_pressed(button: Mouse) -> Bool
```

Whether the mouse's `button` went down this frame: true once per click. `mouse_press_position` is where it happened.

```mojo
@staticmethod
def just_pressed(button: Gamepad, *, player: Int = Int(0)) -> Bool
```

Whether `button` went down on player `player`'s gamepad this frame: true once per press. A negative `player` stops the program.

```mojo
@staticmethod
def just_pressed(action: Action, *, player: Int = Int(0)) -> Bool
```

Whether player `player`'s `action` started this frame: true once, however many of its bindings went down. An action never bound, or bound as an axis or a vector, stops the program.

### `just_released`

```mojo
@staticmethod
def just_released(key: Key) -> Bool
```

Whether `key` came up this frame: true once per release.

```mojo
@staticmethod
def just_released(button: Mouse) -> Bool
```

Whether the mouse's `button` came up this frame: true once.

```mojo
@staticmethod
def just_released(button: Gamepad, *, player: Int = Int(0)) -> Bool
```

Whether `button` came up on player `player`'s gamepad this frame: true once per release. A negative `player` stops the program.

```mojo
@staticmethod
def just_released(action: Action, *, player: Int = Int(0)) -> Bool
```

Whether player `player`'s `action` ended this frame: the last of its held bindings came up. An action never bound, or bound as an axis or a vector, stops the program.

### `just_typed`

```mojo
@staticmethod
def just_typed(key: Key) -> Bool
```

Whether `key` went down or auto-repeated this frame: true once per press, then at the system's repeat rate while held, so an editing key such as Backspace keeps acting.

### `keyboard_events`

```mojo
@staticmethod
def keyboard_events() -> ref[ImmUntrackedOrigin] List[KeyboardEvent]
```

This frame's keyboard events, in the order they came: every press, repeat, and release, and the text typed, each with its time. Empty on a frame nothing happened.

The presses say where the frame ended; the events keep what they
lose. Down, up, and down again in one frame are two `PRESS`es,
though `just_pressed` is true once, and two keys pressed in the
same frame come in the order they went down.

### `mouse_events`

```mojo
@staticmethod
def mouse_events() -> ref[ImmUntrackedOrigin] List[MouseEvent]
```

This frame's mouse events, in the order they came: every move, press, release, and scroll, each with the pointer's position and its time. Empty on a frame nothing happened.

The readings say where the frame ended; the events keep what they
lose. Three moves in a frame are three `MOVE`s, though
`mouse_position` holds only the last, and two clicks in one frame
are two `PRESS`es, each where it happened.

### `gamepad_events`

```mojo
@staticmethod
def gamepad_events(
    *,
    player: Int = Int(0),
) -> ref[ImmUntrackedOrigin] List[GamepadEvent]
```

This frame's events for player `player`'s gamepad, in the order they came: every press, release, and axis move, each with its time. Empty on a frame nothing happened.

A button tapped twice in one frame is two `PRESS`es, though
`just_pressed` is true once, and an `AXIS` event holds the reading
before the dead zone. A negative `player` stops the program.

### `is_gamepad_connected`

```mojo
@staticmethod
def is_gamepad_connected(*, player: Int = Int(0)) -> Bool
```

Whether a gamepad is in player `player`'s slot.

Each pad takes the lowest free slot as it connects and keeps it until
it disconnects, so unplugging player one leaves player two where
they were. A slot no pad holds reads all zero and nothing down, so a
program can read player two's pad before one is plugged in. A
negative `player` stops the program.

### `gamepad_just_connected`

```mojo
@staticmethod
def gamepad_just_connected(*, player: Int = Int(0)) -> Bool
```

Whether a gamepad arrived in player `player`'s slot this frame: the frame to show "Player 2 joined". A negative `player` stops the program.

### `gamepad_just_disconnected`

```mojo
@staticmethod
def gamepad_just_disconnected(*, player: Int = Int(0)) -> Bool
```

Whether the gamepad left player `player`'s slot this frame: the frame to pause. Its `gamepad_name` stays for the frame, so a message can say which pad left. A negative `player` stops the program.

### `gamepad_name`

```mojo
@staticmethod
def gamepad_name(*, player: Int = Int(0)) -> String
```

The product name of player `player`'s gamepad, such as "Xbox Series X Controller": for showing, not for telling layouts apart. Empty when the pad reports none, or no pad is there. A negative `player` stops the program.

### `gamepad_left_stick`

```mojo
@staticmethod
def gamepad_left_stick(*, player: Int = Int(0)) -> Vector
```

Where the left stick of player `player`'s gamepad points: y up, inside the unit circle, so `position += Input.gamepad_left_stick() * speed * Time.delta()` moves at `speed` at full tilt and never faster on a diagonal. A radial dead zone of `GAMEPAD_STICK_DEAD_ZONE` is cut out and the rest stretched, so a resting stick reads exactly `Vector.ZERO` and still eases up from zero past it. A negative `player` stops the program.

### `gamepad_right_stick`

```mojo
@staticmethod
def gamepad_right_stick(*, player: Int = Int(0)) -> Vector
```

Where the right stick of player `player`'s gamepad points, as `gamepad_left_stick` reads the left. A negative `player` stops the program.

### `gamepad_left_trigger`

```mojo
@staticmethod
def gamepad_left_trigger(*, player: Int = Int(0)) -> Float64
```

How far the left trigger of player `player`'s gamepad is pulled, from 0 (released) to 1. A trigger is also a button, `Gamepad.LEFT_TRIGGER`, down from `GAMEPAD_TRIGGER_PRESS` and up again below `GAMEPAD_TRIGGER_RELEASE`. A negative `player` stops the program.

### `gamepad_right_trigger`

```mojo
@staticmethod
def gamepad_right_trigger(*, player: Int = Int(0)) -> Float64
```

How far the right trigger of player `player`'s gamepad is pulled, from 0 (released) to 1, as `gamepad_left_trigger` reads the left. A negative `player` stops the program.

### `gamepad_button`

```mojo
@staticmethod
def gamepad_button(*, player: Int = Int(0)) -> Gamepad
```

The most recent button pressed on player `player`'s gamepad (`Gamepad.NONE` before any). Kept until the next press. A negative `player` stops the program.

### `rumble`

```mojo
@staticmethod
def rumble(
    seconds: Number,
    low_frequency: Number = 1,
    high_frequency: Number = 1,
    *,
    player: Int = Int(0),
)
```

Shake player `player`'s gamepad for `seconds`.

Most pads have two motors: `low_frequency` is the heavy one, a thud
or an engine, and `high_frequency` the light buzz; each is 0 (off) to
1 (full). Both at full by default, so `Input.rumble(0.2)` is
a short jolt. A new rumble replaces the one running, so
`Input.rumble(0, 0, 0)` stops it early. Sent after `update`
returns; a pad without motors, an empty slot, and a headless run
ignore it. A negative `player` stops the program.

### `bind`

```mojo
@staticmethod
def bind(action: Action, *bindings: Binding, *, player: Int = Int(0))
```

Bind each of `bindings` to player `player`'s `action`, beside any it already has, to read it with `is_pressed`, `just_pressed`, and `just_released`. A binding it already has is not added twice.

```mojo
# In `__init__`:
Input.bind("jump", Key.SPACE, Key.W, Gamepad.SOUTH)

# In `update`:
if Input.just_pressed("jump"):
    self.jump()
```

An action is read as a device is: `is_pressed` is true every frame one
of its bindings is held, and `just_pressed` and `just_released`
report the action starting and ending in this frame. Its bindings
merge, so pressing Space while W already holds "jump" is not a
second press. Of key bindings on the same key, only those needing
the most modifiers count, so Ctrl+S held doesn't also read as S.

The loop reads the bindings once a frame, before `update`, so an
action bound or unbound during `update` reads its new bindings from
the next frame. A gamepad binding reads player `player`'s pad; a key
or mouse button reads the keyboard or the mouse, whichever player
it is bound for.

Every player starts with the built-in actions (see `Action`):
player 0's with their keys, such as `Action.FULLSCREEN` on F11 and
Alt+Enter, and every player's with their gamepad buttons, such as
`Action.UI_ACCEPT` on the south button.

Reading an action that was never bound stops the program, naming
it, so a mistyped name is caught at once rather than reading as
never pressed. So does reading an action in a way it isn't bound
for, such as `is_pressed` on a vector, binding an action in another way
than it is bound already, and a negative `player`.

### `bind_axis`

```mojo
@staticmethod
def bind_axis(
    action: Action,
    *,
    negative: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    positive: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    gamepad_axis: Optional[GamepadAxis] = None,
    player: Int = Int(0),
)
```

Bind player `player`'s `action` as an axis, read with `axis` as a number from -1 to 1: `negative` held reads -1, `positive` held reads 1, and `gamepad_axis` adds how far a stick is pushed or a trigger pulled. Each is optional, and a call adds to what `action` already has, so a second call binds more keys. An action bound as buttons or a vector stops the program: unbind it first. So does a built-in action, which is always bound as buttons.

```mojo
# In `__init__`: Q and E, or the right stick's sideways push, turn.
Input.bind_axis(
    "turn", negative=Key.Q, positive=Key.E, gamepad_axis=GamepadAxis.RIGHT_X
)
```

### `bind_vector`

```mojo
@staticmethod
def bind_vector(
    action: Action,
    *,
    left: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    right: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    down: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    up: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    stick: Optional[Stick] = None,
    player: Int = Int(0),
)
```

Bind player `player`'s `action` as a vector, read with `vector` as a `Vector` inside the unit circle: each of `left`, `right`, `down`, and `up` held pulls it that way, and `stick` adds where that stick points. Each is optional, and a call adds to what `action` already has, so a second call binds the arrows beside WASD. An action bound as buttons or an axis stops the program: unbind it first. So does a built-in action, which is always bound as buttons.

```mojo
# In `__init__`: WASD, the arrows or the left stick move.
Input.bind_vector(
    "move", left=Key.A, right=Key.D, down=Key.S, up=Key.W, stick=Stick.LEFT
)
Input.bind_vector(
    "move", left=Key.LEFT, right=Key.RIGHT, down=Key.DOWN, up=Key.UP
)
```

### `unbind`

```mojo
@staticmethod
def unbind(action: Action, *, player: Int = Int(0))
```

Remove every binding from player `player`'s `action`, which then reads as never down, or as zero. Binding it again starts from none, in any way (a built-in action only as buttons), which is how a program changes an action's keys.

```mojo
# In `__init__`: the jump key, read from a settings file.
Input.unbind("jump")
Input.bind("jump", Key.from_name(name).or_else(Key.SPACE))
```

### `bindings`

```mojo
@staticmethod
def bindings(action: Action, *, player: Int = Int(0)) -> List[Binding]
```

The keys and buttons bound to player `player`'s `action`, in the order they were bound; empty for an action that was never bound. A stick or a gamepad axis is not a `Binding`, so it isn't listed.

### `axis`

```mojo
@staticmethod
def axis(action: Action, *, player: Int = Int(0)) -> Float64
```

The axis player `player`'s `action` reads this frame, from -1 to 1: the keys held and the gamepad axes added up, and capped at -1 and 1. Opposite keys held together cancel out. An action never bound, or not bound as an axis, stops the program.

### `vector`

```mojo
@staticmethod
def vector(action: Action, *, player: Int = Int(0)) -> Vector
```

The vector player `player`'s `action` reads this frame: the keys held and the sticks added up, and shortened to a magnitude of 1 if longer, so two keys held on a diagonal move no faster than one. Use it as a velocity's direction: `position + Input.vector("move") * speed * delta`. An action never bound, or not bound as a vector, stops the program.

### `is_mouse_locked`

```mojo
@staticmethod
def is_mouse_locked() -> Bool
```

Whether the program has asked to lock the mouse pointer. Starts off and reads back as soon as `set_mouse_locked` returns. The loop applies the request to the window with the frame it was made in.

### `set_mouse_locked`

```mojo
@staticmethod
def set_mouse_locked(enabled: Bool)
```

Lock the pointer to the window, for a first-person camera or an endless drag: it is hidden and held in place, and the mouse reports only `mouse_movement`, which keeps counting where a free pointer would stop at the screen's edge. `False` lets it go.

Applied with the frame it is set in. Unlock it for a pause menu,
where the pointer is needed again. A headless run, and a video
driver without a pointer, ignore it. For a fixed choice,
`lock_mouse()` and `unlock_mouse()` read better.

### `lock_mouse`

```mojo
@staticmethod
def lock_mouse()
```

Lock the pointer to the window: it is hidden and held in place, and the mouse reports only `mouse_movement`. Applied with the frame it is set in. See `set_mouse_locked`.

### `unlock_mouse`

```mojo
@staticmethod
def unlock_mouse()
```

Let the pointer go again, as it is by default: shown, and free to leave the window. Applied with the frame it is set in.

### `is_text_input_enabled`

```mojo
@staticmethod
def is_text_input_enabled() -> Bool
```

Whether the window is asked to take typed text. Starts off.

### `set_text_input_enabled`

```mojo
@staticmethod
def set_text_input_enabled(enabled: Bool)
```

Take typed text, or stop.

Off by default. Switch it on to read `typed_text` in a windowed run.
A `TextField` with focus takes typed text whatever this says, and
leaves it as the program set it when focus moves away. While text
input is on, the system may show an input method's composition
window or an on-screen keyboard.

Applied with the frame it is set in. A headless run ignores it:
there, text is whatever the program feeds in. For a fixed choice,
`enable_text_input()` and `disable_text_input()` read better.

### `enable_text_input`

```mojo
@staticmethod
def enable_text_input()
```

Take typed text, to read `typed_text` in a windowed run. Applied with the frame it is set in. See `set_text_input_enabled`.

### `disable_text_input`

```mojo
@staticmethod
def disable_text_input()
```

Stop taking typed text, as by default. A `TextField` with focus still takes it. Applied with the frame it is set in.

### `clipboard`

```mojo
@staticmethod
def clipboard() -> String
```

The system clipboard's text, empty when it holds none.

Read as it changes, so this costs nothing and is the same all frame:
another program's copy shows from the next frame. A headless run has
a clipboard of its own, empty to start.

### `set_clipboard`

```mojo
@staticmethod
def set_clipboard(text: String)
```

Put `text` on the system clipboard, for pasting anywhere.

Reads back at once; the windowed loops hand it to the system with
the frame it is set in.
