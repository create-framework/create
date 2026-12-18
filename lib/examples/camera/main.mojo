"""The canvas's camera following a player around a world bigger than the
screen, with two parallax layers behind it and a label in `canvas.overlay()`
that stays put whatever the camera does.

The camera can follow loosely, inside a dead zone, keep its view inside the
world, and shake. Only the tiles inside `canvas.view()` are drawn, and the
label counts them. The label also shows where the mouse is in the world.

The arrow keys move the player, the mouse wheel zooms about the cursor, Q and E
turn the view, and R turns it back. D turns the dead zone on and off, B keeps
the view inside the world, and S shakes the camera.
"""

from create import *

comptime COLORS = ColorScheme.dark()
comptime BACKGROUND = COLORS.background
comptime TILE_COLOR = COLORS.surface_container_high
comptime TEXT = COLORS.on_surface
comptime PLAYER = Color.RED
comptime FAR_LAYER = Color.BLUE
comptime NEAR_LAYER = Color.GREEN
comptime DEAD_ZONE_COLOR = Color.CYAN

comptime TILE_SIZE = 100.0
comptime TILES = 12
"""How many tiles the world reaches from its centre, in each direction."""
comptime WORLD = Rectangle(
    Point(0, 0), 2 * TILE_SIZE * TILES, 2 * TILE_SIZE * TILES
)
comptime DEAD_ZONE = Rectangle(Point(0, 0), 240, 160)
"""In screen space: the player moves freely inside it before the camera
follows."""

comptime PLAYER_SIZE = 30.0
comptime PLAYER_SPEED = 400.0
comptime ZOOM_STEP = 1.15
"""How much one notch of the wheel zooms in or out."""
comptime TURN_SPEED = 1.5
"""Radians per second that Q and E turn the view."""
comptime SHAKE_STRENGTH = 10.0
comptime SHAKE_SECONDS = 0.4
comptime FAR_FACTOR = 0.2
comptime NEAR_FACTOR = 0.6


struct CameraDemo(Program):
    var player: Point
    var use_dead_zone: Bool
    var keep_inside: Bool

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.player = Point(0, 0)
        self.use_dead_zone = False
        self.keep_inside = False

        # The style every frame starts from.
        canvas.disable_stroke()

    def update(mut self, mut app: App, mut canvas: Canvas):
        var step = PLAYER_SPEED * app.time.delta
        if app.input.is_pressed(Key.RIGHT):
            self.player += Vector(step, 0)
        if app.input.is_pressed(Key.LEFT):
            self.player -= Vector(step, 0)
        if app.input.is_pressed(Key.UP):
            self.player += Vector(0, step)
        if app.input.is_pressed(Key.DOWN):
            self.player -= Vector(0, step)
        self.player = WORLD.closest_point(self.player)

        if app.input.just_pressed(Key.D):
            self.use_dead_zone = not self.use_dead_zone
        if app.input.just_pressed(Key.B):
            self.keep_inside = not self.keep_inside

        # Follow the player, then pull the view back inside the world, so the
        # camera never shows past its edges.
        if self.use_dead_zone:
            canvas.camera.follow(
                self.player, app.time.delta, dead_zone=DEAD_ZONE
            )
        else:
            canvas.camera.follow(self.player, app.time.delta)
        if self.keep_inside:
            canvas.camera.keep_inside(WORLD, canvas.bounds())

        if app.input.just_pressed(Key.S):
            canvas.camera.shake(SHAKE_STRENGTH, SHAKE_SECONDS)

        # The wheel zooms about the cursor: the world point under it stays put.
        if app.input.mouse_wheel.y != 0:
            var zoom = canvas.camera.zoom() * pow(
                ZOOM_STEP, app.input.mouse_wheel.y
            )
            canvas.camera.set_zoom(
                clamp(zoom, 0.25, 4), about=app.input.mouse_position
            )

        # Q and E turn the view about the centre of the screen.
        var turn = TURN_SPEED * app.time.delta
        if app.input.is_pressed(Key.Q):
            canvas.camera.set_rotation(canvas.camera.rotation() + turn)
        if app.input.is_pressed(Key.E):
            canvas.camera.set_rotation(canvas.camera.rotation() - turn)
        if app.input.just_pressed(Key.R):
            canvas.camera.set_rotation(0)

        canvas.background(BACKGROUND)

        # Two layers behind the world, seen through the gaps between its
        # tiles. The far one moves least as the camera moves.
        with canvas.parallax(FAR_FACTOR):
            canvas.fill(FAR_LAYER)
            for i in range(-6, 7):
                canvas.circle((Float64(i) * 220, 0), 90)
        with canvas.parallax(NEAR_FACTOR):
            canvas.fill(NEAR_LAYER)
            for i in range(-10, 11):
                canvas.circle(
                    (Float64(i) * 160, Float64(i % 3) * 120 - 120), 45
                )

        # A checkerboard of tiles, skipping those the camera can't see.
        var view = canvas.view()
        var drawn = 0
        canvas.fill(TILE_COLOR)
        for i in range(-TILES, TILES):
            for j in range(-TILES, TILES):
                if (i + j) % 2 != 0:
                    continue
                var tile = Rectangle(
                    Point(
                        (Float64(i) + 0.5) * TILE_SIZE,
                        (Float64(j) + 0.5) * TILE_SIZE,
                    ),
                    TILE_SIZE - 4,
                    TILE_SIZE - 4,
                )
                if view.overlaps(tile):
                    canvas.draw(tile)
                    drawn += 1

        canvas.fill(PLAYER)
        canvas.rectangle(self.player, PLAYER_SIZE, PLAYER_SIZE)

        # Fixed to the screen, whatever the camera does.
        with canvas.overlay():
            if self.use_dead_zone:
                with canvas.style(
                    fill_enabled=False,
                    stroke=DEAD_ZONE_COLOR,
                    stroke_thickness=2,
                ):
                    canvas.draw(DEAD_ZONE)

            with canvas.style(
                text_color=TEXT, font_size=16, text_alignment=Align.TOP
            ):
                canvas.text(
                    "The arrows move, the wheel zooms, Q/E turn, R turns back",
                    (0, canvas.top() - 12),
                )
                canvas.text(
                    "D dead zone, B keep inside the world, S shake",
                    (0, canvas.top() - 34),
                )
                canvas.text(
                    String("Tiles drawn: ", drawn, " of ", 2 * TILES * TILES),
                    (0, canvas.top() - 56),
                )

                # The mouse is in screen space; the camera says where that is
                # in the world.
                var mouse = canvas.camera.to_world(app.input.mouse_position)
                canvas.text(
                    String(
                        "Mouse in the world: (",
                        Int(mouse.x),
                        ", ",
                        Int(mouse.y),
                        ")",
                    ),
                    (0, canvas.top() - 78),
                )


def main() raises:
    run[CameraDemo]("Camera", width=800, height=600)
