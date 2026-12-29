# A run ends when newer code is announced, and the next run takes its window
# over (lib/src/create/app/_reload.mojo and _kept_window.mojo). The runs are a
# program of their own, `_reload_program.mojo`, since SDL reads the video
# driver once a process: `dummy` for the CPU loop, and `offscreen` for the GPU
# one, except on macOS, which has no such driver.

from std.os import getenv, remove
from std.os.path import exists
from std.reflection import call_location
from std.subprocess import run as run_command
from std.sys import CompilationTarget
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from _stops import _built
from create import *
from create.app._reload import _Reload

comptime _ANNOUNCEMENT = "/tmp/create_test_reload_announcement"


def _run_under(driver: String, arguments: String) raises -> String:
    """Run `_reload_program.mojo` with `arguments` under SDL's `driver`, for
    20 seconds at most, and return what it printed and its exit status."""
    var test_file = String(call_location().file_name())
    var program = String(
        test_file[byte = 0 : test_file.rfind("/").or_else(-1) + 1],
        "_reload_program.mojo",
    )
    if exists(_ANNOUNCEMENT):
        remove(_ANNOUNCEMENT)
    return run_command(
        String(
            # macOS has no `timeout`.
            "perl -e 'alarm 20; exec @ARGV' env RELOAD_ANNOUNCEMENT=",
            _ANNOUNCEMENT,
            " SDL_VIDEODRIVER=",
            driver,
            " '",
            _built(program),
            "' ",
            arguments,
            " 2>&1; echo EXIT:$?",
        )
    )


def _window_of(output: String, title: String) -> String:
    """The number of the window called `title` in what the program printed."""
    guard case .some(end) = output.find(String(" ", title, ";")) else:
        return "none"
    var before = output[byte=:end]
    var start = before.rfind(" ").or_else(-1) + 1
    return String(before[byte=start:])


def _assert_reloaded(
    output: String,
    *,
    backend: String = "RenderBackend.CPU",
    mode: String = "WindowMode.BORDERLESS",
) raises:
    """The second run took over the first one's window, in `mode`, with
    everything else afresh."""
    var window = _window_of(output, "Old")
    assert_equal(
        output,
        String(
            "old ",
            backend,
            " window ",
            window,
            " Old;\nold dropped\nold returned, pending True\nnew ",
            backend,
            " window ",
            window,
            (
                " New;\nframe 1 at 0.0 scale 1.0 cursor Cursor.ARROW autoclear"
                " True "
            ),
            mode,
            "\nnew ran\nnew returned, pending False\nkept False\nEXIT:0",
        ),
    )


def test_a_reload_runs_the_next_program_in_the_same_window() raises -> None:
    _assert_reloaded(_run_under("dummy", "reload --cpu"))


def test_a_reload_keeps_the_kind_of_window_auto_picked() raises -> None:
    # `dummy` can't show a graphics card's frames, so `AUTO` is the CPU.
    _assert_reloaded(_run_under("dummy", "reload --backend auto"))


def test_a_reload_takes_a_mode_the_program_now_asks_for() raises -> None:
    _assert_reloaded(
        _run_under("dummy", "mode --cpu"), mode="WindowMode.MAXIMIZED"
    )


def test_fullscreen_returns_to_the_mode_before_the_reload() raises -> None:
    var output = _run_under("dummy", "fullscreen --cpu")
    assert_true(
        "WindowMode.FULLSCREEN\nreturns to WindowMode.MAXIMIZED\n" in output,
        output,
    )


def test_an_idle_program_makes_way() raises -> None:
    _assert_reloaded(
        _run_under("dummy", "idle --cpu"), mode="WindowMode.WINDOWED"
    )


def test_a_program_that_closes_is_not_reloaded() raises -> None:
    assert_true(
        "old returned, pending False\nEXIT:0"
        in _run_under("dummy", "close --cpu")
    )


def test_a_program_not_told_to_reload_runs_on() raises -> None:
    # All 5 of its frames, though the 3rd announces newer code.
    assert_true(
        "old returned, pending False\nEXIT:0"
        in _run_under("dummy", "off --cpu")
    )


def test_a_headless_run_makes_way() raises -> None:
    var output = _run_under("dummy", "reload --headless")
    assert_true("old returned, pending True\nnew " in output, output)
    assert_true("new returned, pending False" in output, output)


def test_a_run_without_a_window_closes_the_one_kept() raises -> None:
    var output = _run_under("dummy", "headless --cpu")
    # No window is listed.
    assert_true("\nnew RenderBackend.CPU \n" in output, output)
    assert_true("new ran" in output, output)


def test_a_reload_runs_on_the_gpu() raises -> None:
    comptime if CompilationTarget.is_macos():
        # Not a skip, which CI takes for a missing device.
        return
    var output = _run_under("offscreen", "reload --gpu")
    if "old RenderBackend.GPU" not in output:
        print("SKIP — no GPU device or window:", output)
        return
    _assert_reloaded(output, backend="RenderBackend.GPU")
    # A run that draws with something else opens a window of its own, once the
    # old one is closed.
    output = _run_under("offscreen", "backend --gpu")
    var new = _window_of(output, "New")
    assert_true(new != _window_of(output, "Old"), output)
    # The only window open.
    assert_true(
        String("new RenderBackend.CPU window ", new, " New;\n") in output,
        output,
    )
    assert_true("new ran" in output, output)
    # A headless run in between opens a graphics device of its own.
    _assert_reloaded(
        _run_under("offscreen", "thumbnail --gpu"), backend="RenderBackend.GPU"
    )
    # And the key, which this loop reads too.
    _assert_reloaded(
        _run_under("offscreen", "key --gpu"), backend="RenderBackend.GPU"
    )


def test_ctrl_shift_r_starts_the_program_again() raises -> None:
    _assert_reloaded(_run_under("dummy", "key --cpu"))


def test_ctrl_shift_r_is_the_programs_without_a_reload() raises -> None:
    var output = _run_under("dummy", "off-key --cpu")
    assert_true(
        "old got R\nold dropped\nold returned, pending False\nEXIT:0" in output,
        output,
    )


def test_a_library_that_opens_is_news() raises -> None:
    if exists(_ANNOUNCEMENT):
        remove(_ANNOUNCEMENT)
    var reload = _Reload()
    assert_false(reload.check())
    reload.begin(_ANNOUNCEMENT, "old.so")
    # Nothing is announced yet.
    assert_false(reload.check())
    with open(_ANNOUNCEMENT, "w") as file:
        file.write("/nowhere/new.so\n")
    reload.checked = 0
    # It can't be opened, so the program running goes on, and the file is gone
    # as it is once any library is seen.
    assert_false(reload.check())
    assert_false(exists(_ANNOUNCEMENT))
    var library = getenv("CREATE_LIBRARY")
    with open(_ANNOUNCEMENT, "w") as file:
        file.write(library, "\n")
    # Looked at too recently to look again.
    assert_false(reload.check())
    reload.checked = 0
    assert_true(reload.check())
    assert_equal(reload.next, library)
    assert_false(exists(_ANNOUNCEMENT + ".taken"))
    # Before the library runs, since its `main` can take long.
    assert_false(exists(_ANNOUNCEMENT))
    reload.begin(_ANNOUNCEMENT, "old.so")
    assert_false(reload.is_pending())
    assert_false(reload.check())
    # The library that runs, started again.
    reload.start_again()
    assert_true(reload.check())
    assert_equal(reload.next, "old.so")
    # That leaves a build announced meanwhile for the run to find.
    with open(_ANNOUNCEMENT, "w") as file:
        file.write(library, "\n")
    assert_true(reload.check())
    assert_true(exists(_ANNOUNCEMENT))
    remove(_ANNOUNCEMENT)


def test_the_title_says_how_the_build_goes() raises -> None:
    comptime progress = _ANNOUNCEMENT + ".progress"
    if exists(progress):
        remove(progress)
    var reload = _Reload()
    reload.begin(_ANNOUNCEMENT, "old.so")
    reload.read_progress(1_000_000_000)
    assert_equal(reload.title_mark(1_000_000_000), "")
    with open(progress, "w") as file:
        file.write("building\n")
    reload.read_progress(1_000_000_000)
    # Read again as the build goes on, which doesn't start the count again.
    reload.read_progress(1_400_000_000)
    assert_equal(reload.title_mark(1_400_000_000), " (building.)")
    assert_equal(reload.title_mark(1_500_000_000), " (building..)")
    assert_equal(reload.title_mark(2_000_000_000), " (building...)")
    assert_equal(reload.title_mark(2_500_000_000), " (building.)")
    # Ctrl+Shift+R during the build runs the same library again.
    reload.begin(_ANNOUNCEMENT, "old.so")
    assert_equal(reload.title_mark(2_500_000_000), " (building.)")
    with open(progress, "w") as file:
        file.write("failed\n")
    reload.read_progress(3_000_000_000)
    assert_equal(reload.title_mark(3_000_000_000), " (build failed)")
    # The next build starts, and succeeds.
    with open(progress, "w") as file:
        file.write("building\n")
    reload.read_progress(4_000_000_000)
    assert_equal(reload.title_mark(4_000_000_000), " (building.)")
    remove(progress)
    reload.read_progress(5_000_000_000)
    assert_equal(reload.title_mark(5_000_000_000), "")
    # Kept to say how long the update took.
    assert_equal(reload.building_since, 4_000_000_000)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
