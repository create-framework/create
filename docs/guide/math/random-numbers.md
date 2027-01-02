# Random numbers

Random numbers make a program less predictable: where the stars are scattered, which enemy appears
next, how far a spark flies. This page explains how to get random numbers from a `Random`, how to
pick from a list, shuffle it, and point in a random direction, how to get numbers that cluster
around an average, and how a seed makes the same "random" numbers come out every time, when you want
them to. For values that vary randomly but smoothly, such as the height of rolling hills, see
[Noise](noise.md).

## Getting random numbers

Make a `Random` once, keep it as a field, and ask it for numbers whenever you need them:

```mojo
# In `__init__`, building the `random` field:
var random = Random()

# In `update`:
var x = self.random.float(-100, 100)  # a decimal number from -100 up to 100
var face = self.random.int(1, 7)  # a whole number from 1 to 6, like a die
if self.random.bool():  # True half of the time
    self.spawn_enemy()
```

| Call | Gives |
|---|---|
| `float()` | A decimal number from 0 up to, but never quite reaching, 1 |
| `float(low, high)` | A decimal number from `low` up to, but never quite reaching, `high` |
| `int(low, high)` | A whole number from `low` up to `high - 1` |
| `bool()` | `True` or `False`, each half of the time |
| `bool(chance)` | `True` with the given chance, from 0 (never) to 1 (always) |
| `gaussian(mean, deviation)` | A decimal number near `mean`, on a bell curve; see [Numbers that cluster](#numbers-that-cluster) |

`int` leaves out `high` itself, as `range` does, so `random.int(0, len(items))` always picks a valid
position in a list. So `high` must be more than `low`, or there is nothing to pick from:
`random.int(5, 5)` stops the program, naming the line that called it. `float` takes a `high` equal
to `low`, and then gives `low`.

Every call gives a new number, unrelated to the one before. To make something happen with a given
chance, pass the chance to `bool`: `if random.bool(0.1):` is true one time in ten, and
`random.bool(0.75)` three times in four. A chance below 0 or above 1 stops the program. So for one
you calculate that could go past 1, such as `rate * app.time.delta` after a slow frame, keep it in
range with `clamp(chance, 0, 1)`.

## Lists and directions

A `Random` also picks from a list, shuffles one, and points in a random direction:

| Call | Does |
|---|---|
| `choice(items)` | Gives one of `items`, each as likely as the others |
| `shuffle(items)` | Puts `items` in a random order, as a dealer shuffles a deck of cards |
| `direction()` | Gives a `Vector` of magnitude 1, pointing any way, every direction as likely as the others |
| `direction(magnitude)` | The same, of `magnitude` |

```mojo
# In `update`, with `random` and `sparks` fields, and a `colors: List[Color]` field:
var tint = self.random.choice(self.colors)  # one of the program's colours
var velocity = self.random.direction(200)  # 200 units a second, any way
```

`choice` gives a copy of the item. An empty list stops the program, since there is nothing to
choose. `shuffle` changes the list it is given rather than returning a new one, so shuffle a deck
once and deal from the top:

```mojo
# In `__init__`, building the `deck` field: the numbers 1 to 10 in a random order.
var deck = List[Int]()
for card in range(1, 11):
    deck.append(card)
random.shuffle(deck)
```

Shuffling is the way to pick several different items: shuffle the list and take as many as you need
from the front. Calling `choice` again and again can give the same item twice.

`direction` points every way as often as every other, which is what a burst of sparks or a wandering
creature needs. Picking `Vector(random.float(-1, 1), random.float(-1, 1))` instead would point
towards the corners of a square more often than along its sides, and the vectors would be of
different lengths.

## Numbers that cluster

Every number `float(low, high)` gives is as likely as every other, so a hundred of them spread
evenly from `low` to `high`. Many things in the world aren't like that. People's heights, where
arrows land around a target, or how long a spark lives: most are close to an average, fewer are far
from it, and very few are a long way off. Counted up, they make a **bell curve**, tall in the middle
and falling away on both sides. It is also called the *normal* or *Gaussian* distribution, after the
mathematician Carl Friedrich Gauss.

`random.gaussian(mean, deviation)` gives numbers on a bell curve:

- **`mean`** is the middle of the curve, the average the numbers cluster around.
- **`deviation`** (the *standard deviation*) is how widely they spread. About two numbers in three
  land within one `deviation` of the `mean`, about 19 in 20 within two, and almost all within three.
  There is no hard limit, though: once in a long while a number lands further out still. A
  `deviation` below 0 stops the program.

`random.gaussian()`, with no arguments, has a `mean` of 0 and a `deviation` of 1.

```mojo
# In `update`, with `random` and `sparks` fields: a burst of sparks around the mouse.
if app.input.just_pressed(Mouse.LEFT):
    for _ in range(50):
        var offset = Vector(self.random.gaussian(0, 20), self.random.gaussian(0, 20))
        self.sparks.append(app.input.mouse_position + offset)  # most within 20 units, a few further
```

The sparks gather thickly at the mouse and thin out towards the edges, where `float(-40, 40)` would
fill a square evenly with a hard edge.

## Seeds

The numbers a `Random` gives aren't truly random: they are worked out, one after another, from a
starting number called the **seed**. The same seed always gives the same numbers in the same order.
`Random()` takes its seed from the clock, so the numbers differ every time the program runs.
`Random(seed)` takes one you choose, so the numbers come out the same every run:

```mojo
# In `__init__`: the same 60 stars, in the same places, every time the program runs.
var random = Random(7)
var stars = List[Point]()
for _ in range(60):
    stars.append(Point(random.float(-640, 640), random.float(0, 360)))
```

A fixed seed is useful when a random result should be repeatable: a level generated from a seed the
player can share, a test that must see the same numbers every time, or a picture you want to draw
again exactly. A seed is a whole number, an `Int`, and any one will do.

`random.seed()` gives back the seed a `Random` started from, even one taken from the clock. So a
program can draw something new every time, and still show the seed of a result worth keeping.

## One `Random`, kept

Each call moves a `Random` on to its next number, so a `Random` can't be copied, only moved: a copy
would give the same numbers as the original. Keep one as a field and take every number from it. With
a fixed seed this matters most: a new `Random(7)` made each frame would give the same first number
every frame.
