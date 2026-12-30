"""PROTOTYPE of #311: two windows drawn from one `update`.

Click in either window to leave a dot there. Closing one window leaves the
other open, and the program ends with the last one. Q quits.
"""

from create import *


struct TwoWindows(Program):
    var inspector: ExtraWindow
    var scene_dots: List[Point]
    var inspector_dots: List[Point]

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.inspector = ExtraWindow("Inspector", 300, 500)
        self.scene_dots = []
        self.inspector_dots = []

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.input.just_pressed(Mouse.LEFT):
            if self.inspector.is_hovered():
                self.inspector_dots.append(app.input.mouse_position)
            else:
                self.scene_dots.append(app.input.mouse_position)
        if app.input.just_pressed(Key.Q):
            app.window.close()

        self.draw_scene(app, canvas)
        # `self` and the canvas are both `mut` here: the canvas is Create's,
        # not a part of `self`, so Mojo allows it.
        self.draw_inspector(self.inspector.canvas())

    def draw_scene(mut self, app: App, mut canvas: Canvas):
        with canvas.style(fill=Color.ORANGE):
            canvas.circle((sin(app.time.elapsed) * 200, 0), 40)
            for dot in self.scene_dots:
                canvas.circle(dot, 8)

    def draw_inspector(mut self, mut canvas: Canvas):
        canvas.background(Color.BLUE)
        canvas.text(String(len(self.scene_dots), " dots"), (0, 200))
        with canvas.style(fill=Color.WHITE):
            for dot in self.inspector_dots:
                canvas.circle(dot, 8)


def main() raises:
    run[TwoWindows](width=640, height=480)
