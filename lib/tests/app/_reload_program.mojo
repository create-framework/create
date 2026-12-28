"""A program `test_reload.mojo` builds and runs under a video driver of its
choice: two programs, one run after the other in one process as the launcher
runs two builds of one, with the second announced while the first runs.

It prints what each finds, and the window each runs in. Its first argument
says what is tried; the rest are the runs' flags.
"""

from std.os import getenv
from std.subprocess import run as run_command
from std.sys import argv

from create import *
from create.app._kept_window import _kept_windows
from create.app._platform._sdl import (
    SDL,
    SDL_EVENT_KEY_DOWN,
    SDL_EVENT_SIZE,
    _OFF_KEY_KEYCODE,
    _OFF_KEY_MOD,
)
from create.app._reload import _MAKES_WAY, _reload
from create.app.window import _window


def _announce_new() raises:
    """Announce a library that opens. Which one doesn't matter, since the test
    runs `New` itself, so it is Create's own."""
    with open(getenv("RELOAD_ANNOUNCEMENT"), "w") as file:
        file.write(getenv("CREATE_LIBRARY"), "\n")


def _press_ctrl_shift_r() raises:
    """Queue the press as SDL does, with the modifiers in the event: a program
    started again never saw them go down."""
    var event = Array[UInt8, SDL_EVENT_SIZE](fill=0)
    var start = event.unsafe_ptr()
    start.unsafe_bitcast[UInt32]()[] = SDL_EVENT_KEY_DOWN
    start.unsafe_offset(_OFF_KEY_KEYCODE).unsafe_bitcast[UInt32]()[] = UInt32(
        ord("r")
    )
    # The left Ctrl and Shift.
    start.unsafe_offset(_OFF_KEY_MOD).unsafe_bitcast[UInt16]()[] = 0x0041
    _ = SDL().push_event(start)


def _open_windows() raises -> String:
    """The number and title of each window open: SDL gives every window a
    process opens a number of its own."""
    var sdl = SDL()
    var text = String()
    for id in range(1, 9):
        var handle = sdl.lib.call["SDL_GetWindowFromID", Int](UInt32(id))
        if handle != 0:
            var title = sdl.lib.call["SDL_GetWindowTitle", Int](handle)
            text += String(
                "window ",
                id,
                " ",
                String(
                    unsafe_from_utf8_ptr=Pointer[UInt8, MutUntrackedOrigin](
                        unsafe_from_address=title
                    )
                ),
                ";",
            )
    return text^


struct Old(Program):
    """Changes everything it can, then has the new program announced."""

    def __init__(out self, mut canvas: Canvas) raises:
        print("old", Window.main().backend(), _open_windows())
        Time.set_scale(0.5)
        Window.main().set_cursor(Cursor.HIDDEN)
        canvas.set_autoclear_enabled(False)

    def update(mut self, mut canvas: Canvas) raises:
        canvas.circle((0, 0), 10)
        if Input.keyboard_events():
            print("old got R")
        if Time.frame_count() == 3:
            if argv()[1] == "fullscreen":
                Window.main().set_mode(WindowMode.FULLSCREEN)
            else:
                Window.main().set_mode(WindowMode.BORDERLESS)
            if argv()[1].endswith("key"):
                _press_ctrl_shift_r()
            else:
                _announce_new()
        if Time.frame_count() == 2 and argv()[1] == "close":
            _announce_new()
            Window.main().close()

    def __deinit__(deinit self):
        print("old dropped")


struct Idle(Program):
    """A still picture, which waits for an event once it is drawn."""

    def __init__(out self, mut canvas: Canvas) raises:
        print("old", Window.main().backend(), _open_windows())
        canvas.circle((0, 0), 10)
        # Once the program has been waiting for a while.
        _ = run_command(
            "(sleep 0.5; echo $CREATE_LIBRARY >$RELOAD_ANNOUNCEMENT) >/dev/null"
            " 2>&1 &"
        )

    def __deinit__(deinit self):
        print("old dropped")


struct Thumbnail(Program):
    """Drawn without a window between two runs."""

    def __init__(out self, mut canvas: Canvas) raises:
        canvas.circle((0, 0), 10)


struct New(Program):
    def __init__(out self, mut canvas: Canvas) raises:
        print("new", Window.main().backend(), _open_windows())
        print(
            "frame",
            Time.frame_count(),
            "at",
            Time.real_elapsed(),
            "scale",
            Time.scale(),
            "cursor",
            Window.main().cursor(),
            "autoclear",
            canvas.is_autoclear_enabled(),
            Window.main().mode(),
        )
        if argv()[1] == "fullscreen":
            print("returns to", _window()[]._mode_before_fullscreen)

    def update(mut self, mut canvas: Canvas) raises:
        canvas.circle((0, 0), 10)
        if Time.frame_count() == 2:
            print("new ran")
            Window.main().close()


def main() raises:
    var tried = String(argv()[1])
    var settings = RunSettings.from_arguments(RunSettings(width=64, height=64))
    ref reload = _reload()[]
    var is_on = not tried.startswith("off")
    if is_on:
        reload.begin(getenv("RELOAD_ANNOUNCEMENT"), getenv("CREATE_LIBRARY"))
    else:
        settings.frames = 5
    if tried == "fullscreen":
        settings.mode = WindowMode.MAXIMIZED
    if tried == "idle":
        run[Idle]("Old", settings, command_line=False)
    else:
        run[Old]("Old", settings, command_line=False)
    print("old returned, pending", reload.is_pending())
    if not is_on or tried == "close":
        return
    # Another `run` in the old program's `main` ends it.
    try:
        run[Old]("Old", settings, command_line=False)
        print("old went on")
    except e:
        if String(e) != _MAKES_WAY:
            raise e^
    if tried == "thumbnail":
        _ = run_headless[Thumbnail](
            width=64, height=64, backend=RenderBackend.GPU
        )
    reload.begin(getenv("RELOAD_ANNOUNCEMENT"), getenv("CREATE_LIBRARY"))
    if tried == "backend":
        settings.backend = RenderBackend.CPU
    if tried == "headless":
        settings.headless = True
    if tried == "mode":
        settings.mode = WindowMode.MAXIMIZED
    run[New]("New", settings, command_line=False)
    print("new returned, pending", reload.is_pending())
    ref windows = _kept_windows()[]
    print("kept", Bool(windows.cpu) or Bool(windows.gpu))
