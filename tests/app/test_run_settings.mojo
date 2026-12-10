# RunSettings: its defaults, `with`, reading the command line (through the
# internal _from_argument_list that from_arguments delegates to), and the
# runs it describes: headless, and limited to a number of frames.

from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)

from create import *


def _parse(arguments: List[String]) raises -> RunSettings:
    return RunSettings._from_argument_list(arguments, RunSettings())


def test_the_defaults_are_the_keywords_of_run() raises -> None:
    assert_equal(
        String(RunSettings()),
        (
            "RunSettings(mode=WindowMode.WINDOWED, width=1280, height=720,"
            " backend=RenderBackend.CPU, resizable=True,"
            " antialiasing=Antialiasing.MEDIUM, autoscale=Autoscale.FIT,"
            " headless=False, frames=None)"
        ),
    )


def test_with_changes_only_what_it_names() raises -> None:
    var development = RunSettings(
        width=800, height=600, backend=RenderBackend.GPU, frames=10
    )
    var release = development.with(mode=WindowMode.FULLSCREEN)
    assert_equal(release.mode, WindowMode.FULLSCREEN)
    assert_equal(release.width, 800)
    assert_equal(release.height, 600)
    assert_equal(release.backend, RenderBackend.GPU)
    assert_equal(release.frames.value(), 10)
    assert_equal(development.mode, WindowMode.WINDOWED)
    assert_equal(development.with(frames=3).frames.value(), 3)


def test_no_arguments_keep_the_base() raises -> None:
    var base = RunSettings(width=800, autoscale=Autoscale.EXTEND)
    var settings = RunSettings._from_argument_list(List[String](), base)
    assert_equal(String(settings), String(base))


def test_each_flag_sets_its_setting() raises -> None:
    var settings = _parse(
        [
            "--mode",
            "borderless",
            "--width",
            "800",
            "--height",
            "600",
            "--backend",
            "gpu",
            "--resizable",
            "false",
            "--antialiasing",
            "off",
            "--autoscale",
            "extend",
            "--headless",
            "--frames",
            "60",
        ]
    )
    assert_equal(
        String(settings),
        (
            "RunSettings(mode=WindowMode.BORDERLESS, width=800, height=600,"
            " backend=RenderBackend.GPU, resizable=False,"
            " antialiasing=Antialiasing.OFF, autoscale=Autoscale.EXTEND,"
            " headless=True, frames=60)"
        ),
    )


def test_shortcuts_name_a_value() raises -> None:
    assert_equal(_parse(["--gpu"]).backend, RenderBackend.GPU)
    assert_equal(_parse(["--gpu", "--cpu"]).backend, RenderBackend.CPU)
    assert_equal(_parse(["--fullscreen"]).mode, WindowMode.FULLSCREEN)
    assert_equal(_parse(["--maximized"]).mode, WindowMode.MAXIMIZED)


def test_the_last_flag_wins() raises -> None:
    var settings = _parse(["--width", "800", "--width", "640", "--cpu"])
    assert_equal(settings.width, 640)
    assert_equal(
        _parse(["--fullscreen", "--mode", "windowed"]).mode, WindowMode.WINDOWED
    )


def test_unknown_arguments_are_left_for_the_program() raises -> None:
    var settings = _parse(["level-2", "--god-mode", "--width", "900", "gpu"])
    assert_equal(settings.width, 900)
    assert_equal(settings.backend, RenderBackend.CPU)


def test_a_setting_is_locked_by_setting_it_again() raises -> None:
    var settings = _parse(["--gpu", "--width", "900"]).with(
        backend=RenderBackend.CPU
    )
    assert_equal(settings.backend, RenderBackend.CPU)
    assert_equal(settings.width, 900)


def test_values_ignore_case() raises -> None:
    assert_equal(_parse(["--mode", "FullScreen"]).mode, WindowMode.FULLSCREEN)


def _assert_raises_with(arguments: List[String], message: String) raises:
    with assert_raises(contains=message):
        _ = _parse(arguments)


def test_a_bad_value_raises() raises -> None:
    _assert_raises_with(
        ["--width", "abc"], '--width must be a whole number, got "abc"'
    )
    _assert_raises_with(
        ["--height", "0"], "--height must be more than 0, got 0"
    )
    _assert_raises_with(
        ["--frames", "-1"], "--frames must be 0 or more, got -1"
    )
    _assert_raises_with(
        ["--backend", "vulkan"],
        '--backend must be one of cpu, gpu, got "vulkan"',
    )
    _assert_raises_with(
        ["--mode", "tiny"],
        (
            "--mode must be one of windowed, maximized, fullscreen,"
            ' borderless, got "tiny"'
        ),
    )
    _assert_raises_with(
        ["--resizable", "yes"],
        '--resizable must be one of true, false, got "yes"',
    )
    _assert_raises_with(
        ["--antialiasing", "max"],
        '--antialiasing must be one of off, low, medium, high, got "max"',
    )
    _assert_raises_with(
        ["--autoscale", "stretch"],
        '--autoscale must be one of fit, extend, off, got "stretch"',
    )
    _assert_raises_with(["--width"], "--width needs a value")


def test_from_arguments_without_flags_is_the_base() raises -> None:
    # The test runner passes no flags, so this reads none.
    var settings = RunSettings.from_arguments(RunSettings(width=320))
    assert_equal(settings.width, 320)


@fieldwise_init
struct Counts(Program):
    """Paints each frame's number into the red channel, and quits on frame
    5."""

    var _unused: Int

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Counts:
        canvas.background(Color(UInt8(context.frame_count()), 0, 0))
        return Counts(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.background(Color(UInt8(context.frame_count()), 0, 0))
        if context.frame_count() == 5:
            context.quit()


@fieldwise_init
struct QuitsOnFive(Program):
    """Quits on frame 5."""

    var _unused: Int

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> QuitsOnFive:
        return QuitsOnFive(0)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        if context.frame_count() == 5:
            context.quit()


def test_run_headless_takes_its_size_and_frames_from_the_settings() raises -> (
    None
):
    var frame = run_headless[Counts](RunSettings(width=8, height=4, frames=2))
    assert_equal(frame.width(), 8)
    assert_equal(frame.height(), 4)
    assert_equal(frame.pixel(4, 2), Color(3, 0, 0))  # create's frame, then 2


def test_run_headless_with_no_frame_limit_runs_until_quit() raises -> None:
    var frame = run_headless[Counts](RunSettings(width=8, height=4))
    assert_equal(frame.pixel(4, 2), Color(5, 0, 0))


def test_a_headless_run_stops_at_its_frame_limit() raises -> None:
    # It would run forever without the limit: the program never quits
    # before frame 5, and frames=2 ends it after frame 3.
    run[QuitsOnFive]("Headless", RunSettings(headless=True, frames=2))
    run[QuitsOnFive]("Headless", RunSettings(headless=True, frames=0))


def test_a_headless_run_with_no_limit_runs_until_quit() raises -> None:
    run[QuitsOnFive](
        "Headless", RunSettings(width=16, height=16, headless=True)
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
