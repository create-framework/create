"""A clock: the computer's time, as hands and as text.

`DateTime.now()` is read once a frame, so every hand and digit shows the
same instant: `time_of_day` turns the hands, and `format` writes the time
and the date. The face is made of `Line`s, and the seconds sweep round it as
an `Arc`. Beside it, the time in a bold weight and the date in italic;
digits are narrower and wider in the packaged font, so each is centred in a
cell as wide as the widest, measured with `text_width`, and the time does
not shift as it ticks.
"""

from create import *

comptime FACE = ColorRole.SURFACE_CONTAINER
comptime TRACK = ColorRole.OUTLINE_VARIANT
comptime HAND = ColorRole.ON_SURFACE
comptime SECONDS = Color.RED
comptime HINT = ColorRole.ON_SURFACE_VARIANT

comptime CENTER = Point(-230, 0)
comptime RADIUS = 200.0
comptime TEXT_X = 260.0


struct Clock(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas):
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        # How far round each hand is, as a fraction of a turn, from the
        # seconds since midnight.
        var now = DateTime.now()
        var time = now.time_of_day()
        var second_hand = time % 60 / 60
        var minute_hand = time % 3600 / 3600
        var hour_hand = time % 43200 / 43200

        with canvas.style(fill=FACE, stroke_enabled=False):
            canvas.circle(CENTER, RADIUS)

        # The seconds ring: a full track, and an arc swept clockwise (a
        # negative sweep, since y is up) from the top.
        with canvas.style(stroke=TRACK, stroke_thickness=8):
            canvas.arc(CENTER, RADIUS + 16, 0, TAU)

        with canvas.style(
            stroke=SECONDS, stroke_thickness=8, stroke_cap=StrokeCap.ROUND
        ):
            canvas.arc(CENTER, RADIUS + 16, PI / 2, -TAU * second_hand)

        # Sixty ticks, every fifth longer and heavier: the hours.
        for i in range(60):
            var hour_mark = i % 5 == 0
            var direction = Vector.from_angle(clock_angle(Float64(i) / 60))
            var inner = RADIUS * (0.82 if hour_mark else 0.9)

            with canvas.style(
                stroke=HAND if hour_mark else TRACK,
                stroke_thickness=6 if hour_mark else 2,
            ):
                canvas.draw(
                    Line(
                        CENTER + direction * inner,
                        CENTER + direction * (RADIUS * 0.95),
                    )
                )

        # The hands, from hours to seconds, and a dot where they meet.
        with canvas.style(
            stroke=HAND, stroke_thickness=10, stroke_cap=StrokeCap.ROUND
        ):
            canvas.draw(hand(hour_hand, RADIUS * 0.5))

        with canvas.style(
            stroke=HAND, stroke_thickness=6, stroke_cap=StrokeCap.ROUND
        ):
            canvas.draw(hand(minute_hand, RADIUS * 0.75))

        with canvas.style(
            stroke=SECONDS, stroke_thickness=2, stroke_cap=StrokeCap.ROUND
        ):
            canvas.draw(hand(second_hand, RADIUS * 0.85))

        with canvas.style(fill=SECONDS, stroke_enabled=False):
            canvas.circle(CENTER, 8)

        # The time, bold, in cells as wide as the widest digit.
        var digits = now.format("%H:%M:%S")
        with canvas.style(
            text_color=HAND, font_size=84, font_weight=FontWeight.BOLD
        ):
            var cell = 0.0
            for digit in range(10):
                cell = max(cell, canvas.text_width(String(digit)))

            var colon = canvas.text_width(":")
            var widths = List[Float64]()
            var total = 0.0
            for character in digits.codepoint_slices():
                var width = colon if character == ":" else cell
                widths.append(width)
                total += width

            # Each character centred in its cell, left to right.
            var x = TEXT_X - total / 2
            var i = 0
            for character in digits.codepoint_slices():
                canvas.text(String(character), (x + widths[i] / 2, 40))
                x += widths[i]
                i += 1

        var date = now.format("%A %-d %B %Y")
        with canvas.style(text_color=HAND, font_size=28, italic=True):
            canvas.text(date, (TEXT_X, -30))

        with canvas.style(
            text_color=HINT, font_size=18, font_weight=FontWeight.LIGHT
        ):
            canvas.text("DateTime.now(), read once a frame", (TEXT_X, -80))


def clock_angle(fraction: Float64) -> Float64:
    """How far round the face `fraction` of a turn is, as an angle: from
    the top, clockwise. Angles count counter-clockwise from +x, y up."""
    return PI / 2 - TAU * fraction


def hand(fraction: Float64, length: Float64) -> Line:
    var angle = clock_angle(fraction)
    return Line(CENTER, CENTER + Vector.from_angle(angle, length))


def main() raises:
    run[Clock](width=1000, height=600)
