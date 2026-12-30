"""PROTOTYPE of #311: a second window, opened by the program, on SDL's dummy
driver. Events are pushed to SDL's queue with a window's id, as SDL's own
are."""

from std.os import setenv
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create.app._extra_windows import _extra_windows
from create.app._platform._sdl import (
    SDL,
    SDL_EVENT_KEY_DOWN,
    SDL_EVENT_MOUSE_BUTTON_DOWN,
    SDL_EVENT_WINDOW_CLOSE_REQUESTED,
    SDL_EVENT_WINDOW_FOCUS_GAINED,
)


def push(kind: UInt32, window: Int, x: Float32 = 0, y: Float32 = 0) raises:
    var buf = Array[UInt8, 128](fill=0)
    var ptr = buf.unsafe_ptr()
    ptr.unsafe_bitcast[UInt32]()[] = kind
    ptr.unsafe_offset(16).unsafe_bitcast[UInt32]()[] = UInt32(window)
    if kind == SDL_EVENT_KEY_DOWN:
        ptr.unsafe_offset(24).unsafe_bitcast[UInt32]()[] = UInt32(Key.K.value)
    if kind == SDL_EVENT_MOUSE_BUTTON_DOWN:
        ptr.unsafe_offset(24)[] = 1
        ptr.unsafe_offset(28).unsafe_bitcast[Float32]()[] = x
        ptr.unsafe_offset(32).unsafe_bitcast[Float32]()[] = y
    assert_true(SDL().push_event(ptr))


def sdl_id(at: Int) -> Int:
    return _extra_windows()[].windows[at][].sdl_id


def pixel(at: Int) -> Tuple[Int, Int, Int]:
    """The top-left pixel the window last showed."""
    ref win = _extra_windows()[].windows[at][].cpu.value()
    var p = win.pixels()
    return (
        Int(p[unsafe_offset=0]),
        Int(p[unsafe_offset=1]),
        Int(p[unsafe_offset=2]),
    )


struct Draws(Program):
    var inspector: ExtraWindow
    var calls: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.inspector = ExtraWindow("Inspector", 100, 60)
        self.calls = 0

    def paint(mut self, mut canvas: Canvas):
        self.calls += 1
        canvas.background(Color(255, 0, 0))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color(0, 0, 255))
        var frame = app.time.frame_count()
        if frame == 1:
            self.paint(self.inspector.canvas())
            # A copy names the same window, and gets the same canvas.
            var copy = self.inspector
            assert_equal(
                Int(Pointer(to=copy.canvas())),
                Int(Pointer(to=self.inspector.canvas())),
            )
            assert_equal(copy.canvas().width(), 100)
            assert_equal(canvas.width(), 200)
        elif frame == 2:
            assert_true(pixel(0) == (255, 0, 0))
            # Opening another keeps a canvas already handed out.
            ref held = self.inspector.canvas()
            _ = ExtraWindow("Dropped at once", 50, 50)
            held.background(Color(0, 255, 0))
        elif frame == 3:
            assert_true(pixel(0) == (0, 255, 0))
            assert_true(_extra_windows()[].windows[1][].is_open())
        elif frame == 4:
            # Not asked for in frame 3: the last image stays.
            assert_true(pixel(0) == (0, 255, 0))
            print("draws: ok")


def test_a_second_window_draws() raises:
    run[Draws](
        RunSettings(width=200, height=100, frames=4, backend=RenderBackend.CPU),
        command_line=False,
    )
    assert_false(_extra_windows()[].any_open())


struct Routes(Program):
    var inspector: ExtraWindow

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.inspector = ExtraWindow("Inspector", 100, 60)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var frame = app.time.frame_count()
        var other = sdl_id(0)
        if frame == 2:
            push(SDL_EVENT_MOUSE_BUTTON_DOWN, other, 50, 30)
        elif frame == 3:
            assert_true(app.input.just_pressed(Mouse.LEFT))
            assert_true(self.inspector.is_hovered())
            # The middle of the 100 x 60 window, not of the 200 x 100 one.
            assert_equal(app.input.mouse_position.x, 0)
            assert_equal(app.input.mouse_position.y, 0)
            push(SDL_EVENT_WINDOW_FOCUS_GAINED, other)
            push(SDL_EVENT_KEY_DOWN, other)
        elif frame == 4:
            assert_true(app.input.just_pressed(Key.K))
            assert_true(self.inspector.is_focused())
            # Both in one frame: the last event decides.
            push(SDL_EVENT_MOUSE_BUTTON_DOWN, other, 50, 30)
            push(SDL_EVENT_MOUSE_BUTTON_DOWN, 0, 200, 0)
        elif frame == 5:
            assert_false(self.inspector.is_hovered())
            assert_equal(app.input.mouse_position.x, 100)
            assert_equal(app.input.mouse_position.y, 50)
            print("routes: ok")


def test_events_go_to_their_window() raises:
    run[Routes](
        RunSettings(width=200, height=100, frames=5, backend=RenderBackend.CPU),
        command_line=False,
    )


struct Closes(Program):
    var inspector: ExtraWindow

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.inspector = ExtraWindow("Inspector", 100, 60)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var frame = app.time.frame_count()
        if frame == 2:
            push(SDL_EVENT_WINDOW_CLOSE_REQUESTED, sdl_id(0))
        elif frame == 4:
            assert_false(self.inspector.is_open())
            # Drawing on it does nothing, and it keeps its size.
            ref canvas = self.inspector.canvas()
            canvas.circle((0, 0), 10)
            assert_equal(canvas.width(), 100)
            self.inspector.close()
        elif frame == 6:
            print("closes: ok, main still running")


def test_closing_the_second_leaves_the_first() raises:
    run[Closes](
        RunSettings(width=200, height=100, frames=6, backend=RenderBackend.CPU),
        command_line=False,
    )


struct MainCloses(Program):
    var inspector: ExtraWindow

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.inspector = ExtraWindow("Inspector", 100, 60)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.circle((0, 0), 10)
        self.inspector.canvas().circle((0, 0), 10)
        var frame = app.time.frame_count()
        if frame == 2:
            push(
                SDL_EVENT_WINDOW_CLOSE_REQUESTED,
                _main_id(sdl_id(0)),
            )
        elif frame == 6:
            print("main closed, still running")
            self.inspector.close()
        elif frame > 7:
            raise Error("ran on with no window open")


def _main_id(other: Int) -> Int:
    # The main window opens first.
    return other - 1


def test_the_run_outlives_the_first_window() raises:
    run[MainCloses](
        RunSettings(
            width=200, height=100, frames=60, backend=RenderBackend.CPU
        ),
        command_line=False,
    )


def main() raises:
    _ = setenv("SDL_VIDEODRIVER", "dummy", True)
    TestSuite.discover_tests[__functions_in_module()]().run()
