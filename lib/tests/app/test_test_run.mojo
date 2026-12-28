"""`TestRun`: a program run one step at a time, between which a test reads it.
"""

from std.os import makedirs
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)

from create import *


struct Counter(Program):
    """Counts its frames, and moves a square to the right."""

    var updates: Int
    var x: Float64
    var names: List[String]
    var fade: Tween

    def __init__(out self, mut canvas: Canvas) raises:
        self.updates = 0
        self.x = 0
        self.names = ["one", "two"]
        self.fade = Tween(0.32, Easing.LINEAR)
        self.fade.play()
        Window.main().set_title("Counter")

    def update(mut self, mut canvas: Canvas) raises:
        self.updates += 1
        self.x += 100 * Time.delta()
        self.names.append(String(self.updates))
        canvas.background(Color.BLUE)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((self.x, 0), 4, 4)
        if self.updates == 100:
            Window.main().close()
        if self.x > 1000:
            raise Error("too far")


def test_a_new_run_has_run_frame_1() raises:
    var counter = TestRun[Counter]()
    assert_equal(counter.program().updates, 1)
    assert_equal(counter.frame_count(), 1)
    assert_equal(counter.elapsed(), 0)
    assert_true(counter.is_running())


def test_a_step_runs_a_frame() raises:
    var counter = TestRun[Counter]()
    counter.step()
    assert_equal(counter.program().updates, 2)
    assert_almost_equal(counter.program().x, 1.6)
    counter.step(frames=10)
    assert_equal(counter.program().updates, 12)
    assert_equal(counter.frame_count(), 12)
    assert_almost_equal(counter.elapsed(), 0.176)
    # What the program owns on the heap lives on between the calls.
    assert_equal(len(counter.program().names), 14)
    assert_equal(counter.program().names[13], "12")


def test_a_step_can_be_slow() raises:
    var counter = TestRun[Counter]()
    counter.step(delta=0.05)
    assert_almost_equal(counter.elapsed(), 0.05)
    counter.step(delta=2)
    assert_almost_equal(counter.elapsed(), 0.15)
    counter.step(delta=0)
    assert_almost_equal(counter.elapsed(), 0.15)


def test_a_test_can_change_the_program() raises:
    var counter = TestRun[Counter](width=40, height=40)
    counter.program().x = 10
    counter.step(delta=0)
    assert_equal(counter.image().pixel(30, 20), Color.RED)


def test_the_image_is_the_last_frame() raises:
    var counter = TestRun[Counter](40, 40, window_size=(80, 40))
    assert_equal(counter.image().width(), 80)
    var stepped = TestRun[Counter](64, 64)
    stepped.step(frames=9)
    var expected = run_headless[Counter](64, 64, frames=10)
    var image = stepped.image()
    for y in range(64):
        for x in range(64):
            assert_equal(image.pixel(x, y), expected.pixel(x, y))
    # A copy: a later step leaves it alone.
    stepped.program().x = 30
    stepped.step()
    assert_equal(image.pixel(46, 32), expected.pixel(46, 32))


def test_the_window_holds_the_settings() raises:
    var counter = TestRun[Counter](RunSettings(width=320, height=200))
    assert_equal(counter.window().title(), "Counter")
    assert_equal(counter.window().design_size()[0], 320)


def test_a_tween_is_read_at_the_run_s_time() raises:
    var counter = TestRun[Counter]()
    assert_equal(counter.program().fade.value(), 0)
    counter.step(frames=10)
    assert_almost_equal(counter.program().fade.value(), 0.5)


def test_two_runs_do_not_share_their_state() raises:
    var first = TestRun[Counter]()
    var second = TestRun[Counter]()
    first.step(frames=10)
    second.step()
    first.window().set_title("First")
    first.step()
    assert_equal(first.program().updates, 12)
    assert_equal(second.program().updates, 2)
    assert_equal(second.window().title(), "Counter")
    assert_almost_equal(first.program().fade.value(), 0.55)
    assert_almost_equal(second.program().fade.value(), 0.05)


def test_closing_the_window_ends_the_run() raises:
    var counter = TestRun[Counter](8, 8)
    counter.step(frames=500)
    assert_equal(counter.program().updates, 100)
    assert_false(counter.is_running())


def test_what_update_raises_ends_the_run() raises:
    var counter = TestRun[Counter](8, 8)
    counter.program().x = 2000
    with assert_raises(contains="too far"):
        counter.step(frames=3)
    assert_false(counter.is_running())
    # The program and its last picture can still be read.
    assert_equal(counter.program().updates, 2)
    _ = counter.image()


struct Recorder(Program):
    def __init__(out self, mut canvas: Canvas) raises:
        canvas.start_recording("/tmp/create_test_test_run/run.gif")

    def update(mut self, mut canvas: Canvas) raises:
        canvas.circle((Time.elapsed() * 100, 0), 4)


def test_a_run_that_is_dropped_finishes_its_recording() raises:
    makedirs("/tmp/create_test_test_run", exist_ok=True)
    var recorder = TestRun[Recorder](16, 16)
    recorder.step(frames=8)
    _ = recorder^
    var file = open("/tmp/create_test_test_run/run.gif", "r").read_bytes()
    # A GIF's trailer, written once the recording ends.
    assert_equal(file[len(file) - 1], 0x3B)


struct Broken(Program):
    def __init__(out self, mut canvas: Canvas) raises:
        raise Error("no level")


def test_what_init_raises_reaches_the_test() raises:
    with assert_raises(contains="no level"):
        _ = TestRun[Broken]()


struct Outer(Program):
    var inner: Int
    var elapsed: Float64

    def __init__(out self, mut canvas: Canvas) raises:
        self.inner = 0
        self.elapsed = -1

    def update(mut self, mut canvas: Canvas) raises:
        if Time.frame_count() == 3:
            var counter = TestRun[Counter](8, 8)
            counter.step(frames=4)
            self.inner = counter.program().updates
        self.elapsed = Time.elapsed()


def test_a_run_inside_a_run_leaves_it_alone() raises:
    var outer = TestRun[Outer](8, 8)
    outer.step(frames=2)
    assert_equal(outer.program().inner, 5)
    assert_almost_equal(outer.program().elapsed, 0.032)
    assert_equal(outer.window().title(), "")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
