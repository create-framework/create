from std.math import cos, exp2, sin
from std.reflection import SourceLocation, call_location
from create._stop import _stop
from create.geometry.rectangle import Rectangle
from create.math.number import Number
from create.math.point import Point
from create.math.transform import Transform
from create.math.vector import Vector


struct Camera(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """What part of world space maps onto the screen.

    `position` is the world point centred on screen; `zoom` scales around it
    (1.0 = no scaling), and `rotation` turns the view about it. Every canvas has one, `canvas.camera`, which it draws
    through: the frame's canvas keeps it from one frame to the next, so a
    camera set up in `__init__` holds until the program moves it. The
    default camera behaves exactly like no camera at all.

    ```mojo
    # In `update`:
    canvas.camera.position = self.player.position
    canvas.image(self.player.image, self.player.position)  # world space
    ```
    """

    var position: Point
    var _zoom: Float64
    var _rotation: Float64

    @always_inline
    def __init__(
        out self,
        position: Point = Point(0.0, 0.0),
        zoom: Number = 1.0,
        rotation: Number = 0.0,
    ):
        """Centre the camera on `position`, zoomed by `zoom` and turned by
        `rotation` radians. A zoom that is not more than 0 stops the program.
        """
        _check_zoom("Camera", Float64(zoom), call_location())
        self.position = position
        self._zoom = Float64(zoom)
        self._rotation = Float64(rotation)

    def zoom(self) -> Float64:
        """The scale around the camera's position."""
        return self._zoom

    @always_inline
    def set_zoom(mut self, value: Number):
        """Set the scale. A value that is not more than 0 stops the program."""
        _check_zoom("Camera.set_zoom", Float64(value), call_location())
        self._zoom = Float64(value)

    @always_inline
    def set_zoom(mut self, value: Number, *, about: Point):
        """Set the scale, keeping the world point under the screen point
        `about` where it is on screen: zooming towards the cursor. A value
        that is not more than 0 stops the program.

        ```mojo
        # In `update`: the wheel zooms about the cursor.
        var zoom = canvas.camera.zoom() * pow(1.15, app.input.mouse_wheel.y)
        canvas.camera.set_zoom(
            clamp(zoom, 0.25, 4.0), about=app.input.mouse_position
        )
        ```
        """
        _check_zoom("Camera.set_zoom", Float64(value), call_location())
        var before = self.to_world(about)
        self._zoom = Float64(value)
        self.position += before - self.to_world(about)

    @always_inline
    def follow(
        mut self, target: Point, delta: Number, *, half_life: Number = 0.15
    ):
        """Move towards `target` for `delta` seconds, smoothly: the camera
        closes half the gap every `half_life` seconds, so it catches up fast
        when far behind and gently as it closes in, at the same pace at any
        frame rate. Call it once a frame, with `app.time.delta`; called twice,
        it moves twice as far.

        A `half_life` that is not more than 0, or a negative `delta`, stops
        the program.

        ```mojo
        # In `update`:
        canvas.camera.follow(self.player.position, app.time.delta)
        ```
        """
        _check_follow(Float64(delta), Float64(half_life), call_location())
        self._follow(target, Float64(delta), Float64(half_life))

    @always_inline
    def follow(
        mut self,
        target: Point,
        delta: Number,
        *,
        dead_zone: Rectangle,
        half_life: Number = 0.15,
    ):
        """Follow `target` as `follow` does, but only once it leaves
        `dead_zone`, a rectangle in screen space: the camera holds still
        while the target moves inside it, and then follows just far enough to
        bring it back to the edge. `Rectangle((0, 0), 200, 120)` is a box
        about the centre of the screen.

        ```mojo
        # In `update`:
        canvas.camera.follow(
            self.player.position,
            app.time.delta,
            dead_zone=Rectangle((0, 0), 200, 120),
        )
        ```
        """
        _check_follow(Float64(delta), Float64(half_life), call_location())
        var on_screen = self.to_screen(target)
        var outside = on_screen - dead_zone.closest_point(on_screen)
        var goal = self.to_world(Point(outside.x, outside.y))
        self._follow(goal, Float64(delta), Float64(half_life))

    def _follow(mut self, goal: Point, delta: Float64, half_life: Float64):
        var fraction = 1.0 - exp2(-delta / half_life)
        self.position = self.position.lerp(goal, fraction)

    @always_inline
    def keep_inside(mut self, world: Rectangle, screen: Rectangle):
        """Move the camera the least it takes for its view of `screen` to
        stay inside `world`, so the screen never shows past the world's
        edges. `screen` is the screen in screen space, `canvas.bounds()`:
        the camera doesn't know its canvas. Along a side where `world` is
        smaller than the view, it centres the view on `world` instead. When
        the view is turned, it keeps the view's upright bounding box inside.
        Call it after moving the camera.

        A turned `world` stops the program.

        ```mojo
        # In `update`:
        canvas.camera.follow(self.player.position, app.time.delta)
        canvas.camera.keep_inside(self.level, canvas.bounds())
        ```
        """
        if world.rotation != 0.0:
            _stop(
                "Camera.keep_inside",
                String(
                    "world must not be turned, got rotation=", world.rotation
                ),
                call_location(),
            )
        var width = screen.width / self._zoom
        var height = screen.height / self._zoom
        var c = abs(cos(self._rotation))
        var s = abs(sin(self._rotation))
        var half_width = (width * c + height * s) / 2
        var half_height = (width * s + height * c) / 2
        self.position = Point(
            _keep_between(
                self.position.x,
                world.left() + half_width,
                world.right() - half_width,
            ),
            _keep_between(
                self.position.y,
                world.bottom() + half_height,
                world.top() - half_height,
            ),
        )

    def rotation(self) -> Float64:
        """How far the view is turned, in radians counter-clockwise."""
        return self._rotation

    def set_rotation(mut self, radians: Number):
        """Turn the view to `radians`, counter-clockwise about the camera's
        position. The world appears to turn the other way, clockwise: set it
        to a ship's heading less a quarter turn, and the ship always points up
        the screen.

        ```mojo
        # In `update`:
        canvas.camera.set_rotation(self.ship.heading - PI / 2)
        ```
        """
        self._rotation = Float64(radians)

    def __eq__(self, other: Self) -> Bool:
        return (
            self.position == other.position
            and self._zoom == other._zoom
            and self._rotation == other._rotation
        )

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Camera(position=",
            self.position,
            ", zoom=",
            self._zoom,
            ", rotation=",
            self._rotation,
            ")",
        )

    def transform(self) -> Transform:
        """The camera as a `Transform` from world space to screen space: it
        moves `position` to the origin, turns the world back by `rotation`,
        then zooms about it by `zoom`."""
        return Transform(
            scale=self._zoom, rotation=-self._rotation
        ) @ Transform(translation=Vector(-self.position.x, -self.position.y))

    def to_world(self, screen: Point) -> Point:
        """A screen-space point (`app.input.mouse_position`, say) into world space.

        The inverse of `transform()`, done in arithmetic rather than through a
        general matrix inverse.
        """
        var offset = Vector(screen.x, screen.y) / self._zoom
        return self.position + offset.rotate(self._rotation)

    def to_screen(self, world: Point) -> Point:
        """A world-space point into screen space."""
        var offset = (world - self.position).rotate(-self._rotation)
        var scaled = offset * self._zoom
        return Point(scaled.x, scaled.y)


def _keep_between(value: Float64, low: Float64, high: Float64) -> Float64:
    """`value` clamped to `low`..`high`, or their midpoint when there is no
    room between them."""
    if low > high:
        return (low + high) / 2
    return min(max(value, low), high)


def _check_follow(delta: Float64, half_life: Float64, at: SourceLocation):
    if not half_life > 0:
        _stop(
            "Camera.follow",
            String("half_life must be more than 0, got ", half_life),
            at,
        )
    if not delta >= 0:
        _stop(
            "Camera.follow",
            String("delta must be 0 or more, got ", delta),
            at,
        )


def _check_zoom(subject: StaticString, zoom: Float64, at: SourceLocation):
    if not zoom > 0:
        _stop(subject, String("zoom must be more than 0, got ", zoom), at)
