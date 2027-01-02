"""Where `canvas.image` puts an image: its size from one side or two, its
anchor, and its flips, each against the same picture drawn another way."""

from std.math import nan
from std.testing import TestSuite, assert_equal

from create import *


def _picture() raises -> Image:
    """4 by 2 pixels, each quarter a colour of its own."""
    var pixels = PixelBuffer(4, 2)
    for x in range(2):
        pixels.set(x, 0, Color.RED)
        pixels.set(x + 2, 0, Color.GREEN)
        pixels.set(x, 1, Color.BLUE)
        pixels.set(x + 2, 1, Color.WHITE)
    return Image(pixels^)


def _flipped(image: Image, horizontal: Bool, vertical: Bool) raises -> Image:
    """`image` with its pixels swapped over, rather than drawn flipped."""
    var out = PixelBuffer(image.width(), image.height())
    for y in range(image.height()):
        for x in range(image.width()):
            out.set(
                image.width() - 1 - x if horizontal else x,
                image.height() - 1 - y if vertical else y,
                image.pixel(x, y),
            )
    return Image(out^)


def _canvas() raises -> Canvas:
    return Canvas(40, 40, antialiasing=Antialiasing.OFF)


def _assert_same(a: Image, b: Image, what: String) raises:
    for y in range(a.height()):
        for x in range(a.width()):
            assert_equal(
                a.pixel(x, y), b.pixel(x, y), String(what, " at ", x, ", ", y)
            )


def test_one_size_keeps_the_proportions() raises -> None:
    var image = _picture()
    var wide = _canvas()
    var tall = _canvas()
    var both = _canvas()
    wide.image(image, (0, 0), width=16)
    tall.image(image, (0, 0), height=8)
    both.image(image, (0, 0), 16, 8)
    _assert_same(wide.snapshot(), both.snapshot(), "width")
    _assert_same(tall.snapshot(), both.snapshot(), "height")


def test_a_size_of_nothing_draws_nothing() raises -> None:
    var image = _picture()
    var canvas = _canvas()
    canvas.image(image, (0, 0), width=0)
    canvas.image(image, (0, 0), height=-4)
    canvas.image(image, (0, 0), width=nan[DType.float64]())
    canvas.image(Image.solid(0, 0, Color.RED), (0, 0), width=10)
    var empty = _canvas()
    _assert_same(canvas.snapshot(), empty.snapshot(), "nothing")


def test_an_anchor_puts_its_point_at_the_position() raises -> None:
    var image = _picture()
    for anchor in [Anchor.TOP_LEFT, Anchor.BOTTOM, Anchor.RIGHT, Anchor.CENTER]:
        var drawn = _canvas()
        var reference = _canvas()
        drawn.image(image, (2, 2), 16, 8, anchor=anchor)
        var box = Rectangle((2, 2), 16, 8, anchor=anchor)
        reference.image(image, box.position, 16, 8)
        _assert_same(drawn.snapshot(), reference.snapshot(), String(anchor))


def test_a_flip_mirrors_the_image_in_place() raises -> None:
    var image = _picture()
    for horizontal in [False, True]:
        for vertical in [False, True]:
            var drawn = _canvas()
            var reference = _canvas()
            drawn.image(
                image,
                (6, -4),
                16,
                8,
                flip_horizontal=horizontal,
                flip_vertical=vertical,
            )
            reference.image(
                _flipped(image, horizontal, vertical), (6, -4), 16, 8
            )
            _assert_same(
                drawn.snapshot(),
                reference.snapshot(),
                String("flip ", horizontal, " ", vertical),
            )


def test_a_flip_leaves_the_shadow_where_it_was() raises -> None:
    var image = Image.solid(8, 8, Color.RED)
    for follows in [False, True]:
        var drawn = _canvas()
        var reference = _canvas()
        var shadow = Style(
            shadow=Color.BLUE,
            shadow_offset=Vector(6, -4),
            shadow_blur=0,
            shadow_follows_transform=follows,
        )
        with drawn.style(shadow):
            drawn.image(image, (0, 0), flip_horizontal=True, flip_vertical=True)
        with reference.style(shadow):
            reference.image(image, (0, 0))
        _assert_same(
            drawn.snapshot(), reference.snapshot(), String("follows ", follows)
        )


def test_an_animators_frame_takes_the_same_options() raises -> None:
    var image = _picture()
    var animator = Animator(Animation([image], fps=1))
    var drawn = _canvas()
    var reference = _canvas()
    drawn.image(
        animator, (0, 0), width=16, anchor=Anchor.TOP, flip_horizontal=True
    )
    reference.image(
        image, (0, 0), width=16, anchor=Anchor.TOP, flip_horizontal=True
    )
    _assert_same(drawn.snapshot(), reference.snapshot(), "animator")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
