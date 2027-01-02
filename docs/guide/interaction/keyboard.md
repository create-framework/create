# Keyboard

`app.input` tells a program which keys are held, and which went down or came up this frame. This
page explains how keys are named, and why. Reading what the player types, as text, is a separate
job, explained in [Typing](typing.md). What every device has in common (`is_pressed`,
`just_pressed`, and `just_released`) is in [Input](input.md#held-pressed-and-released).

## Reading keys

`app.input.is_pressed(key)` is true while a key is held, and `just_pressed(key)` and
`just_released(key)` only in the frame it goes down or comes up:

```mojo
# In `update`: walk while an arrow is held, jump once per press of Space.
var step = 200 * app.time.delta
if app.input.is_pressed(Key.LEFT):
    self.position = self.position - Vector(step, 0)
if app.input.is_pressed(Key.RIGHT):
    self.position = self.position + Vector(step, 0)
if app.input.just_pressed(Key.SPACE):
    self.jump()
```

`app.input.keyboard_key()` is the most recently pressed key, or `Key.NONE` before any.

## Every key, in order

`app.input.keyboard_events()` lists everything the keyboard did this frame, in the order it came
(see [Every event, in order](input.md#every-event-in-order)). Each item is a `KeyboardEvent`, and
its methods ask what happened:

| Method | What happened | Fields that are set |
|---|---|---|
| `event.is_press()` | A key went down | `key` |
| `event.is_repeat()` | A held key repeated, at the system's repeat rate | `key` |
| `event.is_release()` | A key came up | `key` |
| `event.is_text()` | Text was typed (see [Typing](typing.md)) | `text` |

Every event also has `ctrl`, `shift`, `alt`, and `super_key`, which say whether each modifier was
held at the time, and its `time`. `is_press`, `is_repeat`, and `is_release` ask about any key, or
about one when you name it: `event.is_press(Key.SPACE)`, or `event.is_press(Key.Z, by_label=True)`
for [the key with that label](#keys-by-label). `is_press` is false for a repeat. A key tapped twice
within one frame is two presses, though `just_pressed` is true only once:

```mojo
# In `update`: fire once for every tap of Space, however fast they come.
for event in app.input.keyboard_events():
    if event.is_press(Key.SPACE):
        self.fire()
```

## Keys by position

A `Key` names a key **by where it sits**, not by the letter printed on it. Each constant names the
key in that place on a US keyboard, so `Key.W` is the key above `S` on every keyboard, even a French
one, where that key is labelled Z. This is what games want: movement on W, A, S, and D lands under
the same fingers whatever keyboard the player has.

Because a `Key` is a place on the keyboard, it never tells you which character the player meant to
type. With [text input enabled](typing.md#enabling-text-input), read characters from
`app.input.typed_text`. It includes the effects of Shift, the keyboard layout, and the input method.

One key has no place on a US keyboard: `Key.NON_US_BACKSLASH` is the extra key between the left
Shift and `Z` on most European keyboards.

## Keys by label

People know a shortcut by its letter: Ctrl+Z undoes, wherever the keyboard has Z. Pass
`by_label=True` to ask for the key **labelled** Z on the player's keyboard, instead of the key where
a US keyboard has it:

```mojo
# In `__init__`: Ctrl+Z undoes, on any keyboard.
app.input.bind("undo", Binding(Key.Z, ctrl=True, by_label=True))

# In `update`: M opens the map, on any keyboard.
if app.input.just_pressed(Key.M, by_label=True):
    self.open_map()
```

`is_pressed`, `just_pressed`, `just_released`, and `just_typed` take `by_label` with a `Key`, and so
do a [`Binding`](actions.md#shortcuts-with-modifiers) and an event's `is_press`, `is_repeat`, and
`is_release`.

- **Use it for every letter shortcut with Ctrl, Alt, or Super.** On a US keyboard it makes no
  difference, so a shortcut that lacks it seems right until someone with another keyboard tries it.
- **Keep movement by position, and don't mix plain letters by label with it.** On a French keyboard,
  the key labelled Q is where a US keyboard has A. A game that walks left on `Key.A` and quits on
  `Key.Q` by label would do both at once there. Give such a game all its plain letters by position.
- **Prefer letters to punctuation.** Some keyboards have no key for a punctuation mark: on a German
  one, `/` is typed with Shift+7, so no key is `Key.SLASH` by label.
- **A key without a character on it,** such as `Key.UP`, `Key.F1`, or a key of the numeric keypad,
  is the same key by label as by position.

## The numeric keypad

The keypad's keys have names of their own, starting with `NUMPAD_`: `Key.NUMPAD_EIGHT` is the
keypad's 8, and `Key.EIGHT` the one above the letters. They are the same keys whether Num Lock is on
or off, so a game can use them to move in eight directions:

```mojo
# In `update`: walk up on the keypad's 8, and up and to the right on its 9.
var step = 200 * app.time.delta
if app.input.is_pressed(Key.NUMPAD_EIGHT):
    self.position = self.position + Vector(0, step)
if app.input.is_pressed(Key.NUMPAD_NINE):
    self.position = self.position + Vector(step, step)
```

`Key.NUMPAD_ENTER` is likewise a different key from `Key.ENTER`, so check both if either should do,
as a text field and a `UI`'s focused button do. To read a number the player types, on the keypad or
the main row, use [`typed_text`](typing.md) instead.

## Modifier keys

`Key.CTRL`, `Key.SHIFT`, `Key.ALT`, and `Key.SUPER` match the key on either side of the keyboard, so
`is_pressed(Key.SHIFT)` is true while either Shift is held. `just_pressed(Key.SHIFT)` is true when
the first of the two goes down, and `just_released(Key.SHIFT)` when the last comes up. An event's
`is_press(Key.SHIFT)` is true for each side that goes down, and its `key` says which. To tell the
two sides apart, use `LEFT_SHIFT` and `RIGHT_SHIFT`, and likewise for the others. (`SUPER` is the
Windows key on a PC and Command on a Mac.)

## Key bindings

`Key.from_name(name)` turns a name into a key. The names are those of the constants, in upper or
lower case, such as `"a"`, `"up"`, `"page_up"`, `"left_ctrl"`, or `"numpad_eight"`, and a single
character names the key that types it on a US keyboard, such as `"/"` or `"7"`. This lets a program
keep its controls in a settings file the player can edit. A name that isn't a key gives `None`, so a
mistyped setting can fall back to a default. `key.name()` gives the name back, in lower case, to
save:

```mojo
# In `__init__`: the jump key, read from a settings file, Space if it isn't a key.
var settings = JSON.load("settings.json")
var jump_key = Key.from_name(settings["jump"].string()).or_else(Key.SPACE)
```

**To show a key, use `app.input.label(key)`:** what the player's keyboard prints on it. On a French
keyboard, `Key.W` is the key labelled Z, so a prompt that says "Press W" would name the wrong key:

```mojo
# In `update`: "Press E to open", with the right letter on any keyboard.
canvas.text("Press " + app.input.label(Key.E) + " to open", (0, 0))
```

A key without a character on it is called by its name, such as `"Page Up"`. The labels change as
soon as the player switches to another layout. A headless run has a US keyboard.

To bind the key to what it does, so the program reads "jump" rather than the key, and for names with
modifiers such as `"ctrl+s"`, see [Actions](actions.md#changing-the-controls).
