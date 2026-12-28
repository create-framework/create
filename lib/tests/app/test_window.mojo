"""`Window`: the window's settings, read back after they are set, the pixel
density and the frame size it gives, the cursor, and the letterbox colour."""

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create.app.window import Window, _window
from create.app.cursor import Cursor
from create.app.window_mode import WindowMode
from create.color import Color
from create.drawing import Autoscale
from create.app._run_state import _reset_run


def test_the_switches_verbs_read_back_through_their_is_methods() raises -> None:
    _reset_run()
    Window.main().disable_resizing()
    assert_true(not Window.main().is_resizable())
    Window.main().enable_resizing()
    assert_true(Window.main().is_resizable())


def test_close_is_recorded_for_the_loop() raises -> None:
    _reset_run()
    Window.main().close()
    assert_true(_window()[]._closing)


def test_settings_read_back_their_defaults() raises -> None:
    _reset_run()
    assert_equal(Window.main().autoscale(), Autoscale.FIT)
    assert_equal(Window.main().cursor(), Cursor.ARROW)


def test_pixel_density_is_the_display_s_unless_set_lower() raises -> None:
    _reset_run()
    assert_equal(Window.main().display_density(), 1.0)
    assert_equal(Window.main().pixel_density(), 1.0)
    _window()[]._measure_display(640, 1280)
    assert_equal(Window.main().display_density(), 2.0)
    assert_equal(Window.main().pixel_density(), 2.0)
    Window.main().set_pixel_density(1.5)
    assert_equal(Window.main().pixel_density(), 1.5)


def test_pixel_density_above_the_display_s_reads_back_as_it() raises -> None:
    _reset_run()
    _window()[]._measure_display(640, 960)
    Window.main().set_pixel_density(4)
    assert_equal(Window.main().pixel_density(), 1.5)
    # Kept as asked for: a denser display draws at more of it.
    _window()[]._measure_display(640, 1280)
    assert_equal(Window.main().pixel_density(), 2.0)


def test_pixel_density_none_follows_the_display_again() raises -> None:
    _reset_run()
    _window()[]._measure_display(640, 960)
    Window.main().set_pixel_density(1)
    Window.main().set_pixel_density(None)
    assert_equal(Window.main().pixel_density(), 1.5)
    # Followed, not pinned: a denser display draws at its density.
    _window()[]._measure_display(640, 1280)
    assert_equal(Window.main().pixel_density(), 2.0)


def test_the_frame_is_the_drawable_at_the_display_s_density() raises -> None:
    _reset_run()
    _window()[]._measure_display(640, 1280)
    assert_equal(_window()[]._frame_size((1280, 720)), (1280, 720))
    Window.main().set_pixel_density(1)
    assert_equal(_window()[]._frame_size((1280, 720)), (640, 360))
    Window.main().set_pixel_density(0.001)
    assert_equal(_window()[]._frame_size((1280, 720)), (1, 1))


def test_the_frame_is_never_smaller_than_one_pixel() raises -> None:
    _reset_run()
    assert_equal(_window()[]._frame_size((0, 0)), (1, 1))


def test_a_fractional_density_rounds_the_frame() raises -> None:
    _reset_run()
    _window()[]._measure_display(800, 1000)  # 125%
    Window.main().set_pixel_density(1)
    assert_equal(_window()[]._frame_size((1000, 625)), (800, 500))
    Window.main().set_pixel_density(1.1)
    assert_equal(_window()[]._frame_size((1000, 625)), (880, 550))


def test_the_cursor_reads_back_what_was_set() raises -> None:
    _reset_run()
    Window.main().set_cursor(Cursor.CROSSHAIR)
    assert_equal(Window.main().cursor(), Cursor.CROSSHAIR)
    Window.main().set_cursor(Cursor.HIDDEN)
    assert_equal(Window.main().cursor(), Cursor.HIDDEN)


def test_a_cursor_prints_as_written() raises -> None:
    assert_equal(String(Cursor.CROSSHAIR), "Cursor.CROSSHAIR")
    assert_equal(String(Cursor.HIDDEN), "Cursor.HIDDEN")
    assert_equal(String(Cursor(99)), "Cursor(99)")
    assert_equal(String(Cursor(-1)), "Cursor(-1)")


def test_settings_read_back_what_was_set() raises -> None:
    _reset_run()
    Window.main().set_design_size(800, 600)
    Window.main().set_autoscale(Autoscale.EXTEND)
    var size = Window.main().design_size()
    assert_equal(size[0], 800)
    assert_equal(size[1], 600)
    assert_equal(Window.main().autoscale(), Autoscale.EXTEND)


def test_the_title_resizing_and_mode_read_back_what_was_set() raises -> None:
    _reset_run()
    assert_equal(Window.main().title(), "")
    assert_true(Window.main().is_resizable())
    Window.main().set_title("Score: 3")
    Window.main().set_resizable(False)
    assert_equal(Window.main().title(), "Score: 3")
    assert_true(not Window.main().is_resizable())
    assert_equal(Window.main().mode(), WindowMode.WINDOWED)
    Window.main().set_mode(WindowMode.BORDERLESS)
    assert_equal(Window.main().mode(), WindowMode.BORDERLESS)


def test_cursor_from_name() raises -> None:
    assert_equal(Cursor.from_name("hand").value(), Cursor.HAND)
    assert_equal(Cursor.from_name("Not_Allowed").value(), Cursor.NOT_ALLOWED)
    assert_equal(Cursor.from_name("HIDDEN").value(), Cursor.HIDDEN)
    assert_false(Cursor.from_name("pointer"))


def test_the_letterbox_colour_reads_back_what_was_set() raises -> None:
    _reset_run()
    assert_equal(Window.main().letterbox_color(), Color.BLACK)
    Window.main().set_letterbox_color(Color.RED)
    assert_equal(Window.main().letterbox_color(), Color.RED)


def test_a_cursor_request_lapses_with_its_frame() raises -> None:
    _reset_run()
    _window()[]._request_cursor(Cursor.HAND)
    assert_true(_window()[]._cursor_requested)
    assert_equal(Window.main().cursor(), Cursor.ARROW)
    _window()[]._start_frame()
    assert_false(_window()[]._cursor_requested)


def test_switching_to_fullscreen_remembers_the_mode_before_it() raises -> None:
    _reset_run()
    Window.main().set_mode(WindowMode.MAXIMIZED)
    Window.main().set_mode(WindowMode.FULLSCREEN)
    Window.main().set_mode(WindowMode.FULLSCREEN)
    assert_equal(_window()[]._mode_before_fullscreen, WindowMode.MAXIMIZED)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
