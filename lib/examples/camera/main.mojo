"""The canvas's camera over a world wider than the screen, and a label in
`canvas.overlay()` that stays put whatever the camera does.

The mouse is in screen space; `canvas.camera.to_world` says where it is in
the world. Zooming keeps the world point under the cursor where it is, and a
click drops a marker there, which then stays put in the world.

Left and Right pan, the mouse wheel zooms, Q and E turn the view, a click
drops a marker, C clears them.
"""

from create import *

comptime COLORS = ColorScheme.dark()
comptime BACKGROUND = COLORS.background
comptime MARKER = Color.YELLOW
comptime TEXT = COLORS.on_surface
comptime ORIGIN = COLORS.on_surface
comptime PAN_SPEED = 300.0
"""Screen units per second, so a pan feels the same at any zoom."""
comptime ZOOM_STEP = 1.15
"""How much one notch of the wheel zooms in or out."""
comptime TURN_SPEED = 1.5
"""Radians per second that Q and E turn the view."""


struct CameraDemo(Program):
    var markers: List[Point]
    """Where the clicks landed, in world space."""

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.markers = []

        # The style every frame starts from.
        canvas.disable_stroke()

    def update(mut self, mut app: App, mut canvas: Canvas):
        # The arrow keys pan along the screen, by less when zoomed in, so the
        # world slides past at the same speed however the view is turned.
        var pan = PAN_SPEED * app.time.delta / canvas.camera.zoom()
        var right = Vector(pan, 0).rotate(canvas.camera.rotation())
        if app.input.is_pressed(Key.RIGHT):
            canvas.camera.position += right
        if app.input.is_pressed(Key.LEFT):
            canvas.camera.position -= right

        # The wheel zooms about the cursor: the world point under it stays put.
        if app.input.mouse_wheel.y != 0:
            var zoom = canvas.camera.zoom() * pow(
                ZOOM_STEP, app.input.mouse_wheel.y
            )
            canvas.camera.set_zoom(
                clamp(zoom, 0.3, 4), about=app.input.mouse_position
            )

        # Q and E turn the view about the centre of the screen.
        var turn = TURN_SPEED * app.time.delta
        if app.input.is_pressed(Key.Q):
            canvas.camera.set_rotation(canvas.camera.rotation() + turn)
        if app.input.is_pressed(Key.E):
            canvas.camera.set_rotation(canvas.camera.rotation() - turn)

        # A click drops a marker where it lands in the world.
        if app.input.just_pressed(Mouse.LEFT):
            self.markers.append(
                canvas.camera.to_world(app.input.mouse_position)
            )

        if app.input.just_pressed(Key.C):
            self.markers.clear()

        canvas.background(BACKGROUND)

        # World content: a strip of posts stretching far past what any single
        # screen shows, and a marker at the world origin.
        var colors: List[Color] = [Color.RED, Color.GREEN, Color.BLUE]
        for i in range(-20, 20):
            var x = Float64(i) * 120
            canvas.fill(colors[i % len(colors)])
            canvas.rectangle((x, 0), 40, 200)

        canvas.fill(ORIGIN)
        canvas.circle((0, 140), 14)

        # In world units, so a marker grows and shrinks with the zoom.
        with canvas.style(fill=MARKER, stroke=TEXT, stroke_thickness=2):
            for marker in self.markers:
                canvas.circle(marker, 10)

        # HUD: fixed to the screen regardless of where the camera looks or
        # how far it has zoomed.
        with canvas.overlay():
            with canvas.style(
                text_color=TEXT, font_size=18, text_alignment=Align.TOP
            ):
                canvas.text(
                    "Left/Right pan, the wheel zooms, Q/E turn, a click drops a"
                    + " marker, C clears",
                    (0, canvas.top() - 16),
                )

                var world = canvas.camera.to_world(app.input.mouse_position)
                canvas.text(
                    String(
                        "Zoom ",
                        round(canvas.camera.zoom(), 2),
                        "x   Mouse in the world: (",
                        Int(world.x),
                        ", ",
                        Int(world.y),
                        ")",
                    ),
                    (0, canvas.top() - 44),
                )


def main() raises:
    run[CameraDemo]("Camera", width=800, height=600)
