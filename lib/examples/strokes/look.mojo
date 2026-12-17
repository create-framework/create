"""The look every page shares: its colours, and a column for each value of
the setting it shows, titled at the top, with rows of strokes below,
spaced evenly down the page."""

from create import *

comptime COLORS = ColorScheme.dark()
comptime BACKGROUND = COLORS.background
comptime TEXT = COLORS.on_surface
comptime GUIDE = COLORS.on_surface
comptime FILL = COLORS.surface_container_highest
comptime STROKE = Color.CYAN.with(alpha=150)

comptime COLUMN = 400.0
"""How far apart the three columns stand."""
comptime WIDTH = 1280
comptime HEIGHT = 800
"""The window's design size; `main` opens the window at it."""
comptime CONTENT_TOP = 320.0
"""Just below the tabs: where a page's space starts."""
comptime TITLE_HEIGHT = 20.0
comptime TITLE_GAP = 40.0
"""How far above its first row a column's title sits."""
comptime ROW_HEIGHT = 120.0
"""How tall the tallest row is, its strokes included."""
comptime ROWS = 2
comptime GAP = (
    CONTENT_TOP
    + Float64(HEIGHT) / 2
    - TITLE_HEIGHT
    - TITLE_GAP
    - Float64(ROWS) * ROW_HEIGHT
) / Float64(ROWS + 1)
"""The space left over, shared evenly above the titles, between the rows,
and below the last one."""
comptime TITLE = CONTENT_TOP - GAP - TITLE_HEIGHT / 2
"""Where the columns' titles sit."""


def column(i: Int) -> Float64:
    """Where column `i` stands across, counted from 0 at the left."""
    return (Float64(i) - 1) * COLUMN


def row(i: Int) -> Float64:
    """Where row `i`'s strokes are centred, counted from 0 at the top."""
    var first = TITLE - TITLE_HEIGHT / 2 - TITLE_GAP - ROW_HEIGHT / 2
    return first - Float64(i) * (ROW_HEIGHT + GAP)


def title(mut canvas: Canvas, i: Int, text: String):
    """Title column `i` with `text`."""
    with canvas.style(text_color=TEXT, font_size=18):
        canvas.text(text, (column(i), TITLE))
