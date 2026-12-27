# `Pattern` as a value, and as a fill the style holds: its sizes, equality,
# printing, and the canvas's and `Style`'s handling of it.
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create.drawing.canvas import _PersistentCanvasState
from create.app._window_state import _window
from create.app._run_state import _reset_run, _new_canvas


def _image(width: Int, height: Int) -> Image:
    return Image.solid(width, height, Color.RED)


def _fresh_canvas() raises -> Canvas:
    _reset_run()
    var state = _PersistentCanvasState()
    Window.set_design_size(10, 10)
    _window()[]._set_viewport(state, 10, 10)
    return _new_canvas(state^)


def test_a_tile_is_the_image_size_by_default() raises -> None:
    var p = Pattern(_image(16, 8))
    assert_equal(p.width(), 16.0)
    assert_equal(p.height(), 8.0)


def test_one_size_keeps_the_proportions() raises -> None:
    var wide = Pattern(_image(16, 8), width=32)
    assert_equal(wide.width(), 32.0)
    assert_equal(wide.height(), 16.0)
    var tall = Pattern(_image(16, 8), height=4)
    assert_equal(tall.width(), 8.0)
    assert_equal(tall.height(), 4.0)


def test_both_sizes_stretch_the_image() raises -> None:
    var p = Pattern(_image(16, 8), width=10, height=30)
    assert_equal(p.width(), 10.0)
    assert_equal(p.height(), 30.0)


def test_patterns_of_the_same_image_and_size_are_equal() raises -> None:
    var image = _image(4, 4)
    assert_true(Pattern(image, width=8) == Pattern(image, width=8))
    assert_true(Pattern(image, width=8) != Pattern(image, width=9))
    # Two images of the same pixels are still two images.
    assert_true(Pattern(image) != Pattern(_image(4, 4)))


def test_a_pattern_prints_with_its_image_size() raises -> None:
    assert_equal(
        String(Pattern(_image(4, 2), width=8)),
        "Pattern(image=<4x2 image>, width=8.0, height=4.0)",
    )


def test_an_optional_fill_takes_a_pattern_and_an_image() raises -> None:
    var image = _image(4, 4)
    var pattern = Pattern(image, width=8)
    var from_pattern: OptionalFill = pattern
    assert_true(Bool(from_pattern))
    assert_equal(from_pattern, OptionalFill(pattern))
    var from_image: OptionalFill = image
    assert_true(Bool(from_image))
    assert_true(from_image != from_pattern)


def test_a_style_holds_a_pattern() raises -> None:
    var pattern = Pattern(_image(4, 4), width=8)
    var s = Style(fill=pattern)
    assert_equal(s.fill(), OptionalFill(pattern))
    assert_equal(String(s), String("Style(fill=", pattern, ")"))


def test_fill_pattern_switches_the_fill_on() raises -> None:
    var canvas = _fresh_canvas()
    var pattern = Pattern(_image(4, 4), width=8)
    canvas.fill(pattern)
    assert_true(canvas._style.fill_enabled)
    assert_true(canvas._style.fill_source.value()[Pattern] == pattern)


def test_fill_color_clears_the_pattern() raises -> None:
    var canvas = _fresh_canvas()
    canvas.fill(Pattern(_image(4, 4)))
    canvas.fill(Color.GREEN)
    assert_false(Bool(canvas._style.fill_source))
    assert_equal(canvas._style.fill_color, Color.GREEN)


def test_a_gradient_replaces_the_pattern() raises -> None:
    var canvas = _fresh_canvas()
    canvas.fill(Pattern(_image(4, 4)))
    canvas.fill(Gradient.linear(Color.RED, Color.BLUE))
    assert_true(Bool(canvas._style._fill_gradient()))


def test_disabling_and_enabling_the_fill_keeps_the_pattern() raises -> None:
    var canvas = _fresh_canvas()
    var pattern = Pattern(_image(4, 4))
    canvas.fill(Color.GREEN)
    canvas.fill(pattern)
    canvas.disable_fill()
    canvas.enable_fill()
    assert_true(canvas._style.fill_source.value()[Pattern] == pattern)
    assert_equal(canvas._style.fill_color, Color.GREEN)


def test_fill_image_covers() raises -> None:
    var canvas = _fresh_canvas()
    var image = _image(4, 4)
    canvas.fill(image)
    assert_true(
        canvas._style.fill_source.value()[Pattern] == Pattern(_covering=image)
    )


def test_the_fill_keyword_takes_a_pattern() raises -> None:
    var canvas = _fresh_canvas()
    var pattern = Pattern(_image(4, 4))
    canvas.fill(Color.GREEN)
    with canvas.style(fill=pattern):
        assert_true(canvas._style.fill_source.value()[Pattern] == pattern)
        assert_true(canvas._style.fill_enabled)
    assert_false(Bool(canvas._style.fill_source))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
