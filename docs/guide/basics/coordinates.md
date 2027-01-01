# Coordinates

Every position in Create is a pair of numbers, an x and a y, and this page explains where those
numbers land on the screen. It explains Create's coordinate system, the difference between screen,
world, and local space, how the camera moves the view, how the size a program is written for is
fitted to a real window, and how many pixels the window draws it with.

## Create's coordinate system

Unlike Processing, Create uses the coordinate system of school maths: the origin is in the centre of
the screen, and y increases upwards and decreases downwards:

<p align="center">
    <img src="coordinates.svg" width="600" alt="The origin, (0, 0), at the centre of the screen, with x increasing to the right and y increasing upwards, and the screen's edges labelled left(), right(), top() and bottom().">
</p>

So on a screen `w` units wide and `h` units high, x runs from `-w/2` at the left edge to `w/2` at
the right, and y from `-h/2` at the bottom to `h/2` at the top. A few things follow from that:
`canvas.left()` and `canvas.bottom()` are negative, something falling has a negative y velocity, and
`rotate` turns counter-clockwise. Place things against the edges with `left()`, `right()`,
`bottom()`, and `top()`, rather than working them out from the width and height:

```mojo
from create import *


struct Corners(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas):
        pass

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.background(Color.WHITE)
        canvas.fill(Color.BLUE)
        canvas.circle((canvas.left() + 30, canvas.top() - 30), 20)  # top left
        canvas.circle((canvas.right() - 30, canvas.bottom() + 30), 20)  # bottom right
        canvas.rectangle((0, 0), 200, 100)  # centred on the origin


def main() raises:
    run[Corners]("Corners")
```

`canvas.width()` and `canvas.height()` are measured in units, not pixels (see [Design size and
autoscale](#design-size-and-autoscale)), and are `Float64`, since under `EXTEND` they can be
fractional. `canvas.bounds()` is the whole screen as a `Rectangle`, for `snapshot`, `clip`, or
`contains`.

**Every shape is positioned by its centre**, `Rectangle.position` included, as the rectangle above
shows. Text and images still appear the right way up, even though y increases upwards; they turn,
shear, and mirror only under `canvas.transform`, like everything else drawn.

## Screen, world, and local space

The same numbers can mean different places, depending on which **space** they are measured in. There
are three:

- **Screen space** is the screen as described above: the origin at its centre, y increasing upwards,
  and nothing moved by a camera. `canvas.left()` to `canvas.top()`, `app.input.mouse_position`, and
  `canvas.color_at` are all in screen space.
- **World space** is the space of a game's world, which a [camera](#the-camera) looks at. Once a
  `Camera` is set, drawing calls take world positions, and the camera decides which part of the
  world is on the screen. Without a camera, world space is the same as screen space.
  `camera.to_world(screen_point)` and `camera.to_screen(world_point)` convert between the two.
- **Local space** is the space inside a `canvas.transform` block, which the transform has moved,
  turned, or scaled, so a drawing call's numbers there land somewhere else on the screen (see [The
  canvas](../drawing/canvas.md#transforms-and-guards)). `canvas.to_local(screen_point)` and
  `canvas.to_screen(local_point)` convert between local and screen space, through the transform and
  the camera together.

## The camera

A camera shows part of a larger world, and moves over it, as a film camera follows an actor. It lets
a game's world be much bigger than the screen: the level is laid out once, in world coordinates, and
the camera decides which part of it the player sees.

Every canvas has a camera, `canvas.camera`, and draws through it: every render call, and every
transform block, is placed by it. Move it whenever you like, and what you draw after moves with it.
Unlike the transform, the camera lasts from one frame to the next, so a camera set up in `__init__`
holds until you move it.

A camera controls the view in three ways:

- **`position`** is the point of the world shown at the centre of the screen. Moving it moves the
  view: as the camera's position goes right, the world appears to slide left.
- **`zoom()`** is how much the world is magnified around that point. At 1, the default, one unit of
  the world is one unit on the screen. At 2, everything appears twice as big, so only half as much
  of the world fits across the screen; at 0.5, everything appears half as big, and twice as much
  fits. Set it with `canvas.camera.set_zoom(value)`. A zoom that is not more than 0 stops the
  program.
- **`rotation()`** is how far the view is turned about that point, in radians counter-clockwise (see
  [Angles](../math/angles.md)). Turning the view counter-clockwise makes the world appear to turn
  clockwise. Set it with `canvas.camera.set_rotation(radians)`.

```mojo
# In `__init__`: start zoomed in on the player.
canvas.camera = Camera(self.player.position, zoom=2)

# In `update`: a view that turns with a ship, so the ship always points up the screen.
canvas.camera.position = self.ship.position
canvas.camera.set_rotation(self.ship.heading - PI / 2)
```

### Following

A camera that follows the player is the commonest kind. Setting its position to the player's each
frame works, but the view then jerks with every sudden move. `follow` moves the camera part of the
way towards a target instead, so it trails smoothly behind: it catches up quickly when far away, and
gently as it closes in. It takes the time that passed, so it follows at the same pace at any frame
rate:

```mojo
# In `update`, with a `player` field that has a `position`:
canvas.camera.follow(self.player.position, app.time.delta)
```

How closely it follows is its `half_life`: the seconds the camera takes to close half the gap to the
target, 0.15 unless you give one. A smaller half-life follows more tightly, and a larger one more
lazily. Call `follow` once a frame: called twice, it moves twice as far.

A **dead zone** lets the player move about the middle of the screen without the camera moving at
all. Give `follow` a rectangle in screen space, and the camera holds still while the target is
inside it, and follows only once the target leaves, just far enough to bring it back to the edge:

```mojo
# In `update`: the camera moves only once the player leaves a box about the centre.
canvas.camera.follow(
    self.player.position,
    app.time.delta,
    dead_zone=Rectangle((0, 0), 300, 200),
)
```

To keep the player off-centre, for example lower on the screen so more of what is above shows,
follow a point beside the player rather than the player: `self.player.position - Vector(0, 150)`
keeps the player 150 units below the centre.

### Zooming about a point

`set_zoom` zooms about the centre of the screen. Given `about`, a point on the screen, it zooms
about that point instead, so the world under it stays where it is. Zooming about the mouse lets the
player zoom towards whatever they point at:

```mojo
# In `update`: the mouse wheel zooms in and out, towards the pointer.
var zoom = canvas.camera.zoom() * pow(1.15, app.input.mouse_wheel.y)
canvas.camera.set_zoom(clamp(zoom, 0.25, 4.0), about=app.input.mouse_position)
```

### What the camera sees

`canvas.view()` is the part of the world on screen, as a `Rectangle` in world coordinates, turned
when the camera is. Testing what you draw against it lets you skip what is off screen, which matters
in a large world full of things:

```mojo
# In `update`, with a `trees: List[Circle]` field:
var view = canvas.view()
for tree in self.trees:
    if view.intersects(tree):
        canvas.draw(tree)
```

`canvas.camera.keep_inside(world, canvas.bounds())` moves the camera the least it takes for the
screen never to show past the edges of `world`, a rectangle in world coordinates, such as a level's
extent. Where the world is smaller than the screen, it centres the screen on the world. Call it
after moving the camera:

```mojo
# In `update`, with a `level: Rectangle` field:
canvas.camera.follow(self.player.position, app.time.delta)
canvas.camera.keep_inside(self.level, canvas.bounds())
```

### Shake

`canvas.camera.shake(strength, seconds)` shakes the view, as from an explosion or a hard landing. It
starts `strength` screen units out and settles to nothing over `seconds`, on its own: you don't have
to update it. The shake is kept apart from the camera's position, so it doesn't fight `follow`, and
it runs on the run's time, so pausing the time holds it (see [Time](../motion/time.md)).

```mojo
# In `update`:
if self.player.hit:
    canvas.camera.shake(strength=8, seconds=0.3)
```

### Parallax

In a side-scrolling game, the background often moves more slowly than the world, as distant hills
do, which makes the scene look deep. `with canvas.parallax(factor):` draws its block as a layer that
moves `factor` times as far as the camera: 0 stays put, as a sky does, 0.5 moves half as far, and
more than 1 moves further than the world, as leaves in the foreground do:

```mojo
# In `update`:
with canvas.parallax(0.2):
    canvas.image(self.mountains, (0, 100))  # far away
with canvas.parallax(0.6):
    canvas.image(self.hills, (0, 0))  # nearer
canvas.image(self.level, (0, 0))  # the world itself
```

### The screen and the mouse

Some things should stay put on the screen while the camera moves, such as the score and a health
bar. Draw them inside `with canvas.overlay():`, which suspends the camera for its block:

```mojo
# In `update`:
canvas.image(self.player.image, self.player.position)  # world space
with canvas.overlay():
    canvas.text("Score: " + String(self.score), (0, canvas.top() - 20))  # screen space
```

`app.input.mouse_position` is in screen space, so to find what is under the mouse, convert it into
the space things were drawn in: `canvas.camera.to_world(app.input.mouse_position)` is the point in
the world, and `canvas.to_local(app.input.mouse_position)` the point in the current transform block,
camera included (see [Mouse](../interaction/mouse.md#what-is-under-the-pointer)).

## Design size and autoscale

Windows come in every size, but a program is written for one: the **design size**, the `width` and
`height` passed to `run` (or set later with `app.window.set_design_size(width, height)`). It is
measured in **units**, not pixels. Create scales the design to fit the actual window, so a program
written for 1280 by 720 units looks the same in a small window, a large one, or full screen. Setting
the design size later doesn't resize the window, which `app.window.set_size` does (see [The
window](programs.md#the-window)). How it fits a window of a different shape is the **autoscale**
mode, set with `run(..., autoscale=)`, or later with `app.window.set_autoscale(autoscale)`:

| Mode | Effect |
|---|---|
| `FIT` (default) | Scales the design evenly until it fits, and centres it. Any space left over is filled with bars, as a widescreen film on an old television is (*letterboxing*). `canvas.width()` and `height()` never change |
| `EXTEND` | Scales the design the same way, but shows more of the world in the space left over instead of bars, so `canvas.width()` or `height()` grows with the window. Place things against the edges |
| `OFF` | The design isn't scaled: one unit is one of the window's logical pixels, so everything appears at the size set in the system's display settings (see [Pixel density](#pixel-density)) |

The bars `FIT` leaves are black unless you colour them with `app.window.set_letterbox_color(color)`.

The design size and autoscale mode set from `__init__` take effect from the second frame, so to
affect the very first frame, pass them to `run` instead. A width or height that isn't more than 0
stops the program. Everything scales with the design, including font sizes, stroke thicknesses, and
images: one unit is `canvas.pixel_scale()` of the window's pixels. See
[lib/examples/window](../../../lib/examples/window/main.mojo).

## Pixel density

Many displays pack more pixels into the same space than an ordinary one, and the system scales
everything on them up so that it stays a readable size: a 4K laptop screen is often scaled to 200%,
and a desktop to 125% or 150%. A window then has two sizes. Its **logical** size is the one it would
have on a display that isn't scaled, and its size in **pixels** is that times the scaling.

**A tool that fits its window uses `Autoscale.OFF`.** One unit is then one logical pixel on every
platform, so text 14 units high is 14 pixels at 100% and 21 at 150%, the size it is in the system's
own applications, with no code of yours. If the scaling changes while the program runs, the program
follows it.

**Create draws at the display's full density.** The **pixel density** is how many of the frame's
pixels there are to each logical pixel. By default it is the display's, so on a display scaled to
200% each logical pixel is drawn with four, and text and edges are sharp, on either backend.
`app.window.display_density()` reads the display's: 2.0 at 200%, 1.25 at 125%, and 1.0 on a display
that isn't scaled.

**Lower it to draw faster.** `app.window.set_pixel_density(density)` draws the frame at a lower
density and stretches it over the window, so it is blurrier but has fewer pixels to draw. The CPU
backend's work grows with the number of pixels: at 200% it draws four times as many as at 1, and at
150% about 2.25 times as many. A heavy program on the CPU backend can draw at 1 instead, as fast as
on a display that isn't scaled:

```mojo
# In `__init__`: draw a quarter of the pixels on a display scaled to 200%.
app.window.set_pixel_density(1)
```

- **The layout stays the same.** The density changes only how sharp the frame is, not where things
  are: `canvas.width()`, `app.input.mouse_position`, and every other number in units are the same at
  any density. `canvas.pixel_scale()`, the frame's pixels to a unit, is the density times the
  design's scale.
- **A change applies from the next frame,** which starts cleared, as after the window is resized.
  Set it in `__init__` to draw at it from the second frame.
- **It is never more than the display's.** A higher density is drawn at the display's. The frame's
  size is rounded to whole pixels, so at a density such as 1.1 the frame's own density can differ
  from it slightly.
- **`set_pixel_density(None)` returns to the display's density,** as it is by default, and follows
  the display from then on: a window moved to a denser display draws at that display's density.
- **`app.window.pixel_density()` reads back what was set,** which is `None` while the frame follows
  the display's density. So a program can keep it, lower the density for a heavy scene, and then put
  it back with `set_pixel_density`.
- **A screenshot has the frame's pixels,** so `save_screenshot` saves a smaller image at a lower
  density. `save_image` and recordings are sized by the design and `pixel_scale` instead, and are
  the same at any density.
- **Headless runs** draw at a density of 1, since they have no display. They ignore
  `set_pixel_density`, as they ignore the other window settings, though `pixel_density()` still
  reads back what was set.

A density that isn't more than 0 stops the program.
