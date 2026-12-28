"""The program and its window: how the 800x600 design maps onto a window of
any size, and the window's own settings.

Resize the window in each autoscale mode:

    FIT     the whole scene scales, with bars (in `letterbox_color`) where
            the window's shape differs from the design's
    EXTEND  same scale, no bars: the leftover becomes extra world, so the
            ball turns at the new window edge
    OFF     no scaling at all: the world is the window in pixels, so the
            scene stays put while the space around it grows

Space cycles the modes, F11 (or Alt+Enter) toggles fullscreen, which every
program does without asking, R lets the window be resized
or not, F cycles the frame-rate cap, C cycles the cursor over the window
(starting on the crosshair `__init__` sets, and hidden at the end).
"""

from create import *

comptime BARS = ColorRole.SURFACE_CONTAINER_HIGHEST
"""Not black, so the bars `FIT` leaves are plain to see."""
comptime BALL = Color.RED
comptime BOX = Color.BLUE
comptime HINT = ColorRole.ON_SURFACE_VARIANT


struct WindowDemo(Program):
    var x: Float64
    var dir: Float64
    var cap: Int
    """Which of `frame_caps()` is set."""
    var cursor: Int
    """Which of `cursors()` is set."""

    def __init__(out self, mut canvas: Canvas):
        # Window settings set in `__init__` show from the first frame.
        ref window = Window.main()
        window.set_letterbox_color(canvas.color_scheme()[BARS])
        window.set_cursor(Cursor.CROSSHAIR)

        self.x = 100
        self.dir = 1
        self.cap = 0
        self.cursor = 1

    def update(mut self, mut canvas: Canvas):
        ref window = Window.main()

        # Each key changes one of the window's settings. F11 needs no code:
        # it is the built-in `Action.FULLSCREEN`.
        if Input.just_pressed(Key.SPACE):
            var mode = window.autoscale()
            if mode == Autoscale.FIT:
                window.set_autoscale(Autoscale.EXTEND)
            elif mode == Autoscale.EXTEND:
                window.set_autoscale(Autoscale.OFF)
            else:
                window.set_autoscale(Autoscale.FIT)

        if Input.just_pressed(Key.R):
            window.set_resizable(not window.is_resizable())

        if Input.just_pressed(Key.F):
            self.cap = (self.cap + 1) % len(frame_caps())
            Time.set_max_frame_rate(frame_caps()[self.cap])

        if Input.just_pressed(Key.C):
            self.cursor = (self.cursor + 1) % len(cursors())
            window.set_cursor(cursors()[self.cursor])

        self.x += self.dir * 200 * Time.delta()

        # Set the sign rather than flip it: under EXTEND/OFF a shrinking
        # window can move canvas.right()/left() past the ball between frames,
        # and a flip on an already-true condition alternates forever instead
        # of turning the ball back inward.
        if self.x > canvas.right() - 40:
            self.dir = -1
        elif self.x < canvas.left() + 40:
            self.dir = 1

        with canvas.style(stroke_enabled=False):
            canvas.fill(BALL)
            canvas.circle((self.x, 150), 40)
            canvas.fill(BOX)
            canvas.rectangle((0, 40), 200, 120, corner_radius=12)

        # The origin is the middle of the design area and y grows upward, so
        # the lines below centre sit at negative y.
        var cap = Time.max_frame_rate()
        var lines: List[String] = [
            String(
                window.autoscale(),
                "   Scale ",
                round(canvas.pixel_scale(), 2),
            ),
            String(
                "World ",
                Int(canvas.width()),
                " x ",
                Int(canvas.height()),
                "   Resizable ",
                window.is_resizable(),
            ),
            String(
                "Frame rate ",
                Int(round(Time.frame_rate())),
                "   Cap ",
                String(cap) if cap > 0 else "none",
            ),
            String(window.cursor()),
        ]

        with canvas.style(font_size=24):
            for i in range(len(lines)):
                canvas.text(lines[i], (0, -70 - 40 * i))

        with canvas.style(text_color=HINT, font_size=18):
            canvas.text(
                (
                    "Space: autoscale   F11: fullscreen   R: resizable   F:"
                    " frame-rate cap   C: cursor"
                ),
                (0, -250),
            )


def frame_caps() -> List[Int]:
    """The caps F cycles through; 0 is uncapped."""
    return [0, 60, 30, 10]


def cursors() -> List[Cursor]:
    """The cursors C cycles through, every one there is."""
    return [
        Cursor.ARROW,
        Cursor.CROSSHAIR,
        Cursor.HAND,
        Cursor.TEXT,
        Cursor.WAIT,
        Cursor.PROGRESS,
        Cursor.MOVE,
        Cursor.NOT_ALLOWED,
        Cursor.RESIZE_HORIZONTAL,
        Cursor.RESIZE_VERTICAL,
        Cursor.RESIZE_DIAGONAL_RISING,
        Cursor.RESIZE_DIAGONAL_FALLING,
        Cursor.HIDDEN,
    ]


def main() raises:
    run[WindowDemo]("Window", width=800, height=600)
