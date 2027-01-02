from std.math import cos, exp2, floor, pow, sin
from std.reflection import SourceLocation, call_location
from create._stop import _stop
from create.geometry.rectangle import Rectangle
from create.math.number import Number
from create.math.point import Point
from create.math.transform import Transform
from create.math.vector import Vector
from create.time._run_clock import _scaled_now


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
    var _shake_start: Float64
    """The run clock's scaled time the shake started at."""
    var _shake_strength: Float64
    """How far the shake moves the view at its start, in screen units."""
    var _shake_seconds: Float64
    """How long the shake lasts; 0 for no shake."""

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
        self._shake_start = 0.0
        self._shake_strength = 0.0
        self._shake_seconds = 0.0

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
        frame rate. Call it once a frame, with `app.time.delta()`; called twice,
        it moves twice as far.

        A `half_life` that is not more than 0, or a negative `delta`, stops
        the program.

        ```mojo
        # In `update`:
        canvas.camera.follow(self.player.position, app.time.delta())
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
            app.time.delta(),
            dead_zone=Rectangle((0, 0), 200, 120),
        )
        ```
        """
        _check_follow(Float64(delta), Float64(half_life), call_location())
        # Without the shake, which is no part of where the camera is.
        var on_screen = self._to_screen(target, Vector(0, 0), 0.0)
        var outside = on_screen - dead_zone.closest_point(on_screen)
        var goal = self._to_world(
            Point(outside.x, outside.y), Vector(0, 0), 0.0
        )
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
        canvas.camera.follow(self.player.position, app.time.delta())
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
            and self._shake_start == other._shake_start
            and self._shake_strength == other._shake_strength
            and self._shake_seconds == other._shake_seconds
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

    @always_inline
    def shake(mut self, strength: Number, seconds: Number):
        """Shake the view for `seconds`, starting `strength` screen units
        out and settling to nothing, with a slight turn. The shake is kept
        apart from `position`, so it doesn't fight `follow`, and it runs on
        the run's clock, as a `Tween` does: nothing has to update it, and it
        stops when the run's time is paused. The same moment always shakes
        the same way.

        A new shake replaces one still running unless that one is still
        moving the view further than `strength`. A negative `strength`, or a
        `seconds` that is not more than 0, stops the program.

        ```mojo
        # In `update`:
        if self.player.landed_hard():
            canvas.camera.shake(strength=8, seconds=0.3)
        ```
        """
        if not Float64(strength) >= 0:
            _stop(
                "Camera.shake",
                String("strength must be 0 or more, got ", Float64(strength)),
                call_location(),
            )
        if not Float64(seconds) > 0:
            _stop(
                "Camera.shake",
                String("seconds must be more than 0, got ", Float64(seconds)),
                call_location(),
            )
        var now = _scaled_now()
        if self._has_shaken() and self._shake_amplitude(now) > Float64(
            strength
        ):
            return
        self._shake_start = now
        self._shake_strength = Float64(strength)
        self._shake_seconds = Float64(seconds)

    def transform(self) -> Transform:
        """The camera as a `Transform` from world space to screen space: it
        moves `position` to the origin, turns the world back by `rotation`,
        zooms about it by `zoom`, then moves it by the shake, if any."""
        var offset = Vector(0, 0)
        var turn = 0.0
        if self._has_shaken():
            var now = _scaled_now()
            offset = self._shake_offset(now)
            turn = self._shake_turn(now)
        return Transform(
            translation=offset,
            scale=self._zoom,
            rotation=-(self._rotation + turn),
        ) @ Transform(translation=Vector(-self.position.x, -self.position.y))

    def to_world(self, screen: Point) -> Point:
        """A screen-space point (`app.input.mouse_position`, say) into world space.

        The inverse of `transform()`, done in arithmetic rather than through a
        general matrix inverse. It includes the shake, so it says what is
        under a screen point as the screen shows it.
        """
        if not self._has_shaken():
            return self._to_world(screen, Vector(0, 0), 0.0)
        var now = _scaled_now()
        return self._to_world(
            screen, self._shake_offset(now), self._shake_turn(now)
        )

    def to_screen(self, world: Point) -> Point:
        """A world-space point into screen space, the shake included."""
        if not self._has_shaken():
            return self._to_screen(world, Vector(0, 0), 0.0)
        var now = _scaled_now()
        return self._to_screen(
            world, self._shake_offset(now), self._shake_turn(now)
        )

    def _to_world(self, screen: Point, offset: Vector, turn: Float64) -> Point:
        var unscaled = (Vector(screen.x, screen.y) - offset) / self._zoom
        return self.position + unscaled.rotate(self._rotation + turn)

    def _to_screen(self, world: Point, offset: Vector, turn: Float64) -> Point:
        var turned = (world - self.position).rotate(-(self._rotation + turn))
        var moved = turned * self._zoom + offset
        return Point(moved.x, moved.y)

    def _parallax(self, factor: Float64) -> Camera:
        """This camera as a layer `factor` times as far away sees it: the
        position and the shake scaled by `factor`, the zoom raised to it, and
        the rotation kept. `canvas.parallax` draws through it."""
        var layer = self
        layer.position = Point(
            self.position.x * factor, self.position.y * factor
        )
        layer._zoom = pow(self._zoom, factor)
        layer._shake_strength = self._shake_strength * factor
        return layer

    def _has_shaken(self) -> Bool:
        """Whether a shake is running, or has finished but not been forgotten
        yet: only then does the view depend on the run's clock, which the
        camera otherwise never reads."""
        return self._shake_seconds != 0

    def _forget_finished_shake(mut self, now: Float64):
        """Clear the shake once it has run its course at `now`, so the camera
        stops reading the run's clock. The canvas calls it whenever it
        rebuilds its transform."""
        if (
            self._has_shaken()
            and now >= self._shake_start + self._shake_seconds
        ):
            self._shake_start = 0.0
            self._shake_strength = 0.0
            self._shake_seconds = 0.0

    def _shake_amplitude(self, now: Float64) -> Float64:
        """How far the shake moves the view at `now`: its strength, falling
        off with the square of the time left, so it settles gently."""
        if self._shake_seconds == 0:
            return 0.0
        var progress = (now - self._shake_start) / self._shake_seconds
        if progress < 0 or progress >= 1:
            return 0.0
        var left = 1 - progress
        return self._shake_strength * left * left

    def _shake_offset(self, now: Float64) -> Vector:
        var amplitude = self._shake_amplitude(now)
        if amplitude == 0:
            return Vector(0, 0)
        var t = (now - self._shake_start) * _SHAKE_FREQUENCY
        return Vector(_shake_noise(t, 0), _shake_noise(t, 1)) * amplitude

    def _shake_turn(self, now: Float64) -> Float64:
        var amplitude = self._shake_amplitude(now)
        if amplitude == 0:
            return 0.0
        var t = (now - self._shake_start) * _SHAKE_FREQUENCY
        return _shake_noise(t, 2) * amplitude * _SHAKE_TURN


comptime _SHAKE_FREQUENCY = 20.0
"""How many times a second the shake changes direction, roughly."""
comptime _SHAKE_TURN = 0.003
"""Radians the shake turns the view by, per screen unit of strength."""


def _shake_noise(t: Float64, channel: Int) -> Float64:
    """Smooth noise in -1..1 along `t`, a different curve for each
    `channel`: random values at whole numbers of `t`, eased between. The
    values come from a hash, so the same `t` always gives the same value."""
    var whole = floor(t)
    var i = Int(whole)
    var a = _hash_to_unit(i, channel)
    var b = _hash_to_unit(i + 1, channel)
    var f = t - whole
    var eased = f * f * (3 - 2 * f)
    return a + (b - a) * eased


def _hash_to_unit(i: Int, channel: Int) -> Float64:
    """A value in -1..1 that looks random, the same for the same arguments."""
    var h = (
        UInt64(i) * 0x9E3779B97F4A7C15 + UInt64(channel) * 0xBF58476D1CE4E5B9
    )
    h = (h ^ (h >> 30)) * 0xBF58476D1CE4E5B9
    h = (h ^ (h >> 27)) * 0x94D049BB133111EB
    h = h ^ (h >> 31)
    return Float64(h >> 11) / Float64(1 << 53) * 2 - 1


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
