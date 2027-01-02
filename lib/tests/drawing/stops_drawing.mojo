"""Calls tested by test_render_stops.mojo."""

from std.sys import argv

from create import *
from create.drawing.canvas import _PersistentCanvasState


def main() raises:
    var which = String(argv()[1])
    var app = App()
    var state = _PersistentCanvasState()
    app.window.set_design_size(10, 10)
    app.window._set_viewport(state, 10, 10)
    var canvas = app._new_canvas(state^)
    if which == "canvas-width":
        _ = Canvas(0, 10)
    elif which == "canvas-height":
        _ = Canvas(10, -1)
    elif which == "canvas-nan":
        _ = Canvas(Float64(0.0) / 0.0, 10)
    elif which == "canvas-scale":
        _ = Canvas(10, 10, pixel_scale=0)
    elif which == "canvas-nan-scale":
        _ = Canvas(10, 10, pixel_scale=Float64(0.0) / 0.0)
    elif which == "image-scale":
        canvas.save_image(pixel_scale=0)
    elif which == "image-region-scale":
        canvas.save_image(Rectangle((0, 0), 2, 3), pixel_scale=0)
    elif which == "image-turned":
        canvas.save_image(Rectangle((0, 0), 2, 3, rotation=1))
    elif which == "image-size":
        canvas.save_image(Rectangle((0, 0), 1, 2), pixel_scale=0.25)
    elif which == "svg-offscreen":
        var offscreen = Canvas(10, 10)
        offscreen.save_svg()
    elif which == "svg-turned":
        canvas.save_svg(Rectangle((0, 0), 2, 3, rotation=1))
    elif which == "svg-size":
        canvas.save_svg(Rectangle((0, 0), 0, 3))
    elif which == "pattern-width":
        _ = Pattern(Image.solid(2, 2, Color.RED), width=0)
    elif which == "pattern-height":
        _ = Pattern(Image.solid(2, 2, Color.RED), width=4, height=-1)
    elif which == "pattern-empty-image":
        _ = Pattern(Image(PixelBuffer(0, 5)), width=4, height=4)
    elif which == "snapshot-scale":
        _ = canvas.snapshot(pixel_scale=0)
    elif which == "snapshot-turned":
        _ = canvas.snapshot(Rectangle((0, 0), 2, 3, rotation=1))
    elif which == "snapshot-size":
        _ = canvas.snapshot(Rectangle((0, 0), 1, 2), 0.25)
    elif which == "record-offscreen":
        var offscreen = Canvas(10, 10)
        offscreen.start_recording()
    elif which == "record-path":
        canvas.start_recording("/tmp/create_test_record.png")
    elif which == "record-limits":
        canvas.start_recording(seconds=1, frames=10)
    elif which == "record-seconds":
        canvas.start_recording(seconds=0)
    elif which == "record-nan-seconds":
        canvas.start_recording(seconds=Float64(0.0) / 0.0)
    elif which == "record-frames":
        canvas.start_recording(frames=0)
    elif which == "record-fps":
        canvas.start_recording(fps=60)
    elif which == "record-zero-fps":
        canvas.start_recording(fps=0)
    elif which == "record-scale":
        canvas.start_recording(pixel_scale=0)
    elif which == "record-region-scale":
        canvas.start_recording(Rectangle((0, 0), 2, 3), pixel_scale=0)
    elif which == "record-turned":
        canvas.start_recording(Rectangle((0, 0), 2, 3, rotation=1))
    elif which == "record-size":
        canvas.start_recording(Rectangle((0, 0), 1, 2), pixel_scale=0.25)
    elif which == "dash-odd":
        _ = StrokeDash(1, 2, 3)
    elif which == "dash-long":
        _ = StrokeDash(1, 1, 1, 1, 1, 1, 1, 1, 1, 1)
    elif which == "camera-zoom":
        _ = Camera(zoom=0)
    elif which == "camera-set-zoom":
        var camera = Camera()
        camera.set_zoom(-2)
    elif which == "camera-set-zoom-about":
        var camera = Camera()
        camera.set_zoom(0, about=Point(1, 1))
    elif which == "camera-follow-half-life":
        var camera = Camera()
        camera.follow(Point(1, 1), 0.1, half_life=0)
    elif which == "camera-follow-delta":
        var camera = Camera()
        camera.follow(
            Point(1, 1), -0.1, dead_zone=Rectangle(Point(0, 0), 10, 10)
        )
    elif which == "camera-keep-inside-turned":
        var camera = Camera()
        camera.keep_inside(
            Rectangle(Point(0, 0), 100, 100, rotation=1),
            Rectangle(Point(0, 0), 10, 10),
        )
    elif which == "camera-shake-strength":
        var camera = Camera()
        camera.shake(strength=-1, seconds=1)
    elif which == "camera-shake-seconds":
        var camera = Camera()
        camera.shake(strength=1, seconds=0)
    elif which == "canvas-parallax":
        var canvas = Canvas(10, 10)
        with canvas.parallax(-1):
            pass
    elif which == "camera-nan-zoom":
        var camera = Camera()
        camera.set_zoom(Float64(0.0) / 0.0)
    elif which == "antialiasing-low":
        print(Antialiasing(-1))
    elif which == "antialiasing-high":
        print(Antialiasing(4))
    elif which == "autoscale-low":
        print(Autoscale(-1))
    elif which == "autoscale-high":
        print(Autoscale(3))
    elif which == "render-backend-low":
        print(RenderBackend(-1))
    elif which == "render-backend-high":
        print(RenderBackend(3))
    elif which == "stroke-align-low":
        print(StrokeAlign(-1))
    elif which == "stroke-align-high":
        print(StrokeAlign(3))
    elif which == "stroke-cap-low":
        print(StrokeCap(-1))
    elif which == "stroke-cap-high":
        print(StrokeCap(3))
    elif which == "stroke-join-low":
        print(StrokeJoin(-1))
    elif which == "stroke-join-high":
        print(StrokeJoin(3))
