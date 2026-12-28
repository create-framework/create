"""The run's state as a whole: advancing a frame, folding in the events that
reach the window's and the input's state, and each run starting afresh. The
window's settings are tested in `test_window.mojo`, the time's in
`tests/time/test_time.mojo`."""

from std.testing import (
    TestSuite,
    assert_equal,
    assert_almost_equal,
    assert_false,
    assert_raises,
    assert_true,
)

from create import *

from create.time._time_state import _scaled_now, _real_now, _set_run_clock
from create.app._events import apply_events
from create.drawing._viewport import Viewport
from create.app._platform.event import ClipboardChanged, Event, Exposed
from create.time._time_state import _time
from create.app.window import _window
from create._running import _running
from create.app._run_state import _reset_run, _advance_frame


def test_advancing_a_frame_counts_it_and_ticks_the_clock() raises -> None:
    _reset_run()
    _time()[]._start(1_000_000_000)
    _advance_frame(1_016_000_000)
    assert_equal(Time.frame_count(), 1)
    assert_almost_equal(Time.delta(), 0.016)
    _advance_frame(1_048_000_000)
    assert_equal(Time.frame_count(), 2)


def test_a_reset_run_starts_the_clock_at_zero() raises -> None:
    _set_run_clock(5.0, 5.0)
    _reset_run()
    assert_equal(_scaled_now(), 0.0)
    assert_equal(_real_now(), 0.0)


def test_advancing_a_frame_moves_the_playheads_clock() raises -> None:
    _reset_run()
    _time()[]._start(1_000_000_000)
    _advance_frame(1_250_000_000)
    # A slow frame: scaled time moves on by the limit, real time by it all.
    assert_almost_equal(_scaled_now(), 0.1)
    assert_almost_equal(_real_now(), 0.25)


def test_time_scale_scales_the_next_tick_and_the_playheads_clock() raises -> (
    None
):
    _reset_run()
    _time()[]._start(0)
    Time.set_scale(0.5)
    assert_equal(Time.scale(), 0.5)
    _advance_frame(80_000_000)
    assert_almost_equal(Time.delta(), 0.04)
    assert_almost_equal(Time.real_delta(), 0.08)
    assert_almost_equal(_scaled_now(), 0.04)
    assert_almost_equal(_real_now(), 0.08)


def test_the_clipboard_follows_the_system() raises -> None:
    _reset_run()
    Input.set_clipboard("mine")
    # Another program's copy arrives as an event.
    var events: List[Event] = [ClipboardChanged("theirs")]
    _ = apply_events(events, Viewport())
    assert_equal(Input.clipboard(), "theirs")


def test_exposure_lasts_the_frame_it_arrives_in() raises -> None:
    _reset_run()
    var events: List[Event] = [Exposed()]
    _ = apply_events(events, Viewport())
    assert_true(_window()[]._exposed)
    _ = apply_events(List[Event](), Viewport())
    assert_false(_window()[]._exposed)


struct Changes(Program):
    """Changes a little of each part of the run's state, and paints red if it
    found any of it changed already."""

    def __init__(out self, mut canvas: Canvas) raises:
        var changed = (
            Time.is_paused()
            or Window.main().title() == "Changed"
            or Input.clipboard() == "changed"
            or Time.frame_count() != 1
        )
        canvas.background(Color.RED if changed else Color.BLUE)
        Time.pause()
        Window.main().set_title("Changed")
        Input.set_clipboard("changed")

    def update(mut self, mut canvas: Canvas) raises:
        pass


def test_each_run_starts_afresh() raises -> None:
    _reset_run()
    for _ in range(2):
        var image = run_headless[Changes](8, 8)
        assert_equal(image.pixel(4, 4), Color.BLUE)
    assert_false(Time.is_paused())
    assert_equal(Input.clipboard(), "")


struct Nests(Program):
    """Runs another program while it runs."""

    def __init__(out self, mut canvas: Canvas) raises:
        Window.main().set_title("Outer")
        Input.set_clipboard("outer")

    def update(mut self, mut canvas: Canvas) raises:
        var before = Time.elapsed()
        _ = run_headless[Changes](8, 8, frames=5)
        var kept = (
            Window.main().title() == "Outer"
            and Input.clipboard() == "outer"
            and not Time.is_paused()
            and Time.elapsed() == before
        )
        canvas.background(Color.BLUE if kept else Color.RED)


def test_a_run_inside_a_run_leaves_the_outer_one_alone() raises -> None:
    var image = run_headless[Nests](8, 8, frames=3)
    assert_equal(image.pixel(4, 4), Color.BLUE)


struct Raises(Program):
    def __init__(out self, mut canvas: Canvas) raises:
        Time.pause()
        raise Error("no level")

    def update(mut self, mut canvas: Canvas) raises:
        pass


def test_a_run_that_raises_puts_the_state_back() raises -> None:
    _reset_run()
    _running()[] = False
    with assert_raises(contains="no level"):
        _ = run_headless[Raises](8, 8)
    assert_false(Time.is_paused())
    assert_false(_running()[])


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
