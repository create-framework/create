"""`Window`: the window's settings, read back after they are set, the pixel
density and the frame size it gives, the cursor, and the letterbox colour."""

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create.app.window import Window
from create.app.cursor import Cursor
from create.app.window_mode import WindowMode
from create.color import Color
from create.drawing import Autoscale


def test_the_switches_verbs_read_back_through_their_is_methods() raises -> None:
    var window = Window()
    window.disable_resizing()
    assert_true(not window.is_resizable())
    window.enable_resizing()
    assert_true(window.is_resizable())


def test_close_is_recorded_for_the_loop() raises -> None:
    var window = Window()
    window.close()
    assert_true(window._closing)


def test_settings_read_back_their_defaults() raises -> None:
    var window = Window()
    assert_equal(window.autoscale(), Autoscale.FIT)
    assert_equal(window.cursor(), Cursor.ARROW)


def test_frames_are_drawn_at_the_display_s_density_unless_lower() raises -> (
    None
):
    var window = Window()
    assert_equal(window.display_density(), 1.0)
    assert_equal(window._drawn_density(), 1.0)
    window._measure_display(640, 1280)
    assert_equal(window.display_density(), 2.0)
    assert_equal(window._drawn_density(), 2.0)
    window.set_pixel_density(1.5)
    assert_equal(window._drawn_density(), 1.5)


def test_a_density_above_the_display_s_is_drawn_at_it() raises -> None:
    var window = Window()
    window._measure_display(640, 960)
    window.set_pixel_density(4)
    assert_equal(window._drawn_density(), 1.5)
    # Kept as asked for: a denser display draws at more of it.
    assert_equal(window.pixel_density().value(), 4.0)
    window._measure_display(640, 1280)
    assert_equal(window._drawn_density(), 2.0)


def test_pixel_density_none_follows_the_display_again() raises -> None:
    var window = Window()
    window._measure_display(640, 960)
    window.set_pixel_density(1)
    window.set_pixel_density(None)
    assert_equal(window._drawn_density(), 1.5)
    # Followed, not pinned: a denser display draws at its density.
    window._measure_display(640, 1280)
    assert_equal(window._drawn_density(), 2.0)


def test_pixel_density_can_be_put_back() raises -> None:
    var window = Window()
    window._measure_display(640, 960)
    var following = window.pixel_density()
    assert_false(following)
    window.set_pixel_density(1)
    var lowered = window.pixel_density()
    window.set_pixel_density(following)
    # Following the display again, not pinned at the density it had.
    window._measure_display(640, 1280)
    assert_equal(window._drawn_density(), 2.0)
    window.set_pixel_density(lowered)
    assert_equal(window._drawn_density(), 1.0)


def test_the_frame_is_the_drawable_at_the_display_s_density() raises -> None:
    var window = Window()
    window._measure_display(640, 1280)
    assert_equal(window._frame_size((1280, 720)), (1280, 720))
    window.set_pixel_density(1)
    assert_equal(window._frame_size((1280, 720)), (640, 360))
    window.set_pixel_density(0.001)
    assert_equal(window._frame_size((1280, 720)), (1, 1))


def test_the_frame_is_never_smaller_than_one_pixel() raises -> None:
    var window = Window()
    assert_equal(window._frame_size((0, 0)), (1, 1))


def test_a_fractional_density_rounds_the_frame() raises -> None:
    var window = Window()
    window._measure_display(800, 1000)  # 125%
    window.set_pixel_density(1)
    assert_equal(window._frame_size((1000, 625)), (800, 500))
    window.set_pixel_density(1.1)
    assert_equal(window._frame_size((1000, 625)), (880, 550))


def test_the_cursor_reads_back_what_was_set() raises -> None:
    var window = Window()
    window.set_cursor(Cursor.CROSSHAIR)
    assert_equal(window.cursor(), Cursor.CROSSHAIR)
    window.set_cursor(Cursor.HIDDEN)
    assert_equal(window.cursor(), Cursor.HIDDEN)


def test_a_cursor_prints_as_written() raises -> None:
    assert_equal(String(Cursor.CROSSHAIR), "Cursor.CROSSHAIR")
    assert_equal(String(Cursor.HIDDEN), "Cursor.HIDDEN")
    assert_equal(String(Cursor(99)), "Cursor(99)")
    assert_equal(String(Cursor(-1)), "Cursor(-1)")


def test_settings_read_back_what_was_set() raises -> None:
    var window = Window()
    window.set_design_size(800, 600)
    window.set_autoscale(Autoscale.EXTEND)
    var size = window.design_size()
    assert_equal(size[0], 800)
    assert_equal(size[1], 600)
    assert_equal(window.autoscale(), Autoscale.EXTEND)


def test_the_title_resizing_and_mode_read_back_what_was_set() raises -> None:
    var window = Window()
    assert_equal(window.title(), "")
    assert_true(window.is_resizable())
    window.set_title("Score: 3")
    window.set_resizable(False)
    assert_equal(window.title(), "Score: 3")
    assert_true(not window.is_resizable())
    assert_equal(window.mode(), WindowMode.WINDOWED)
    window.set_mode(WindowMode.BORDERLESS)
    assert_equal(window.mode(), WindowMode.BORDERLESS)


def test_cursor_from_name() raises -> None:
    assert_equal(Cursor.from_name("hand").value(), Cursor.HAND)
    assert_equal(Cursor.from_name("Not_Allowed").value(), Cursor.NOT_ALLOWED)
    assert_equal(Cursor.from_name("HIDDEN").value(), Cursor.HIDDEN)
    assert_false(Cursor.from_name("pointer"))


def test_window_mode_from_name() raises -> None:
    for mode in [
        WindowMode.WINDOWED,
        WindowMode.FULLSCREEN,
        WindowMode.BORDERLESS,
        WindowMode.MAXIMIZED,
    ]:
        var name = String(mode).removeprefix("WindowMode.")
        assert_equal(WindowMode.from_name(String(name)).value(), mode)
    assert_equal(
        WindowMode.from_name("fullscreen").value(), WindowMode.FULLSCREEN
    )
    assert_false(WindowMode.from_name("full screen"))


def test_autoscale_from_name() raises -> None:
    assert_equal(Autoscale.from_name("fit").value(), Autoscale.FIT)
    assert_equal(Autoscale.from_name("Extend").value(), Autoscale.EXTEND)
    assert_equal(Autoscale.from_name("OFF").value(), Autoscale.OFF)
    assert_false(Autoscale.from_name("stretch"))
    assert_equal(String(Autoscale(9)), "Autoscale(9)")


def test_the_letterbox_colour_reads_back_what_was_set() raises -> None:
    var window = Window()
    assert_equal(window.letterbox_color(), Color.BLACK)
    window.set_letterbox_color(Color.RED)
    assert_equal(window.letterbox_color(), Color.RED)


def test_a_cursor_request_lapses_with_its_frame() raises -> None:
    var window = Window()
    window._request_cursor(Cursor.HAND)
    assert_true(window._cursor_requested)
    assert_equal(window.cursor(), Cursor.ARROW)
    window._start_frame()
    assert_false(window._cursor_requested)


def test_switching_to_fullscreen_remembers_the_mode_before_it() raises -> None:
    var window = Window()
    window.set_mode(WindowMode.MAXIMIZED)
    window.set_mode(WindowMode.FULLSCREEN)
    window.set_mode(WindowMode.FULLSCREEN)
    assert_equal(window._mode_before_fullscreen, WindowMode.MAXIMIZED)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
