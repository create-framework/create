# Gamepads

Create reads game controllers, such as Xbox and PlayStation pads, for one player or several. This
page explains how pads are numbered, how to read their sticks, triggers, and buttons, and how to
make one rumble. What every device has in common (`is_pressed`, `just_pressed`, and `just_released`)
is in [Input](input.md#held-pressed-and-released).

## Reading a pad

Every reading of a pad starts with `gamepad_`, and takes the player whose pad to read as `player=`.
Without it, it reads player 0's (players are numbered from 0, and a negative `player` stops the
program). A gamepad button is read with the same calls as a key, with `player=` too:

```mojo
# In `update`:
var stick = app.input.gamepad_left_stick()
self.position = self.position + stick * 300 * app.time.delta
if app.input.just_pressed(Gamepad.SOUTH):  # Xbox A, PlayStation Cross
    app.input.rumble(0.2)
if app.input.just_pressed(Gamepad.SOUTH, player=1):  # the second player's pad
    self.second_player_jumps()
```

## Players and connecting

A pad takes the lowest free player number when it connects, and keeps it until it disconnects. So
the first pad plugged in is player 0, the second player 1, and if player 0's pad is unplugged, the
next pad to connect takes its place.

A player with no pad reads `is_gamepad_connected(player=…)` as `False`, with every stick, trigger,
and button at zero, so a program can read any player without checking first: an empty slot does
nothing. `gamepad_just_connected` and `gamepad_just_disconnected` are true only in the frame the pad
connects or disconnects, as `just_pressed` and `just_released` are for a button. Use them for a
"controller disconnected" message, for example. `gamepad_name` is the pad's name as the system
reports it, and still holds it in the frame the pad disconnects.

`gamepad_players()` lists the players who have a pad, from the lowest:

```mojo
# In `update`: move each player who has a pad.
for player in app.input.gamepad_players():
    var stick = app.input.gamepad_left_stick(player=player)
    self.positions[player] = self.positions[player] + stick * 300 * app.time.delta
```

**Pass `player=None` to read every pad as one,** for a game with a single player, who may pick up
any of the pads, or a title screen that anyone can start. A button is down if it is down on any pad,
and a stick or a trigger is the one pushed or pulled furthest:

```mojo
# In `update`: anyone can start the game.
if app.input.just_pressed(Gamepad.START, player=None):
    self.start_game()
```

What belongs to one pad needs a player: `gamepad_name`, `gamepad_button`, `gamepad_events`, and
`rumble`.

## Sticks

The sticks, `gamepad_left_stick` and `gamepad_right_stick`, are `Vector`s, with **y increasing
upwards** like everything else in Create, and never longer than 1: pushed fully in any direction, a
stick's length is 1.

A stick at rest seldom sits exactly at its centre, which would make a character drift on its own. So
a small dead zone round the centre (`Input.GAMEPAD_STICK_DEAD_ZONE`, the inner 0.2 of the way out)
reads as zero. Past it, the reading starts again from zero and still reaches 1 at the rim, so a
slight push gives a slight value rather than a jump. `app.input.set_gamepad_stick_dead_zone(0.1)`
sets another for every pad, such as from a slider on a settings screen: a smaller one for fine
aiming, or a larger one for a worn pad that drifts.

`gamepad_stick(Stick.LEFT)` and `gamepad_stick(Stick.RIGHT)` read the same two sticks by value, for
a program that lets the player choose which one to aim with.

To read a stick together with keys, so a player can move with either, bind both to one action (see
[Axes and vectors](actions.md#axes-and-vectors)).

## Triggers

The triggers, `gamepad_left_trigger` and `gamepad_right_trigger`, run from 0 (released) to 1 (pulled
fully), for an accelerator that can be pressed partway.

Each trigger is also a button, `Gamepad.LEFT_TRIGGER` and `RIGHT_TRIGGER`, for when only "pulled or
not" matters. It goes down once pulled past `Input.GAMEPAD_TRIGGER_PRESS` (0.5), and only comes up
again once released below `Input.GAMEPAD_TRIGGER_RELEASE` (0.4). The gap between the two keeps a
trigger held near halfway from flickering between down and up, so
`app.input.just_pressed(Gamepad.RIGHT_TRIGGER)` fires exactly once per pull. A trigger still pulled
when the window loses focus comes up, as every button does, and only goes down again once the player
releases it and pulls it again.

## Buttons

The face buttons are named by **position**, because their labels differ from one brand of pad to the
next: `SOUTH` is the bottom button (A on an Xbox pad, Cross on a PlayStation pad), and `EAST`,
`WEST`, and `NORTH` are the others. So the same code works on every pad, as `Key` does on every
keyboard.

The other buttons are named for what they are:

- the d-pad: `DPAD_UP`, `DPAD_DOWN`, `DPAD_LEFT`, and `DPAD_RIGHT`;
- the shoulder buttons above the triggers: `LEFT_SHOULDER` and `RIGHT_SHOULDER`;
- the sticks, which click when pressed in: `LEFT_STICK` and `RIGHT_STICK`;
- the buttons in the middle: `START`, `BACK`, and `GUIDE` (the button with the brand's logo).

`app.input.gamepad_button()` is the most recently pressed button, or `Gamepad.NONE` before any.

## Every press and move, in order

`app.input.gamepad_events()` lists everything the pad did this frame, in the order it came (see
[Every event, in order](input.md#every-event-in-order)). Each item is a `GamepadEvent`, and its
methods ask what happened:

| Method | What happened | Fields that are set |
|---|---|---|
| `event.is_press()` | A button went down | `button` |
| `event.is_release()` | A button came up | `button` |
| `event.is_axis()` | A stick or a trigger moved | `axis`, `value` |
| `event.is_connect()` | The pad connected | None |
| `event.is_disconnect()` | The pad disconnected | None |

Every event also has its `time`. `is_press` and `is_release` ask about any button, or about one when
you name it: `event.is_press(Gamepad.SOUTH)`. A button tapped twice within one frame is two presses,
though `just_pressed` is true only once:

```mojo
# In `update`: count every tap of the south button.
for event in app.input.gamepad_events():
    if event.is_press(Gamepad.SOUTH):
        self.taps += 1
```

When a stick or a trigger moves, the event's `axis` says which axis it was, a `GamepadAxis`:
`LEFT_X`, `LEFT_Y`, `RIGHT_X`, and `RIGHT_Y` for the sticks, and `LEFT_TRIGGER` and `RIGHT_TRIGGER`.
Its `value` is where that axis moved to: from -1 to 1 for a stick, with y increasing upwards, and
from 0 to 1 for a trigger. It is the reading as the pad sent it, without the dead zone, so even a
slight move shows. A trigger pulled past `Input.GAMEPAD_TRIGGER_PRESS` gives its axis event, then a
press of its button.

## Rumble

`app.input.rumble(seconds)` makes player 0's pad rumble for that long. Optional `low_frequency=` and
`high_frequency=` set the strengths of the pad's heavy and light motors, from 0 to 1; both are full
by default. `player=` picks another pad. A new rumble replaces one that is still running, so
`app.input.rumble(0)` stops it. A negative `seconds` does the same.

It takes effect when `update` returns.

See [lib/examples/gamepads](../../../lib/examples/gamepads/main.mojo).
