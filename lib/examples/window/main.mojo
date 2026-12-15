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
(starting on the crosshair `create` sets, and hidden at the end).
"""

from create import *

comptime COLORS = ColorScheme.dark()
comptime BACKGROUND = COLORS.background
comptime BARS = COLORS.surface_container_highest
"""Not black, so the bars `FIT` leaves are plain to see."""
comptime BALL = Color.RED
comptime BOX = Color.BLUE
comptime TEXT = COLORS.on_surface
comptime HINT = COLORS.on_surface_variant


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


@fieldwise_init
struct WindowDemo(Program):
    var x: Float64
    var dir: Float64
    var cap: Int
    """Which of `frame_caps()` is set."""
    var cursor: Int
    """Which of `cursors()` is set."""

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> WindowDemo:
        # Window settings set in `create` show from the first frame.
        context.window.set_letterbox_color(BARS)
        context.window.set_cursor(Cursor.CROSSHAIR)

        return WindowDemo(x=100, dir=1, cap=0, cursor=1)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        # Each key changes one of the window's settings. F11 needs no code:
        # it is the built-in `Action.FULLSCREEN`.
        if context.input.just_pressed(Key.SPACE):
            var mode = context.window.autoscale()
            if mode == Autoscale.FIT:
                context.window.set_autoscale(Autoscale.EXTEND)
            elif mode == Autoscale.EXTEND:
                context.window.set_autoscale(Autoscale.OFF)
            else:
                context.window.set_autoscale(Autoscale.FIT)

        if context.input.just_pressed(Key.R):
            context.window.set_resizable(not context.window.is_resizable())

        if context.input.just_pressed(Key.F):
            self.cap = (self.cap + 1) % len(frame_caps())
            context.time.set_max_frame_rate(frame_caps()[self.cap])

        if context.input.just_pressed(Key.C):
            self.cursor = (self.cursor + 1) % len(cursors())
            context.window.set_cursor(cursors()[self.cursor])

        self.x += self.dir * 200 * context.time.delta

        # Set the sign rather than flip it: under EXTEND/OFF a shrinking
        # window can move canvas.right()/left() past the ball between frames,
        # and a flip on an already-true condition alternates forever instead
        # of turning the ball back inward.
        if self.x > canvas.right() - 40:
            self.dir = -1
        elif self.x < canvas.left() + 40:
            self.dir = 1

        canvas.background(BACKGROUND)

        with canvas.style(stroke_enabled=False):
            canvas.fill(BALL)
            canvas.circle((self.x, 150), 40)
            canvas.fill(BOX)
            canvas.rectangle((0, 40), 200, 120, corner_radius=12)

        # The origin is the middle of the design area and y grows upward, so
        # the lines below centre sit at negative y.
        var cap = context.time.max_frame_rate()
        var lines: List[String] = [
            String(
                context.window.autoscale(),
                "   Scale ",
                round(canvas.pixel_scale(), 2),
            ),
            String(
                "World ",
                Int(canvas.width()),
                " x ",
                Int(canvas.height()),
                "   Resizable ",
                context.window.is_resizable(),
            ),
            String(
                "Frame rate ",
                Int(round(context.time.frame_rate())),
                "   Cap ",
                String(cap) if cap > 0 else "none",
            ),
            String(context.window.cursor()),
        ]

        with canvas.style(text_color=TEXT, font_size=24):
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


def main() raises:
    run[WindowDemo]("Window", width=800, height=600)
