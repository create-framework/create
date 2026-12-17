"""Saving the frame, three ways: a screenshot, an image and a recording.

    S          screenshot: what the window shows, at its own pixel size,
               letterbox bars and all
    I          image: what the program drew, at the 800x500 design
               resolution, no bars, identical on every machine
    Shift+I    the same image at 2x, with a transparent background
    R          start or stop recording an animated GIF of what the program
               draws, as the image is drawn, for up to ten seconds
    Shift+R    the same recording, with a transparent background
    X          throw the recording in progress away, keeping any file
               saved before

While Shift is held, the background turns black, the colour of the
letterbox bars, to mark what a transparent capture leaves out.

Resize the window and press S and I to see the difference: the screenshot
follows the window, the image never does. Under `RenderBackend.GPU` the
image and the recording come out byte-identical, because they are
rasterised on the CPU from the frame's recorded commands rather than read
back off the driver. Everything is written to the `out` folder beside this
file.

A capture holds what the frame has drawn before it, so this one saves at
the end of `update`. Delete the `out` folder while it runs and a save
fails: the program shows why and carries on.
"""

from create import *

comptime DESIGN_W = 800
comptime DESIGN_H = 500
comptime RECORD_SECONDS = 10.0

comptime COLORS = ColorScheme.dark()
comptime BACKGROUND = COLORS.background
comptime TEXT = COLORS.on_surface
comptime TRANSPARENT_BACKGROUND = Color.BLACK
"""The background while Shift is held, matching the letterbox bars."""
comptime RECORDING = Color.RED
comptime TURN_SPEED = 0.6
"""How fast the circles turn, in radians per second."""


def circle_colors() -> List[Color]:
    return [Color.RED, Color.GREEN, Color.BLUE]


struct Capture(Program):
    var angle: Float64
    var message: String
    """What the last capture did: the file it wrote, or why it failed."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        # Saving into a folder that isn't there fails, so make it first.
        make_folder("out")
        self.angle = 0
        self.message = ""

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.angle += TURN_SPEED * app.time.delta

        var transparent = app.input.is_pressed(Key.SHIFT)

        # A transparent capture leaves the background out whatever its
        # colour; the window turns it black only to show that it will.
        canvas.background(TRANSPARENT_BACKGROUND if transparent else BACKGROUND)

        # Three circles turning about the centre, with gaps between them
        # where a transparent capture shows through.
        var colors = circle_colors()
        with canvas.style(stroke_enabled=False):
            for i in range(len(colors)):
                var turn = self.angle + Float64(i) * TAU / 3
                canvas.fill(colors[i])
                canvas.circle(Point(0, 0) + Vector.from_angle(turn, 80), 60)

        with canvas.style(
            text_color=TEXT,
            font_size=24,
            text_alignment=Align.TOP,
        ):
            canvas.text(
                "S: screenshot   I: image   R: record   Shift: transparent",
                (0, canvas.top() - 30),
            )

        with canvas.style(text_color=TEXT, font_size=20):
            if canvas.is_recording():
                var label = String("Recording; R to stop, X to discard")
                # Drawn like everything else, so it is in the recording too.
                var dot = -canvas.text_width(label) / 2 - 16
                with canvas.style(fill=RECORDING, stroke_enabled=False):
                    canvas.circle((dot, canvas.bottom() + 50), 8)
                canvas.text(label, (0, canvas.bottom() + 50))
            elif self.message:
                canvas.text(self.message, (0, canvas.bottom() + 50))

        # Saved last, once everything is drawn: a capture holds what the
        # frame has drawn before it, so one made earlier would leave the rest
        # out. Writing can fail, such as when the `out` folder is deleted
        # while this runs, so the error is shown rather than ending the run.
        try:
            self.save(app, canvas, transparent)
        except e:
            self.message = String("Not saved: ", e)

    def save(
        mut self, mut app: App, mut canvas: Canvas, transparent: Bool
    ) raises:
        """Save, record or discard, as this frame's key says."""
        if app.input.just_pressed(Key.S):
            canvas.save_screenshot("out/screenshot.png")
            self.message = "Wrote screenshot.png: the window, bars included"
        elif app.input.just_pressed(Key.I):
            if transparent:
                canvas.save_image("out/image@2x.png", 2, transparent=True)
                self.message = "Wrote image@2x.png: 1600x1000, transparent"
            else:
                canvas.save_image("out/image.png")
                self.message = "Wrote image.png: 800x500, no bars"
        elif app.input.just_pressed(Key.R):
            # Recording runs on by itself, frame after frame, until its
            # limit or a stop; the file is complete once it ends.
            if canvas.is_recording():
                canvas.stop_recording()
                self.message = "Wrote recording.gif"
            else:
                canvas.start_recording(
                    "out/recording.gif",
                    seconds=RECORD_SECONDS,
                    transparent=transparent,
                )
                self.message = ""
        elif app.input.just_pressed(Key.X) and canvas.is_recording():
            canvas.cancel_recording()
            self.message = ""


def main() raises:
    run[Capture](width=DESIGN_W, height=DESIGN_H)
