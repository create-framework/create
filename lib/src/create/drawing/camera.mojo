from std.reflection import SourceLocation, call_location
from create._stop import _stop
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


def _check_zoom(subject: StaticString, zoom: Float64, at: SourceLocation):
    if not zoom > 0:
        _stop(subject, String("zoom must be more than 0, got ", zoom), at)
