from std.reflection import SourceLocation, call_location
from create._stop import _stop
from create.math.number import Number
from create.math.point import Point
from create.math.transform import Transform
from create.math.vector import Vector


struct Camera(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """What part of world space maps onto the screen.

    `position` is the world point centred on screen; `zoom` scales around it
    (1.0 = no scaling). Every canvas has one, `canvas.camera`, which it draws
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

    @always_inline
    def __init__(
        out self, position: Point = Point(0.0, 0.0), zoom: Number = 1.0
    ):
        """Centre the camera on `position`. A zoom that is not more than 0 stops the program.
        """
        _check_zoom("Camera", Float64(zoom), call_location())
        self.position = position
        self._zoom = Float64(zoom)

    def zoom(self) -> Float64:
        """The scale around the camera's position."""
        return self._zoom

    @always_inline
    def set_zoom(mut self, value: Number):
        """Set the scale. A value that is not more than 0 stops the program."""
        _check_zoom("Camera.set_zoom", Float64(value), call_location())
        self._zoom = Float64(value)

    def __eq__(self, other: Self) -> Bool:
        return self.position == other.position and self._zoom == other._zoom

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Camera(position=", self.position, ", zoom=", self._zoom, ")"
        )

    def transform(self) -> Transform:
        """The camera as a `Transform` from world space to screen space: it
        moves `position` to the origin, then zooms about it by `zoom`."""
        return Transform(scale=self._zoom) @ Transform(
            translation=Vector(-self.position.x, -self.position.y)
        )

    def to_world(self, screen: Point) -> Point:
        """A screen-space point (`app.input.mouse_position`, say) into world space.

        The inverse of `transform()`, done in arithmetic rather than through a
        general matrix inverse.
        """
        return Point(
            screen.x / self._zoom + self.position.x,
            screen.y / self._zoom + self.position.y,
        )

    def to_screen(self, world: Point) -> Point:
        """A world-space point into screen space."""
        return Point(
            (world.x - self.position.x) * self._zoom,
            (world.y - self.position.y) * self._zoom,
        )


def _check_zoom(subject: StaticString, zoom: Float64, at: SourceLocation):
    if not zoom > 0:
        _stop(subject, String("zoom must be more than 0, got ", zoom), at)
