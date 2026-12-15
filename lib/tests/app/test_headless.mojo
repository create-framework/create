# `run_headless` re-derives the mapping every frame, as the windowed loops do,
# so a dial turned in one frame reaches the next one.

from std.testing import TestSuite, assert_equal, assert_true

from create import *
from create.text.font import _fallback_font


@fieldwise_init
struct ExtendAfterFirst(Program):
    """Fills the design area blue, and switches to `EXTEND` in `create`."""

    var _unused: Int

    @staticmethod
    def create(
        mut context: Context, mut canvas: Canvas
    ) raises -> ExtendAfterFirst:
        canvas.background(Color.BLUE)
        context.set_autoscale(Autoscale.EXTEND)
        return ExtendAfterFirst(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.background(Color.BLUE)


def test_autoscale_set_in_create_applies_from_the_next_frame() raises -> None:
    # A 100x50 design in a 100x100 buffer: FIT leaves 25 rows of bar top and
    # bottom, EXTEND grows the world into them.
    var first = run_headless[ExtendAfterFirst](
        100, 50, 1, window_size=(100, 100), antialiasing=Antialiasing.OFF
    )
    assert_equal(first.pixel(50, 5), Color.BLACK)
    var second = run_headless[ExtendAfterFirst](
        100, 50, 2, window_size=(100, 100), antialiasing=Antialiasing.OFF
    )
    assert_equal(second.pixel(50, 5), Color.BLUE)
    assert_equal(second.pixel(50, 95), Color.BLUE)


@fieldwise_init
struct DrawsInCreate(Program):
    """Draws a red square in `create`, and a smaller one in the middle of it
    in every `update`, filled without naming a colour: white, the default
    fill colour, unless the red `create` set has lasted into `update`."""

    var _unused: Int

    @staticmethod
    def create(
        mut context: Context, mut canvas: Canvas
    ) raises -> DrawsInCreate:
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0, 0), 60, 60)
        return DrawsInCreate(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.disable_stroke()
        canvas.enable_fill()
        canvas.rectangle((0, 0), 20, 20)


def test_create_draws_under_the_first_update() raises -> None:
    var m = run_headless[DrawsInCreate](
        100, 100, 1, antialiasing=Antialiasing.OFF
    )
    assert_equal(m.pixel(50, 25), Color.RED)
    # The first `update` starts from the default style, white fill, not
    # the red `create` set.
    assert_equal(m.pixel(50, 50), Color.WHITE)
    # Frame 2 opens with the clear, like any other frame.
    var next = run_headless[DrawsInCreate](
        100, 100, 2, antialiasing=Antialiasing.OFF
    )
    assert_equal(next.pixel(50, 25), Color(200, 200, 200))
    assert_equal(next.pixel(50, 50), Color.WHITE)


@fieldwise_init
struct CountsFrames(Program):
    """Green if `create` and the first `update` both saw frame 1 at a `delta`
    of 0, and the second `update` frame 2."""

    var created_on: Int
    var first_update_ok: Bool

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> CountsFrames:
        return CountsFrames(context.time.frame_count(), False)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        if context.time.frame_count() == 1:
            self.first_update_ok = (
                self.created_on == 1 and context.time.delta == 0
            )
        var ok = self.first_update_ok and context.time.frame_count() == 2
        canvas.background(Color.GREEN if ok else Color.RED)


def test_create_and_the_first_update_share_frame_one() raises -> None:
    var m = run_headless[CountsFrames](10, 10, 2)
    assert_equal(m.pixel(5, 5), Color.GREEN)


@fieldwise_init
struct DrawsOnce(Program):
    """On demand, never asking for a frame, and drawing nothing until its
    second `update`: green if a headless run still ran that update."""

    var updates: Int

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> DrawsOnce:
        context.time.set_frame_mode(FrameMode.ON_DEMAND)
        return DrawsOnce(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        self.updates += 1
        if self.updates == 2:
            canvas.background(Color.GREEN)


def test_a_headless_run_ignores_the_frame_mode() raises -> None:
    var m = run_headless[DrawsOnce](10, 10, 2)
    assert_equal(m.pixel(5, 5), Color.GREEN)


@fieldwise_init
struct LowersTheDensity(Program):
    """Asks for half the density in `create`, and draws a 100x50 rectangle
    at the centre of every later frame."""

    var _unused: Int

    @staticmethod
    def create(
        mut context: Context, mut canvas: Canvas
    ) raises -> LowersTheDensity:
        context.set_pixel_density(0.5)
        return LowersTheDensity(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        canvas.fill(Color.RED)
        canvas.rectangle((0, 0), 100, 50)


def test_a_headless_run_draws_at_a_density_of_one() raises -> None:
    # Under OFF a unit is one of the frame's pixels headless, whatever density
    # the program asks for, so the rectangle covers x 50 to 150.
    var image = run_headless[LowersTheDensity](
        200,
        100,
        1,
        autoscale=Autoscale.OFF,
        antialiasing=Antialiasing.OFF,
    )
    assert_equal(image.pixel(55, 50), Color.RED)
    assert_equal(image.pixel(45, 50), Color.WHITE)


@fieldwise_init
struct SetsTheCursor(Program):
    """Changes the cursor every frame: a headless run has none to change."""

    var _unused: Int

    @staticmethod
    def create(
        mut context: Context, mut canvas: Canvas
    ) raises -> SetsTheCursor:
        context.set_cursor(Cursor.CROSSHAIR)
        return SetsTheCursor(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        context.set_cursor(
            Cursor.HIDDEN if context.cursor() != Cursor.HIDDEN else Cursor.HAND
        )
        canvas.background(Color.GREEN)


def test_a_headless_run_ignores_the_cursor() raises -> None:
    var m = run_headless[SetsTheCursor](10, 10, 3)
    assert_equal(m.pixel(5, 5), Color.GREEN)


@fieldwise_init
struct Labelled[in_create: Bool, every_frame: Bool](Program):
    """Writes a label each `update`, in the symbols face if asked: once in
    `create`, or every frame from a field."""

    var font: Font

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Self:
        # The symbols face's Latin letters are hinted a little differently,
        # so the label renders differently under it.
        var symbols = _fallback_font()
        comptime if Self.in_create:
            canvas.font(symbols)
        return Self(symbols)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        comptime if Self.every_frame:
            canvas.font(self.font)
        canvas.text("Hello", (0, 0))


def _differing(a: Image, b: Image) -> Int:
    var n = 0
    for y in range(a.height()):
        for x in range(a.width()):
            if a.pixel(x, y) != b.pixel(x, y):
                n += 1
    return n


def test_a_font_set_in_create_does_not_last_into_update() raises -> None:
    # The font is part of the style, which every frame starts afresh.
    var default_face = run_headless[Labelled[False, False]](100, 40, 1)
    var set_in_create = run_headless[Labelled[True, False]](100, 40, 1)
    assert_equal(_differing(default_face, set_in_create), 0)


def test_a_font_kept_in_a_field_draws_every_frame() raises -> None:
    var default_face = run_headless[Labelled[False, False]](100, 40, 2)
    var every_frame = run_headless[Labelled[False, True]](100, 40, 2)
    assert_true(_differing(default_face, every_frame) > 0)


@fieldwise_init
struct PressesOnce(Program):
    """Presses A on frame 2 and checks frame 3: green if A is still down but
    no longer pressed, red otherwise."""

    var _unused: Int

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> PressesOnce:
        return PressesOnce(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        if context.time.frame_count() == 2:
            context.input.keyboard._key_down(Key.A)
            context.input.keyboard._type_text("a")
        var held = context.input.keyboard.is_pressed(Key.A)
        var edge = (
            context.input.keyboard.just_pressed(Key.A)
            or context.input.keyboard.text != ""
        )
        canvas.background(Color.GREEN if held and not edge else Color.RED)


def test_a_fed_key_press_lasts_one_frame() raises -> None:
    # Three frames: frame 2 presses, frame 3 is drawn.
    var m = run_headless[PressesOnce](10, 10, 3)
    assert_equal(m.pixel(5, 5), Color.GREEN)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
