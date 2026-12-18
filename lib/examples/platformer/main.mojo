"""A platformer: a player that runs and double-jumps under gravity across
platforms, and a camera that follows it through a world wider than the
screen, never shows past the world's edges, and shakes on a hard landing.

A and D or a gamepad's left stick run, W or the south button jumps (again
in the air); hold it to jump higher. A jump still works for 150 ms after
running off a ledge (coyote time), and a jump pressed up to 150 ms before
landing jumps on landing (jump buffering).
"""

from create import *

from player import Player

# The level, in world units. y is up, so the ground's top is below the middle
# of the screen, and a platform higher up has a larger y.
comptime WORLD_LEFT = -2400.0
comptime WORLD_RIGHT = 2400.0
comptime GROUND_TOP = -240.0
comptime PLATFORM_THICKNESS = 24.0
comptime WORLD_BOTTOM = GROUND_TOP - 120.0
"""How far down the camera may look: a strip of the ground below its top."""
comptime WORLD_TOP = 2000.0
comptime WORLD = Rectangle(
    (0, (WORLD_BOTTOM + WORLD_TOP) / 2),
    WORLD_RIGHT - WORLD_LEFT,
    WORLD_TOP - WORLD_BOTTOM,
)
"""What the camera may show."""
comptime CAMERA_LEAD = 150.0
"""How far above the camera's centre the player is kept, so a jump from the
ground leaves the view still."""
comptime HARD_LANDING = 1800.0
"""Units/s of falling that shake the camera on landing."""

comptime COLORS = ColorScheme.dark()
comptime SKY = COLORS.background
comptime GROUND = COLORS.surface_container
comptime PLATFORM = Color.BLUE
comptime PLAYER = Color.RED
comptime HINT = COLORS.on_surface_variant


struct Game(Program):
    var player: Player
    var platforms: List[Rectangle]
    """The ground first, then the platforms."""

    def __init__(out self, mut app: App, mut canvas: Canvas):
        app.input.bind_axis(
            "run",
            negative=Key.A,
            positive=Key.D,
            gamepad_axis=GamepadAxis.LEFT_X,
        )
        app.input.bind("jump", Key.W, Gamepad.SOUTH)
        self.player = Player(Point(0, GROUND_TOP + Player.HEIGHT / 2))
        self.platforms = platforms()

    def update(mut self, mut app: App, mut canvas: Canvas):
        var falling = -self.player.velocity.y
        self.player.update(app, self.platforms)
        var landed = self.player.velocity.y == 0
        if landed and falling > HARD_LANDING:
            canvas.camera.shake(strength=12, seconds=0.35)

        # The world's edges are the game's to enforce, not the player's.
        var half_w = Player.WIDTH / 2
        var position = self.player.position
        self.player.position = Point(
            clamp(position.x, WORLD_LEFT + half_w, WORLD_RIGHT - half_w),
            position.y,
        )

        # Follow a point below the player, and keep the view inside the
        # world: at the bottom, the world's edge holds the camera still while
        # the player jumps from the ground.
        canvas.camera.follow(
            self.player.position - Vector(0, CAMERA_LEAD),
            app.time.delta,
            half_life=0.08,
        )
        canvas.camera.keep_inside(WORLD, canvas.bounds())

        canvas.background(SKY)

        with canvas.style(stroke_enabled=False):
            canvas.fill(GROUND)
            canvas.draw(self.platforms[0])

            canvas.fill(PLATFORM)
            for i in range(1, len(self.platforms)):
                canvas.draw(self.platforms[i])

            canvas.fill(PLAYER)
            canvas.draw(self.player)

        with canvas.overlay():
            with canvas.style(
                text_color=HINT, font_size=20, text_alignment=Align.TOP_LEFT
            ):
                canvas.text(
                    "W: Jump \nA: Left\nD: Right",
                    (canvas.left() + 20, canvas.top() - 20),
                )


def platforms() -> List[Rectangle]:
    """The ground, then the platforms, left to right. Every shape is placed
    by its middle, so each top is half a thickness above its position."""
    var ground_depth = 1000.0
    var level: List[Rectangle] = [
        Rectangle(
            (0, GROUND_TOP - ground_depth / 2),
            WORLD_RIGHT - WORLD_LEFT,
            ground_depth,
        )
    ]

    # (middle x, top, width): each top within a jump of the one before.
    var layout: List[Tuple[Float64, Float64, Float64]] = [
        (-1900.0, -110.0, 220.0),
        (-1550.0, 30.0, 200.0),
        (-1150.0, -60.0, 260.0),
        (-700.0, 60.0, 200.0),
        (-300.0, -110.0, 240.0),
        (100.0, 20.0, 200.0),
        (450.0, 160.0, 180.0),
        (850.0, 20.0, 220.0),
        (1250.0, -100.0, 260.0),
        (1650.0, 40.0, 200.0),
        (2000.0, 180.0, 180.0),
    ]

    for platform in layout:
        level.append(
            Rectangle(
                (platform[0], platform[1] - PLATFORM_THICKNESS / 2),
                platform[2],
                PLATFORM_THICKNESS,
                corner_radius=6,
            )
        )

    return level^


def main() raises:
    run[Game]("Platformer")
