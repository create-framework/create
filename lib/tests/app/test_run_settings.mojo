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

from std.reflection import call_location
from std.subprocess import run as run_command

from _stops import _built
from create import *
from create.app._title import _title_of, _words_of


def _parse(arguments: List[String]) raises -> RunSettings:
    return RunSettings._from_argument_list(arguments, RunSettings())


def test_the_defaults_are_the_keywords_of_run() raises -> None:
    assert_equal(
        String(RunSettings()),
        String(
            "RunSettings(title=None, mode=WindowMode.WINDOWED, width=1280,",
            " height=720,",
            " backend=RenderBackend.AUTO, resizable=True,",
            " antialiasing=Antialiasing.MEDIUM, autoscale=Autoscale.FIT,",
            " color_scheme=",
            ColorScheme.light(),
            ", headless=False, frames=None)",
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


def test_the_first_changed_setting_is_named() raises -> None:
    var settings = RunSettings()
    assert_equal(settings._changed(RunSettings()), "")
    var changed: Dict[String, RunSettings] = {
        "mode": settings.with(mode=WindowMode.MAXIMIZED),
        "width": settings.with(width=1),
        "height": settings.with(height=1),
        "backend": settings.with(backend=RenderBackend.CPU),
        "resizable": settings.with(resizable=False),
        "antialiasing": settings.with(antialiasing=Antialiasing.OFF),
        "autoscale": settings.with(autoscale=Autoscale.EXTEND),
        "color_scheme": settings.with(color_scheme=ColorScheme.dark()),
        "headless": settings.with(headless=True),
        "frames": settings.with(frames=1),
    }
    for entry in changed.items():
        assert_equal(settings._changed(entry.value), entry.key)


def test_no_arguments_keep_the_base() raises -> None:
    var base = RunSettings(width=800, autoscale=Autoscale.EXTEND)
    var settings = RunSettings._from_argument_list(List[String](), base)
    assert_equal(String(settings), String(base))


def test_each_flag_sets_its_setting() raises -> None:
    var settings = _parse(
        [
            "--title",
            "Level 1",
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
            "--color-scheme",
            "dark",
            "--headless",
            "--frames",
            "60",
        ]
    )
    assert_equal(
        String(settings),
        String(
            "RunSettings(title='Level 1', mode=WindowMode.BORDERLESS,",
            " width=800, height=600,",
            " backend=RenderBackend.GPU, resizable=False,",
            " antialiasing=Antialiasing.OFF, autoscale=Autoscale.EXTEND,",
            " color_scheme=",
            ColorScheme.dark(),
            ", headless=True, frames=60)",
        ),
    )


def test_a_value_can_follow_an_equals_sign() raises -> None:
    var settings = _parse(["--width=800", "--mode=fullscreen", "--frames=3"])
    assert_equal(settings.width, 800)
    assert_equal(settings.mode, WindowMode.FULLSCREEN)
    assert_equal(settings.frames.value(), 3)
    _assert_raises_with(
        ["--height="], '--height must be a whole number, got ""'
    )


def test_headless_takes_a_value_after_an_equals_sign() raises -> None:
    assert_true(_parse(["--headless"]).headless)
    assert_true(_parse(["--headless=true"]).headless)
    assert_false(_parse(["--headless=false"]).headless)
    assert_false(_parse(["--headless", "--headless=False"]).headless)
    # The next argument is the program's own.
    assert_true(_parse(["--headless", "false"]).headless)
    _assert_raises_with(
        ["--headless=no"], '--headless must be one of true, false, got "no"'
    )


def test_a_shortcut_takes_no_value() raises -> None:
    for flag in [
        "--gpu",
        "--cpu",
        "--windowed",
        "--maximized",
        "--fullscreen",
        "--borderless",
        "--light",
        "--dark",
    ]:
        _assert_raises_with(
            [String(flag, "=false")],
            String(flag, ' takes no value, got "false"'),
        )


def test_shortcuts_name_a_value() raises -> None:
    assert_equal(_parse(["--gpu"]).backend, RenderBackend.GPU)
    assert_equal(_parse(["--gpu", "--cpu"]).backend, RenderBackend.CPU)
    assert_equal(
        _parse(["--gpu", "--backend", "auto"]).backend, RenderBackend.AUTO
    )
    assert_equal(_parse(["--fullscreen"]).mode, WindowMode.FULLSCREEN)
    assert_equal(_parse(["--maximized"]).mode, WindowMode.MAXIMIZED)
    assert_equal(_parse(["--borderless"]).mode, WindowMode.BORDERLESS)
    assert_equal(
        _parse(["--fullscreen", "--windowed"]).mode, WindowMode.WINDOWED
    )
    assert_equal(
        _parse(["--dark"]).color_scheme.background,
        ColorScheme.dark().background,
    )
    assert_equal(
        _parse(["--dark", "--light"]).color_scheme.background,
        ColorScheme.light().background,
    )


def _with_scheme(
    arguments: List[String], scheme: ColorScheme
) raises -> ColorScheme:
    return RunSettings._from_argument_list(
        arguments, RunSettings(color_scheme=scheme)
    ).color_scheme


def test_a_scheme_already_as_asked_is_kept() raises -> None:
    var light = ColorScheme.light(
        primary=Color.ORANGE, surface=Color.hex(0xFFF8E0)
    )
    assert_equal(String(_with_scheme(["--light"], light)), String(light))
    assert_equal(
        String(_with_scheme(["--color-scheme", "light"], light)), String(light)
    )
    # Switched to dark and back, nothing of it is lost.
    assert_equal(
        String(_with_scheme(["--dark", "--light"], light)), String(light)
    )
    var dark = ColorScheme.dark(primary=Color.ORANGE)
    assert_equal(String(_with_scheme(["--dark"], dark)), String(dark))


def test_the_other_scheme_takes_the_program_s_accents() raises -> None:
    # Orange stands out on a dark surface as it is.
    var dark = _with_scheme(["--dark"], ColorScheme.light(primary=Color.ORANGE))
    assert_equal(String(dark), String(ColorScheme.dark(primary=Color.ORANGE)))
    # It is too light for a light one, and is made darker.
    var light = _with_scheme(
        ["--light"], ColorScheme.dark(primary=Color.ORANGE)
    )
    assert_equal(light.background, ColorScheme.light().background)
    assert_true(light.primary.luminance() < Color.ORANGE.luminance())
    assert_equal(light.secondary, ColorScheme.light().secondary)


def test_a_title_keeps_its_case_and_is_kept_by_with() raises -> None:
    var settings = _parse(["--title=Space Game"]).with(width=640)
    assert_equal(settings.title.value(), "Space Game")
    assert_equal(settings.with(title="Level 2").title.value(), "Level 2")
    assert_false(_parse(["--width", "640"]).title)
    # A reloaded program takes a new title as it runs.
    assert_equal(settings._changed(settings.with(title="Level 2")), "")


def test_the_last_flag_wins() raises -> None:
    var settings = _parse(["--width", "800", "--width", "640", "--cpu"])
    assert_equal(settings.width, 640)
    assert_equal(
        _parse(["--fullscreen", "--mode", "windowed"]).mode, WindowMode.WINDOWED
    )


def test_unknown_arguments_are_left_for_the_program() raises -> None:
    var settings = _parse(["level-2", "--god-mode", "--width", "900", "gpu"])
    assert_equal(settings.width, 900)
    assert_equal(settings.backend, RenderBackend.AUTO)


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
        ["--frames", "0"], "--frames must be more than 0, got 0"
    )
    _assert_raises_with(
        ["--backend", "vulkan"],
        '--backend must be one of auto, cpu, gpu, got "vulkan"',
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
    _assert_raises_with(
        ["--color-scheme", "sepia"],
        '--color-scheme must be one of light, dark, got "sepia"',
    )
    _assert_raises_with(["--width"], "--width needs a value")


def test_from_arguments_without_flags_is_the_base() raises -> None:
    # The test runner passes no flags, so this reads none.
    var settings = RunSettings.from_arguments(RunSettings(width=320))
    assert_equal(settings.width, 320)


struct Counts(Program):
    """Paints each frame's number into the red channel, and quits on frame
    5."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color(UInt8(app.time.frame_count()), 0, 0))
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color(UInt8(app.time.frame_count()), 0, 0))
        if app.time.frame_count() == 5:
            app.window.close()


struct QuitsOnFive(Program):
    """Quits on frame 5."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 5:
            app.window.close()


def test_run_headless_takes_its_size_and_frames_from_the_settings() raises -> (
    None
):
    var frame = run_headless[Counts](RunSettings(width=8, height=4, frames=2))
    assert_equal(frame.width(), 8)
    assert_equal(frame.height(), 4)
    assert_equal(frame.pixel(4, 2), Color(2, 0, 0))  # frame 1, then frame 2


def test_run_headless_runs_one_frame_unless_told() raises -> None:
    var frame = run_headless[Counts](RunSettings(width=8, height=4))
    assert_equal(frame.pixel(4, 2), Color(1, 0, 0))
    frame = run_headless[Counts](width=8, height=4)
    assert_equal(frame.pixel(4, 2), Color(1, 0, 0))


def test_run_headless_ends_when_the_program_quits() raises -> None:
    var frame = run_headless[Counts](width=8, height=4, frames=100)
    assert_equal(frame.pixel(4, 2), Color(5, 0, 0))


def test_run_headless_defaults_to_the_size_of_run() raises -> None:
    var frame = run_headless[Counts]()
    assert_equal(frame.width(), 1280)
    assert_equal(frame.height(), 720)


def test_a_headless_run_stops_at_its_frame_limit() raises -> None:
    # It would run forever without the limit: the program never quits
    # before frame 5, and frames=2 ends it after frame 2.
    run[QuitsOnFive](RunSettings(headless=True, frames=2))
    run[QuitsOnFive](RunSettings(headless=True, frames=1))


def test_a_headless_run_with_no_limit_runs_until_quit() raises -> None:
    run[QuitsOnFive](RunSettings(width=16, height=16, headless=True))


def test_a_run_without_a_title_is_titled_with_the_struct_s_name() raises -> (
    None
):
    assert_equal(_title_of[QuitsOnFive](), "Quits On Five")


def test_a_struct_s_name_is_split_into_words_for_its_title() raises -> None:
    assert_equal(_words_of("SpaceGame"), "Space Game")
    assert_equal(_words_of("Asteroids"), "Asteroids")
    assert_equal(_words_of("HTTPServer"), "HTTP Server")
    assert_equal(_words_of("Asteroids3D"), "Asteroids 3D")
    assert_equal(_words_of("Asteroids3DGame"), "Asteroids 3D Game")
    assert_equal(_words_of("Level2Boss"), "Level 2 Boss")
    assert_equal(_words_of("App2048"), "App 2048")
    assert_equal(_words_of("GUI"), "GUI")
    assert_equal(_words_of("lowercase"), "lowercase")
    assert_equal(_words_of("snake_case"), "snake_case")
    assert_equal(_words_of(""), "")


def _run_flags_program(arguments: String) raises -> String:
    """Build `_flags_program.mojo`, run it with `arguments`, and return what
    it printed, then `EXIT:` and its exit status."""
    var test_file = String(call_location().file_name())
    var program = String(
        test_file[byte = 0 : test_file.rfind("/").or_else(-1) + 1],
        "_flags_program.mojo",
    )
    return run_command(
        String("'", _built(program), "' ", arguments, " 2>&1; echo EXIT:$?")
    )


def test_run_reads_the_command_line() raises -> None:
    # Without the flags, `run` would open a window and never return.
    var output = _run_flags_program("--headless --frames 2")
    assert_true("frame 2\nEXIT:0" in output, String("it printed:\n", output))


def test_run_raises_on_a_flag_it_cannot_read() raises -> None:
    var output = _run_flags_program("--headless --frames abc")
    assert_true(
        'RunSettings.from_arguments: --frames must be a whole number, got "abc"'
        in output,
        String("it printed:\n", output),
    )
    assert_false("EXIT:0" in output, String("it printed:\n", output))


def test_command_line_false_ignores_the_flags() raises -> None:
    var output = _run_flags_program("off --frames 5 --width abc")
    assert_true("frame 1\nEXIT:0" in output, String("it printed:\n", output))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
