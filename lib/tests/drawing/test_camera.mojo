# Camera tests: the matrix composition through run_headless (pixels prove the
# pipeline), plus Camera's own arithmetic in isolation.

from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_true,
)

from create import *
from create.app.headless import run_headless
from create.math.point import Point
from create.time._run_clock import _set_run_clock


struct IdentityCameraRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.camera = Camera()
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0.0, 0.0), 20.0, 20.0)


def test_identity_camera_matches_no_camera() raises -> None:
    # Default Camera() is identity, so this must match plain-rect rendering
    # exactly — a regression guard on the new base @ camera @ user pipeline.
    var m = run_headless[IdentityCameraRect](width=100, height=100)
    assert_equal(m.pixel(50, 50), Color.RED)
    assert_equal(m.pixel(41, 41), Color.RED)
    assert_equal(m.pixel(58, 58), Color.RED)
    assert_equal(m.pixel(38, 38), Color.BLACK)


struct PannedCameraRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.camera = Camera(Point(20.0, 0.0), 1.0)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0.0, 0.0), 20.0, 20.0)


def test_camera_position_pans_world_content() raises -> None:
    # A rect rendered at world (0, 0) with the camera centred on world (20, 0)
    # lands 20 units left of screen centre, i.e. at pixel (30, 50).
    var m = run_headless[PannedCameraRect](width=100, height=100)
    assert_equal(m.pixel(30, 50), Color.RED)
    assert_equal(m.pixel(50, 50), Color.BLACK)


struct ZoomedCameraRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.camera = Camera(Point(0.0, 0.0), 2.0)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0.0, 0.0), 20.0, 20.0)


def test_camera_zoom_scales_world_content() raises -> None:
    # A 20x20 rect at 2x zoom covers 40x40 screen pixels, so a point 15px from
    # centre (inside the zoomed footprint, outside the unzoomed one) is now
    # covered.
    var m = run_headless[ZoomedCameraRect](width=100, height=100)
    assert_equal(m.pixel(65, 50), Color.RED)


struct OverlayIgnoresCamera(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.camera = Camera(Point(50.0, 0.0), 1.0)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        with canvas.overlay():
            canvas.rectangle((0.0, 0.0), 20.0, 20.0)


def test_overlay_ignores_the_active_camera() raises -> None:
    # Despite the camera panning 50 world units, the overlaid rect still
    # lands centred on screen — overlay renders in screen space regardless.
    var m = run_headless[OverlayIgnoresCamera](width=100, height=100)
    assert_equal(m.pixel(50, 50), Color.RED)
    assert_equal(m.pixel(0, 50), Color.BLACK)


struct OverlayRestoresCamera(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.camera = Camera(Point(20.0, 0.0), 1.0)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        with canvas.overlay():
            pass
        # The camera set before overlay() must still be active afterwards.
        canvas.rectangle((0.0, 0.0), 20.0, 20.0)


def test_overlay_restores_the_camera_on_exit() raises -> None:
    var m = run_headless[OverlayRestoresCamera](width=100, height=100)
    assert_equal(m.pixel(30, 50), Color.RED)
    assert_equal(m.pixel(50, 50), Color.BLACK)


def test_to_world_and_to_screen_round_trip() raises -> None:
    var camera = Camera(Point(10.0, -5.0), 2.0)
    var screen = Point(30.0, 40.0)
    var world = camera.to_world(screen)
    var back = camera.to_screen(world)
    assert_almost_equal(back.x, screen.x)
    assert_almost_equal(back.y, screen.y)


def test_to_world_accounts_for_position_and_zoom() raises -> None:
    var camera = Camera(Point(100.0, 0.0), 2.0)
    # Screen origin maps to the camera's own world position.
    var world = camera.to_world(Point(0.0, 0.0))
    assert_almost_equal(world.x, 100.0)
    assert_almost_equal(world.y, 0.0)


def test_camera_writes_keyword_form() raises -> None:
    assert_equal(
        String(Camera(Point(1.0, 2.0), 1.5)),
        "Camera(position=Point(1.0, 2.0), zoom=1.5, rotation=0.0)",
    )


def test_setting_zoom_changes_the_view() raises:
    var camera = Camera()
    assert_equal(camera.zoom(), 1.0)
    camera.set_zoom(2)
    assert_equal(camera.zoom(), 2.0)
    assert_equal(camera.to_screen(Point(2, 3)), Point(4, 6))


struct CameraSetInInit(Program):
    """Sets the camera once, in `__init__`, and never again."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0
        canvas.camera = Camera(Point(20.0, 0.0), 1.0)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0.0, 0.0), 20.0, 20.0)


def test_a_camera_set_in_init_lasts_into_later_frames() raises -> None:
    # Panned 20 units right in `__init__`: the square at the origin lands 20
    # pixels left of the centre in frame 3 as in frame 1.
    var m = run_headless[CameraSetInInit](width=100, height=100, frames=3)
    assert_equal(m.pixel(30, 50), Color.RED)
    assert_equal(m.pixel(50, 50), Color.BLACK)


struct CameraMovedMidFrame(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.camera = Camera()
        canvas.rectangle((0.0, 30.0), 10.0, 10.0)
        # Moved by assigning a field: the canvas notices at the next draw.
        canvas.camera.position = Point(20.0, 0.0)
        canvas.fill(Color.BLUE)
        canvas.rectangle((0.0, -30.0), 10.0, 10.0)


def test_moving_the_camera_mid_frame_moves_only_what_follows() raises -> None:
    var m = run_headless[CameraMovedMidFrame](width=100, height=100)
    # The first square, above the centre, is where no camera puts it.
    assert_equal(m.pixel(50, 20), Color.RED)
    # The second, below, is 20 pixels left of where it would be.
    assert_equal(m.pixel(30, 80), Color.BLUE)
    assert_equal(m.pixel(50, 80), Color.BLACK)


struct OverlayRestoresAMovedCamera(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.camera = Camera()
        canvas.rectangle((0.0, 0.0), 1.0, 1.0)  # builds the transform
        canvas.camera.position = Point(20.0, 0.0)  # not drawn with yet
        with canvas.overlay():
            assert_equal(canvas.camera, Camera())
        assert_equal(canvas.camera.position, Point(20.0, 0.0))
        canvas.rectangle((0.0, 0.0), 20.0, 20.0)


def test_overlay_restores_a_camera_moved_just_before_it() raises -> None:
    var m = run_headless[OverlayRestoresAMovedCamera](width=100, height=100)
    assert_equal(m.pixel(30, 50), Color.RED)
    assert_equal(m.pixel(55, 50), Color.BLACK)


def test_an_offscreen_canvas_draws_through_its_camera() raises -> None:
    var canvas = Canvas(100, 60, antialiasing=Antialiasing.OFF)
    canvas.camera.position = Point(20.0, 0.0)
    with canvas.style(fill=Color.RED, stroke_enabled=False):
        canvas.rectangle((0.0, 0.0), 10.0, 10.0)
    assert_equal(canvas.color_at((-20.0, 0.0)), Color.RED)
    assert_equal(canvas.color_at((0.0, 0.0)), Color.TRANSPARENT)
    # The camera lasts between uses of the canvas.
    assert_equal(canvas.camera.position, Point(20.0, 0.0))


def test_cameras_are_equal_when_their_values_are() raises -> None:
    assert_true(Camera(Point(1.0, 2.0), 2.0) == Camera(Point(1.0, 2.0), 2.0))
    assert_true(Camera(Point(1.0, 2.0), 2.0) != Camera(Point(1.0, 2.0), 3.0))
    assert_true(Camera(Point(1.0, 2.0)) != Camera(Point(1.0, 3.0)))


def _assert_points_close(got: Point, expected: Point) raises:
    assert_almost_equal(got.x, expected.x, atol=1e-9)
    assert_almost_equal(got.y, expected.y, atol=1e-9)


def test_a_turned_camera_round_trips_and_matches_its_transform() raises:
    var camera = Camera(Point(10.0, -5.0), zoom=2.0, rotation=0.7)
    var world = Point(3.0, 8.0)
    _assert_points_close(camera.to_world(camera.to_screen(world)), world)
    _assert_points_close(
        camera.transform().apply(world), camera.to_screen(world)
    )


def test_a_quarter_turn_turns_the_world_clockwise_on_screen() raises:
    # The view turns counter-clockwise, so a point to the camera's right
    # appears below the centre.
    var camera = Camera()
    camera.set_rotation(PI / 2)
    assert_almost_equal(camera.rotation(), PI / 2)
    _assert_points_close(camera.to_screen(Point(10.0, 0.0)), Point(0.0, -10.0))
    _assert_points_close(camera.to_world(Point(0.0, 10.0)), Point(-10.0, 0.0))


struct TurnedCameraRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.camera = Camera(rotation=PI / 2)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((30.0, 0.0), 10.0, 10.0)


def test_a_shape_under_a_turned_camera_lands_turned() raises -> None:
    # World (30, 0) under a quarter turn is screen (0, -30): below the
    # centre, which is image row 80.
    var m = run_headless[TurnedCameraRect](width=100, height=100)
    assert_equal(m.pixel(50, 80), Color.RED)
    assert_equal(m.pixel(80, 50), Color.BLACK)


def test_rotation_is_part_of_equality() raises:
    assert_true(Camera(rotation=1.0) != Camera())


def test_zooming_about_a_point_keeps_the_world_point_under_it() raises:
    var about = Point(120.0, -40.0)
    for zoom in [3.0, 0.4]:
        var camera = Camera(Point(10.0, 5.0), zoom=1.5, rotation=0.3)
        var before = camera.to_world(about)
        camera.set_zoom(zoom, about=about)
        assert_almost_equal(camera.zoom(), zoom)
        _assert_points_close(camera.to_world(about), before)


def test_zooming_without_about_leaves_the_position() raises:
    var camera = Camera(Point(10.0, 5.0))
    camera.set_zoom(3)
    assert_equal(camera.position, Point(10.0, 5.0))


def test_following_for_a_half_life_closes_half_the_gap() raises:
    var camera = Camera()
    camera.follow(Point(100.0, -40.0), 0.25, half_life=0.25)
    _assert_points_close(camera.position, Point(50.0, -20.0))


def test_following_is_the_same_at_any_frame_rate() raises:
    var two_steps = Camera()
    two_steps.follow(Point(100.0, 0.0), 0.05)
    two_steps.follow(Point(100.0, 0.0), 0.05)
    var one_step = Camera()
    one_step.follow(Point(100.0, 0.0), 0.1)
    _assert_points_close(two_steps.position, one_step.position)


def test_following_for_no_time_stays_put() raises:
    var camera = Camera(Point(5.0, 5.0))
    camera.follow(Point(100.0, 0.0), 0)
    assert_equal(camera.position, Point(5.0, 5.0))


def test_a_target_inside_the_dead_zone_leaves_the_camera_still() raises:
    var camera = Camera(Point(10.0, 0.0))
    camera.follow(Point(40.0, 20.0), 1.0, dead_zone=Rectangle((0, 0), 100, 60))
    assert_equal(camera.position, Point(10.0, 0.0))


def test_a_target_outside_the_dead_zone_is_followed_to_its_edge() raises:
    # The target is 30 units right of the zone's edge, at zoom 2: 15 world
    # units. After a half-life, the camera has moved half of that.
    var camera = Camera(zoom=2.0)
    camera.follow(
        Point(65.0, 0.0),
        0.15,
        dead_zone=Rectangle((0, 0), 200, 60),
        half_life=0.15,
    )
    _assert_points_close(camera.position, Point(7.5, 0.0))


def _offscreen() raises -> Canvas:
    """100 by 60 screen units: the view at zoom 1."""
    return Canvas(100, 60, antialiasing=Antialiasing.OFF)


def test_the_view_is_the_screen_through_the_camera() raises:
    var canvas = _offscreen()
    var view = canvas.view()
    assert_equal(view.position, Point(0, 0))
    assert_equal(view.width, 100.0)
    assert_equal(view.height, 60.0)
    canvas.camera = Camera(Point(30.0, -10.0), zoom=2.0, rotation=0.5)
    view = canvas.view()
    _assert_points_close(view.position, Point(30.0, -10.0))
    assert_almost_equal(view.width, 50.0)
    assert_almost_equal(view.height, 30.0)
    assert_almost_equal(view.rotation, 0.5)


def test_the_view_inside_an_overlay_is_the_screen() raises:
    var canvas = _offscreen()
    canvas.camera = Camera(Point(30.0, -10.0), zoom=2.0)
    with canvas.overlay():
        var view = canvas.view()
        assert_equal(view.position, Point(0, 0))
        assert_equal(view.width, 100.0)


def test_keeping_inside_the_world_stops_at_each_edge() raises:
    var canvas = _offscreen()
    var world = Rectangle(Point(0, 0), 400, 200)  # -200..200 by -100..100
    canvas.camera.position = Point(500.0, 0.0)
    canvas.camera.keep_inside(world, canvas.bounds())
    assert_equal(canvas.camera.position, Point(150.0, 0.0))
    canvas.camera.position = Point(-500.0, -500.0)  # a corner
    canvas.camera.keep_inside(world, canvas.bounds())
    assert_equal(canvas.camera.position, Point(-150.0, -70.0))
    canvas.camera.position = Point(20.0, 10.0)  # already inside
    canvas.camera.keep_inside(world, canvas.bounds())
    assert_equal(canvas.camera.position, Point(20.0, 10.0))


def test_a_world_smaller_than_the_view_is_centred() raises:
    var canvas = _offscreen()
    var world = Rectangle(Point(40, 0), 60, 400)  # narrower than 100
    canvas.camera.position = Point(-300.0, 0.0)
    canvas.camera.keep_inside(world, canvas.bounds())
    assert_equal(canvas.camera.position, Point(40.0, 0.0))


def test_a_turned_view_keeps_its_bounding_box_inside() raises:
    # A quarter turn swaps the view's width and height.
    var canvas = _offscreen()
    var world = Rectangle(Point(0, 0), 400, 200)
    canvas.camera = Camera(Point(500.0, 500.0), rotation=PI / 2)
    canvas.camera.keep_inside(world, canvas.bounds())
    _assert_points_close(canvas.camera.position, Point(170.0, 50.0))


def test_a_shake_moves_the_view_only_while_it_lasts() raises:
    _set_run_clock(10.0, 10.0)
    var camera = Camera(Point(5.0, 5.0))
    var still = camera.to_screen(Point(0, 0))
    camera.shake(strength=8, seconds=0.5)
    _set_run_clock(10.1, 10.1)
    var shaken = camera.to_screen(Point(0, 0))
    assert_true(shaken.distance(still) > 0.01)
    assert_true(shaken.distance(still) <= 8.0 * 1.01)
    # The shake leaves the position alone, and inverts like the rest.
    assert_equal(camera.position, Point(5.0, 5.0))
    _assert_points_close(camera.to_world(shaken), Point(0, 0))
    _assert_points_close(camera.transform().apply(Point(0, 0)), shaken)
    _set_run_clock(10.5, 10.5)
    _assert_points_close(camera.to_screen(Point(0, 0)), still)
    _set_run_clock(0.0, 0.0)


def test_the_same_moment_shakes_the_same_way() raises:
    _set_run_clock(3.0, 3.0)
    var first = Camera()
    first.shake(strength=8, seconds=1)
    var second = Camera()
    second.shake(strength=8, seconds=1)
    _set_run_clock(3.37, 3.37)
    _assert_points_close(
        first.to_screen(Point(10, 0)), second.to_screen(Point(10, 0))
    )
    _set_run_clock(0.0, 0.0)


def test_a_weaker_shake_leaves_a_stronger_one_running() raises:
    _set_run_clock(1.0, 1.0)
    var camera = Camera()
    camera.shake(strength=10, seconds=1)
    var strong = camera
    _set_run_clock(1.1, 1.1)
    camera.shake(strength=2, seconds=1)
    assert_true(camera == strong)
    camera.shake(strength=20, seconds=1)
    assert_true(camera != strong)
    _set_run_clock(0.0, 0.0)


def test_an_offscreen_canvas_follows_a_shake_as_time_moves() raises:
    # The camera's value doesn't change while it shakes, so the canvas has
    # to notice the clock moving.
    _set_run_clock(2.0, 2.0)
    var canvas = Canvas(100, 60, antialiasing=Antialiasing.OFF)
    canvas.camera.shake(strength=10, seconds=1)
    var before = canvas.to_screen(Point(0, 0))
    _set_run_clock(2.2, 2.2)
    var after = canvas.to_screen(Point(0, 0))
    assert_true(after.distance(before) > 0.01)
    _assert_points_close(
        canvas._current_transform().apply(Point(0, 0)),
        Point(after.x + 50, 30 - after.y),
    )
    _set_run_clock(0.0, 0.0)


def test_a_finished_shake_stops_the_canvas_reading_the_clock() raises:
    # Once the shake is over, the canvas forgets it, so a draw no longer
    # checks the run's clock.
    _set_run_clock(4.0, 4.0)
    var canvas = Canvas(100, 60, antialiasing=Antialiasing.OFF)
    canvas.camera.shake(strength=10, seconds=1)
    _set_run_clock(4.5, 4.5)
    canvas._check_camera()
    assert_true(canvas.camera._has_shaken())
    _set_run_clock(5.0, 5.0)
    canvas._check_camera()
    assert_true(not canvas.camera._has_shaken())
    assert_true(canvas.camera == Camera())
    assert_true(not canvas._camera_changed())
    _set_run_clock(0.0, 0.0)


def test_parallax_scales_how_far_a_layer_moves() raises:
    var canvas = _offscreen()
    canvas.camera = Camera(Point(100.0, 40.0), zoom=4.0, rotation=0.3)
    with canvas.parallax(0):
        # A layer at 0 stays put whatever the camera does.
        assert_equal(canvas.camera.position, Point(0, 0))
        assert_almost_equal(canvas.camera.zoom(), 1.0)
        assert_almost_equal(canvas.camera.rotation(), 0.3)
    with canvas.parallax(0.5):
        _assert_points_close(canvas.camera.position, Point(50.0, 20.0))
        assert_almost_equal(canvas.camera.zoom(), 2.0)
    with canvas.parallax(1):
        assert_true(
            canvas.camera == Camera(Point(100.0, 40.0), zoom=4.0, rotation=0.3)
        )
    assert_equal(canvas.camera.position, Point(100.0, 40.0))


def _raise_inside_parallax(mut canvas: Canvas) raises:
    with canvas.parallax(0.5):
        raise Error("inside")


def test_parallax_restores_the_camera_after_a_raise() raises:
    var canvas = _offscreen()
    canvas.camera.position = Point(80.0, 0.0)
    try:
        _raise_inside_parallax(canvas)
    except:
        pass
    assert_equal(canvas.camera.position, Point(80.0, 0.0))
    _assert_points_close(canvas.to_screen(Point(80.0, 0.0)), Point(0, 0))


def test_parallax_and_overlay_nest_either_way() raises:
    var canvas = _offscreen()
    canvas.camera.position = Point(80.0, 0.0)
    with canvas.parallax(0.5):
        with canvas.overlay():
            assert_equal(canvas.camera, Camera())
        _assert_points_close(canvas.camera.position, Point(40.0, 0.0))
    with canvas.overlay():
        with canvas.parallax(0.5):
            assert_equal(canvas.camera, Camera())
    assert_equal(canvas.camera.position, Point(80.0, 0.0))


def test_a_parallax_layer_is_drawn_through_its_scaled_camera() raises:
    var canvas = _offscreen()
    canvas.camera.position = Point(40.0, 0.0)
    with canvas.parallax(0.5):
        with canvas.style(fill=Color.RED, stroke_enabled=False):
            canvas.rectangle((0.0, 0.0), 10.0, 10.0)
    # Half the camera's 40 units: the square is 20 units left of centre.
    assert_equal(canvas.color_at((-20.0, 0.0)), Color.RED)
    assert_equal(canvas.color_at((-40.0, 0.0)), Color.TRANSPARENT)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
