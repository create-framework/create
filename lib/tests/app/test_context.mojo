"""`Context`'s own bookkeeping: advancing a frame and publishing the run
clock, the dials the loop reads after `update` returns, and reading every dial
back. The time's own settings are tested in `tests/time/test_time.mojo`."""

from std.testing import (
    TestSuite,
    assert_equal,
    assert_almost_equal,
    assert_false,
    assert_true,
)

from create.app.context import Context
from create.time._run_clock import _scaled_now, _real_now, _set_run_clock
from create.app.cursor import Cursor
from create.app._events import apply_events
from create.drawing._viewport import Viewport
from create.app._window.event import ClipboardChanged, Event, Exposed
from create.app.window_mode import WindowMode
from create.drawing import Autoscale


def test_advancing_a_frame_counts_it_and_ticks_the_clock() raises -> None:
    var context = Context()
    context.time._start(1_000_000_000)
    context._advance_frame(1_016_000_000)
    assert_equal(context.time.frame_count(), 1)
    assert_almost_equal(context.time.delta, 0.016)
    context._advance_frame(1_048_000_000)
    assert_equal(context.time.frame_count(), 2)


def test_a_new_context_starts_the_run_clock_at_zero() raises -> None:
    _set_run_clock(5.0, 5.0)
    _ = Context()
    assert_equal(_scaled_now(), 0.0)
    assert_equal(_real_now(), 0.0)


def test_advancing_a_frame_publishes_the_run_clock() raises -> None:
    var context = Context()
    context.time._start(1_000_000_000)
    context._advance_frame(1_250_000_000)
    assert_almost_equal(_scaled_now(), 0.25)
    assert_almost_equal(_real_now(), 0.25)


def test_time_scale_scales_the_next_tick_and_the_run_clock() raises -> None:
    var context = Context()
    context.time._start(0)
    context.time.set_scale(0.5)
    assert_equal(context.time.scale(), 0.5)
    context._advance_frame(200_000_000)
    assert_almost_equal(context.time.delta, 0.1)
    assert_almost_equal(context.time.real_delta, 0.2)
    assert_almost_equal(_scaled_now(), 0.1)
    assert_almost_equal(_real_now(), 0.2)


def test_the_switches_verbs_read_back_through_their_is_methods() raises -> None:
    var context = Context()
    context.disable_resizing()
    assert_true(not context.is_resizable())
    context.enable_resizing()
    assert_true(context.is_resizable())
    context.lock_mouse()
    assert_true(context.is_mouse_locked())
    context.unlock_mouse()
    assert_true(not context.is_mouse_locked())
    context.enable_text_input()
    assert_true(context.is_text_input_enabled())
    context.disable_text_input()
    assert_true(not context.is_text_input_enabled())


def test_quit_is_recorded_on_the_context() raises -> None:
    var context = Context()
    context.quit()
    assert_true(context._quit)


def test_dials_read_back_their_defaults() raises -> None:
    var context = Context()
    assert_equal(context.autoscale(), Autoscale.FIT)
    assert_equal(context.time.max_frame_rate(), 0)
    assert_equal(context.cursor(), Cursor.ARROW)


def test_pixel_density_is_the_display_s_unless_set_lower() raises -> None:
    var context = Context()
    assert_equal(context.display_density(), 1.0)
    assert_equal(context.pixel_density(), 1.0)
    context._measure_display(640, 1280)
    assert_equal(context.display_density(), 2.0)
    assert_equal(context.pixel_density(), 2.0)
    context.set_pixel_density(1.5)
    assert_equal(context.pixel_density(), 1.5)


def test_pixel_density_above_the_display_s_reads_back_as_it() raises -> None:
    var context = Context()
    context._measure_display(640, 960)
    context.set_pixel_density(4)
    assert_equal(context.pixel_density(), 1.5)
    # Kept as asked for: a denser display draws at more of it.
    context._measure_display(640, 1280)
    assert_equal(context.pixel_density(), 2.0)


def test_pixel_density_none_follows_the_display_again() raises -> None:
    var context = Context()
    context._measure_display(640, 960)
    context.set_pixel_density(1)
    context.set_pixel_density(None)
    assert_equal(context.pixel_density(), 1.5)
    # Followed, not pinned: a denser display draws at its density.
    context._measure_display(640, 1280)
    assert_equal(context.pixel_density(), 2.0)


def test_the_frame_is_the_drawable_at_the_display_s_density() raises -> None:
    var context = Context()
    context._measure_display(640, 1280)
    assert_equal(context._frame_size((1280, 720)), (1280, 720))
    context.set_pixel_density(1)
    assert_equal(context._frame_size((1280, 720)), (640, 360))
    context.set_pixel_density(0.001)
    assert_equal(context._frame_size((1280, 720)), (1, 1))


def test_the_frame_is_never_smaller_than_one_pixel() raises -> None:
    var context = Context()
    assert_equal(context._frame_size((0, 0)), (1, 1))


def test_a_fractional_density_rounds_the_frame() raises -> None:
    var context = Context()
    context._measure_display(800, 1000)  # 125%
    context.set_pixel_density(1)
    assert_equal(context._frame_size((1000, 625)), (800, 500))
    context.set_pixel_density(1.1)
    assert_equal(context._frame_size((1000, 625)), (880, 550))


def test_the_cursor_reads_back_what_was_set() raises -> None:
    var context = Context()
    context.set_cursor(Cursor.CROSSHAIR)
    assert_equal(context.cursor(), Cursor.CROSSHAIR)
    context.set_cursor(Cursor.HIDDEN)
    assert_equal(context.cursor(), Cursor.HIDDEN)


def test_a_cursor_prints_as_written() raises -> None:
    assert_equal(String(Cursor.CROSSHAIR), "Cursor.CROSSHAIR")
    assert_equal(String(Cursor.HIDDEN), "Cursor.HIDDEN")
    assert_equal(String(Cursor(99)), "Cursor(99)")
    assert_equal(String(Cursor(-1)), "Cursor(-1)")


def test_dials_read_back_what_was_set() raises -> None:
    var context = Context()
    context.set_design_size(800, 600)
    context.set_autoscale(Autoscale.EXTEND)
    var size = context.design_size()
    assert_equal(size[0], 800)
    assert_equal(size[1], 600)
    assert_equal(context.autoscale(), Autoscale.EXTEND)


def test_window_dials_read_back_what_was_set() raises -> None:
    var context = Context()
    assert_equal(context.title(), "")
    assert_true(context.is_resizable())
    context.set_title("Score: 3")
    context.set_resizable(False)
    assert_equal(context.title(), "Score: 3")
    assert_true(not context.is_resizable())
    assert_equal(context.window_mode(), WindowMode.WINDOWED)
    context.set_window_mode(WindowMode.BORDERLESS)
    assert_equal(context.window_mode(), WindowMode.BORDERLESS)


def test_cursor_from_name() raises -> None:
    assert_equal(Cursor.from_name("hand").value(), Cursor.HAND)
    assert_equal(Cursor.from_name("Not_Allowed").value(), Cursor.NOT_ALLOWED)
    assert_equal(Cursor.from_name("HIDDEN").value(), Cursor.HIDDEN)
    assert_false(Cursor.from_name("pointer"))


def test_clipboard_reads_back_and_follows_the_system() raises -> None:
    var context = Context()
    assert_equal(context.clipboard(), "")
    context.set_clipboard("mine")
    assert_equal(context.clipboard(), "mine")
    # Another program's copy arrives as an event.
    var events: List[Event] = [ClipboardChanged("theirs")]
    _ = apply_events(events, Viewport(), context)
    assert_equal(context.clipboard(), "theirs")


def test_exposure_lasts_the_frame_it_arrives_in() raises -> None:
    var context = Context()
    var events: List[Event] = [Exposed()]
    _ = apply_events(events, Viewport(), context)
    assert_true(context._exposed)
    _ = apply_events(List[Event](), Viewport(), context)
    assert_false(context._exposed)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
