"""What a `Canvas` carries across the frame boundary, and what it must not.

A `Canvas` is rebuilt every frame from a `_PersistentCanvasState` and the
run's state, so each field is either read-only for the program,
written back by `_release`, or dropped. The dials themselves outlive the
frame in `Window`, which the loop reads at frame construction — so a dial
set mid-`update` applies to the *next* frame. These check that split
directly.
"""

from std.testing import (
    TestSuite,
    assert_equal,
    assert_almost_equal,
    assert_true,
)

from create import *
from create.drawing.canvas import Canvas, _PersistentCanvasState
from create.app.window import _window
from create.app._run_state import _reset_run, _new_canvas


def _state(pixel_w: Int, pixel_h: Int) raises -> _PersistentCanvasState:
    var state = _PersistentCanvasState()
    _window()[]._set_viewport(state, pixel_w, pixel_h)
    return state^


def test_release_does_not_write_the_viewport_back() raises -> None:
    # The loop owns the mapping — a frame that wrote its copy back would undo
    # a resize the loop handled while the frame was being rendered.
    _reset_run()
    var canvas = _new_canvas(_state(800, 600))
    canvas._view.set_size(1600, 1200)
    var state = canvas^._release()
    assert_equal(state._view.pixel_w, 800)
    assert_equal(state._view.pixel_h, 600)


def test_design_takes_effect_on_the_next_frame() raises -> None:
    # `design_size` writes to the so the frame already built
    # keeps reporting the size it was built with; the loop's next
    # `_set_viewport` is what publishes the new mapping.
    _reset_run()
    var state = _state(1600, 1200)
    var canvas = _new_canvas(state^)
    Window.main().set_design_size(800, 600)
    assert_equal(canvas.width(), 1600)
    state = canvas^._release()
    _window()[]._set_viewport(state, 1600, 1200)
    var next = _new_canvas(state^)
    assert_equal(next._view.autoscale, Autoscale.FIT)
    assert_equal(next.width(), 800)
    assert_equal(next.height(), 600)
    assert_almost_equal(next.pixel_scale(), 2.0)


def test_design_overrides_an_earlier_design() raises -> None:
    _reset_run()
    var state = _state(2000, 1000)
    Window.main().set_design_size(800, 600)
    Window.main().set_design_size(1000, 500)
    Window.main().set_autoscale(Autoscale.EXTEND)
    _window()[]._set_viewport(state, 2000, 1000)
    var next = _new_canvas(state^)
    assert_equal(next._view.autoscale, Autoscale.EXTEND)
    assert_almost_equal(next.pixel_scale(), 2.0)
    assert_equal(next.width(), 1000)
    assert_equal(next.height(), 500)


def test_extend_reports_a_fractional_size() raises -> None:
    # 1000 x 700 at the 7/6 scale 600 rows fix: 857.14 units wide, the
    # edges a half of it either side, and a whole-screen read rounds to
    # whole units.
    _reset_run()
    Window.main().set_design_size(800, 600)
    Window.main().set_autoscale(Autoscale.EXTEND)
    var canvas = _new_canvas(_state(1000, 700))
    assert_almost_equal(canvas.width(), 6000.0 / 7.0)
    assert_almost_equal(canvas.right() - canvas.left(), canvas.width())
    assert_almost_equal(canvas.bounds().width, canvas.width())
    var shot = canvas.snapshot()
    assert_equal(shot.width(), 857)
    assert_equal(shot.height(), 600)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
