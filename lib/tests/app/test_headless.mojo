# `run_headless` re-derives the mapping every frame, as the windowed loops do,
# so a dial turned in one frame reaches the next one.

from std.testing import TestSuite, assert_equal, assert_true

from create import *
from create.text.font import _fallback_font


struct ExtendAfterFirst(Program):
    """Fills the design area blue, and switches to `EXTEND` in `__init__`."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLUE)
        app.window.set_autoscale(Autoscale.EXTEND)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLUE)


def test_autoscale_set_in_init_applies_from_the_next_frame() raises -> None:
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


struct DrawsInInit(Program):
    """Draws a red square in `__init__`, and a smaller one in the middle of it
    in every `update`, filled without naming a colour: white, the default
    fill colour, unless the red `__init__` set has lasted into `update`."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0, 0), 60, 60)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_stroke()
        canvas.enable_fill()
        canvas.rectangle((0, 0), 20, 20)


def test_init_draws_under_the_first_update() raises -> None:
    var m = run_headless[DrawsInInit](
        100, 100, 1, antialiasing=Antialiasing.OFF
    )
    assert_equal(m.pixel(50, 25), Color.RED)
    # The first `update` starts from the default style, white fill, not
    # the red `__init__` set.
    assert_equal(m.pixel(50, 50), Color.WHITE)
    # Frame 2 opens with the clear, like any other frame.
    var next = run_headless[DrawsInInit](
        100, 100, 2, antialiasing=Antialiasing.OFF
    )
    assert_equal(next.pixel(50, 25), Color(200, 200, 200))
    assert_equal(next.pixel(50, 50), Color.WHITE)


struct CountsFrames(Program):
    """Green if `__init__` and the first `update` both saw frame 1 at a `delta`
    of 0, and the second `update` frame 2."""

    var created_on: Int
    var first_update_ok: Bool

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.created_on = app.time.frame_count()
        self.first_update_ok = False

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 1:
            self.first_update_ok = self.created_on == 1 and app.time.delta == 0
        var ok = self.first_update_ok and app.time.frame_count() == 2
        canvas.background(Color.GREEN if ok else Color.RED)


def test_init_and_the_first_update_share_frame_one() raises -> None:
    var m = run_headless[CountsFrames](10, 10, 2)
    assert_equal(m.pixel(5, 5), Color.GREEN)


struct DrawsOnce(Program):
    """On demand, never asking for a frame, and drawing nothing until its
    second `update`: green if a headless run still ran that update."""

    var updates: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        app.time.set_frame_mode(FrameMode.ON_DEMAND)
        self.updates = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.updates += 1
        if self.updates == 2:
            canvas.background(Color.GREEN)


def test_a_headless_run_ignores_the_frame_mode() raises -> None:
    var m = run_headless[DrawsOnce](10, 10, 2)
    assert_equal(m.pixel(5, 5), Color.GREEN)


struct LowersTheDensity(Program):
    """Asks for half the density in `__init__`, and draws a 100x50 rectangle
    at the centre of every later frame."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        app.window.set_pixel_density(0.5)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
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


struct SetsTheCursor(Program):
    """Changes the cursor every frame: a headless run has none to change."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        app.window.set_cursor(Cursor.CROSSHAIR)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        app.window.set_cursor(
            Cursor.HIDDEN if app.window.cursor()
            != Cursor.HIDDEN else Cursor.HAND
        )
        canvas.background(Color.GREEN)


def test_a_headless_run_ignores_the_cursor() raises -> None:
    var m = run_headless[SetsTheCursor](10, 10, 3)
    assert_equal(m.pixel(5, 5), Color.GREEN)


struct Labelled[in_init: Bool, every_frame: Bool](Program):
    """Writes a label each `update`, in the symbols face if asked: once in
    `__init__`, or every frame from a field."""

    var font: Font

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        # The symbols face's Latin letters are hinted a little differently,
        # so the label renders differently under it.
        var symbols = _fallback_font()
        comptime if Self.in_init:
            canvas.font(symbols)
        self.font = symbols

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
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


def test_a_font_set_in_init_does_not_last_into_update() raises -> None:
    # The font is part of the style, which every frame starts afresh.
    var default_face = run_headless[Labelled[False, False]](100, 40, 1)
    var set_in_init = run_headless[Labelled[True, False]](100, 40, 1)
    assert_equal(_differing(default_face, set_in_init), 0)


def test_a_font_kept_in_a_field_draws_every_frame() raises -> None:
    var default_face = run_headless[Labelled[False, False]](100, 40, 2)
    var every_frame = run_headless[Labelled[False, True]](100, 40, 2)
    assert_true(_differing(default_face, every_frame) > 0)


struct PressesOnce(Program):
    """Presses A on frame 2 and checks frame 3: green if A is still down but
    no longer pressed, red otherwise."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 2:
            app.input._key_down(Key.A)
            app.input._type_text("a")
        var held = app.input.is_pressed(Key.A)
        var edge = app.input.just_pressed(Key.A) or app.input.typed_text != ""
        canvas.background(Color.GREEN if held and not edge else Color.RED)


def test_a_fed_key_press_lasts_one_frame() raises -> None:
    # Three frames: frame 2 presses, frame 3 is drawn.
    var m = run_headless[PressesOnce](10, 10, 3)
    assert_equal(m.pixel(5, 5), Color.GREEN)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
