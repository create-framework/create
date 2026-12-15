"""`Context`'s own bookkeeping: advancing a frame, publishing the run clock
and folding the events that reach the window's and the input's state. The
window's settings are tested in `test_window.mojo`, the time's in
`tests/time/test_time.mojo`."""

from std.testing import (
    TestSuite,
    assert_equal,
    assert_almost_equal,
    assert_false,
    assert_true,
)

from create.app.context import Context
from create.time._run_clock import _scaled_now, _real_now, _set_run_clock
from create.app._events import apply_events
from create.drawing._viewport import Viewport
from create.app._window.event import ClipboardChanged, Event, Exposed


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


def test_the_clipboard_follows_the_system() raises -> None:
    var context = Context()
    context.input.set_clipboard("mine")
    # Another program's copy arrives as an event.
    var events: List[Event] = [ClipboardChanged("theirs")]
    _ = apply_events(events, Viewport(), context)
    assert_equal(context.input.clipboard(), "theirs")


def test_exposure_lasts_the_frame_it_arrives_in() raises -> None:
    var context = Context()
    var events: List[Event] = [Exposed()]
    _ = apply_events(events, Viewport(), context)
    assert_true(context.window._exposed)
    _ = apply_events(List[Event](), Viewport(), context)
    assert_false(context.window._exposed)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
