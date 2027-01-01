from std.reflection import SourceLocation
from std.sys import argv

from create._stop import _stop

from create.color.color_scheme import ColorScheme
from create.drawing.antialiasing import Antialiasing
from create.drawing.autoscale import Autoscale
from create.drawing.render_backend import RenderBackend
from .window_mode import WindowMode


struct RunSettings(Copyable, ImplicitlyCopyable, Movable, Writable):
    """A run's settings as a value: what `run` is given.

    Its fields are `run`'s keywords, with the same defaults, plus `headless`
    and `frames`, so `RunSettings()` holds the defaults and
    `run[P](settings)` runs `P` with them. A set that differs from
    another in a few settings is made with `with`:

    ```mojo
    var development = RunSettings(width=800, height=600, backend=RenderBackend.GPU)
    var release = development.with(mode=WindowMode.FULLSCREEN)
    ```

    `run` applies the command line's flags over the settings it is given,
    unless it is passed `command_line=False`, so the person running a program
    can change them without editing it. `RunSettings.from_arguments(base)`
    reads the same flags into a value.

    `run` checks the settings when it is called: a `width` or `height` that
    isn't more than 0, or a `frames` that isn't, stops the program there.
    """

    var title: Optional[String]
    """The text in the window's title bar, or `None` for the name of the
    program's struct in words. `None` by default."""
    var mode: WindowMode
    """How the window presents itself. `WindowMode.WINDOWED` by default."""
    var width: Int
    """The design's width, in units. 1280 by default."""
    var height: Int
    """The design's height, in units. 720 by default."""
    var backend: RenderBackend
    """Which renderer draws the frames. `RenderBackend.AUTO` by default."""
    var resizable: Bool
    """Whether the user can resize the window. `True` by default."""
    var antialiasing: Antialiasing
    """How much edges are smoothed. `Antialiasing.MEDIUM` by default."""
    var autoscale: Autoscale
    """How the design size maps onto the window. `Autoscale.FIT` by
    default."""
    var color_scheme: ColorScheme
    """The colours the canvas starts in: the frame's background, the
    starting style's stroke, text, and fill, and every widget, as
    `canvas.set_color_scheme` sets them. `ColorScheme.light()` by default."""
    var headless: Bool
    """Whether to run without a window, as `run_headless` does: time
    advances 16 ms a frame, the input is empty, and the window settings are
    ignored. The run lasts until `app.window.close()`, or until `frames` is
    reached. `False` by default."""
    var frames: Optional[Int]
    """How many frames to run before quitting, with a window or without one,
    frame 1 (`__init__` and the first `update`) included, or `None` to run
    until the program quits or the window is closed. `None` by default."""

    def __init__(
        out self,
        *,
        title: Optional[String] = None,
        mode: WindowMode = WindowMode.WINDOWED,
        width: Int = 1280,
        height: Int = 720,
        backend: RenderBackend = RenderBackend.AUTO,
        resizable: Bool = True,
        antialiasing: Antialiasing = Antialiasing.MEDIUM,
        autoscale: Autoscale = Autoscale.FIT,
        color_scheme: ColorScheme = ColorScheme.light(),
        headless: Bool = False,
        frames: Optional[Int] = None,
    ):
        self.title = title
        self.mode = mode
        self.width = width
        self.height = height
        self.backend = backend
        self.resizable = resizable
        self.antialiasing = antialiasing
        self.autoscale = autoscale
        self.color_scheme = color_scheme
        self.headless = headless
        self.frames = frames

    def `with`(
        self,
        *,
        title: Optional[String] = None,
        mode: Optional[WindowMode] = None,
        width: Optional[Int] = None,
        height: Optional[Int] = None,
        backend: Optional[RenderBackend] = None,
        resizable: Optional[Bool] = None,
        antialiasing: Optional[Antialiasing] = None,
        autoscale: Optional[Autoscale] = None,
        color_scheme: Optional[ColorScheme] = None,
        headless: Optional[Bool] = None,
        frames: Optional[Int] = None,
    ) -> RunSettings:
        """These settings with the ones named changed, and the rest kept.

        `settings.with(mode=WindowMode.FULLSCREEN)` is `settings` in full
        screen. A setting left out keeps its value, so `with` can't take
        away a title or a frame limit: assign `settings.frames = None` for
        that.
        """
        return RunSettings(
            title=title if title else self.title,
            mode=mode.or_else(self.mode),
            width=width.or_else(self.width),
            height=height.or_else(self.height),
            backend=backend.or_else(self.backend),
            resizable=resizable.or_else(self.resizable),
            antialiasing=antialiasing.or_else(self.antialiasing),
            autoscale=autoscale.or_else(self.autoscale),
            color_scheme=color_scheme.or_else(self.color_scheme),
            headless=headless.or_else(self.headless),
            frames=frames if frames else self.frames,
        )

    @staticmethod
    def from_arguments(base: RunSettings = RunSettings()) raises -> RunSettings:
        """`base` with each setting the command line names changed.

        Each setting has a flag named after its keyword: `--title
        "Level 1"`, `--mode fullscreen`, `--width 800`, `--height 600`, `--backend gpu`,
        `--resizable false`, `--antialiasing off`, `--autoscale extend`,
        `--color-scheme light`, `--headless`, and `--frames 60`; a flag's
        value can also follow an `=`, as in `--width=800`. `--headless` alone
        means `--headless=true`, and `--headless=false` runs in a window. A few
        shortcuts name a value directly: `--gpu`, `--cpu`, `--windowed`,
        `--maximized`, `--fullscreen`, `--borderless`, `--light`, and
        `--dark`. When a setting is
        named twice, the last one wins. Arguments it doesn't know
        are left for the program.

        `--light` and `--dark` keep the colours of a program's own. A `base`
        whose scheme is already light, or dark, as asked keeps it. Otherwise
        the scheme becomes `ColorScheme.light()` or `ColorScheme.dark()` with
        `base`'s own accent colours, such as its `primary`, made darker or
        lighter where they would not stand out.

        `run` reads these flags on its own. Call this to read them yourself.
        To keep one setting from the command line, set it again with `with`
        and pass the result to `run` with `command_line=False`:
        `RunSettings.from_arguments(base).with(backend=RenderBackend.CPU)`.

        Raises when a flag's value is missing or isn't one the setting
        takes, such as `--width abc`, and when a shortcut is given a value,
        such as `--gpu=false`.
        """
        try:
            return RunSettings._from_argument_list(_arguments(), base)
        except e:
            raise Error("RunSettings.from_arguments: ", e)

    @staticmethod
    def _from_argument_list(
        arguments: List[String], base: RunSettings
    ) raises -> RunSettings:
        """`from_arguments` over a given list, so it can be tested without a
        command line. Raises only what is wrong, without the subject."""
        var settings = base
        var i = 0
        while i < len(arguments):
            var argument = arguments[i]
            i += 1
            # `--width=800` is `--width 800`.
            var flag = argument
            var joined = Optional[String]()
            var equals = argument.find("=").or_else(-1)
            if argument.startswith("--") and equals > 0:
                joined = String(
                    argument[byte = equals + 1 : argument.byte_length()]
                )
                flag = String(argument[byte=0:equals])
            if joined and _is_shortcut(flag):
                raise Error(flag, ' takes no value, got "', joined.value(), '"')
            if flag == "--headless":
                # Its value only follows an `=`: the next argument may be the
                # program's own.
                _apply(settings, base, flag, joined.or_else("true"))
            elif flag == "--gpu":
                settings.backend = RenderBackend.GPU
            elif flag == "--cpu":
                settings.backend = RenderBackend.CPU
            elif flag == "--windowed":
                settings.mode = WindowMode.WINDOWED
            elif flag == "--maximized":
                settings.mode = WindowMode.MAXIMIZED
            elif flag == "--fullscreen":
                settings.mode = WindowMode.FULLSCREEN
            elif flag == "--borderless":
                settings.mode = WindowMode.BORDERLESS
            elif flag == "--light":
                settings.color_scheme = base.color_scheme._in_light()
            elif flag == "--dark":
                settings.color_scheme = base.color_scheme._in_dark()
            elif (
                flag == "--title"
                or flag == "--mode"
                or flag == "--width"
                or flag == "--height"
                or flag == "--backend"
                or flag == "--resizable"
                or flag == "--antialiasing"
                or flag == "--autoscale"
                or flag == "--color-scheme"
                or flag == "--frames"
            ):
                var value: String
                if joined:
                    value = joined.value()
                elif i == len(arguments):
                    raise Error(flag, " needs a value")
                else:
                    value = arguments[i]
                    i += 1
                _apply(settings, base, flag, value)
        return settings

    def write_to[W: Writer](self, mut writer: W):
        writer.write("RunSettings(title=")
        if self.title:
            writer.write(repr(self.title.value()))
        else:
            writer.write("None")
        writer.write(
            ", mode=",
            self.mode,
            ", width=",
            self.width,
            ", height=",
            self.height,
            ", backend=",
            self.backend,
            ", resizable=",
            self.resizable,
            ", antialiasing=",
            self.antialiasing,
            ", autoscale=",
            self.autoscale,
            ", color_scheme=",
            self.color_scheme,
            ", headless=",
            self.headless,
            ", frames=",
        )
        if self.frames:
            writer.write(self.frames.value())
        else:
            writer.write("None")
        writer.write(")")

    def _changed(self, other: RunSettings) -> String:
        """The name of the first setting that `other` has another value for;
        empty when they are all alike. The title doesn't count, since a run
        can take another as it goes."""
        if self.mode != other.mode:
            return "mode"
        if self.width != other.width:
            return "width"
        if self.height != other.height:
            return "height"
        if self.backend != other.backend:
            return "backend"
        if self.resizable != other.resizable:
            return "resizable"
        if self.antialiasing != other.antialiasing:
            return "antialiasing"
        if self.autoscale != other.autoscale:
            return "autoscale"
        # A scheme compares by its colours, which it prints.
        if String(self.color_scheme) != String(other.color_scheme):
            return "color_scheme"
        if self.headless != other.headless:
            return "headless"
        if self.frames != other.frames:
            return "frames"
        return ""


def _arguments() -> List[String]:
    """The command line's arguments, without the program's own path."""
    var arguments = List[String]()
    var raw = argv()
    for i in range(1, len(raw)):
        arguments.append(String(raw[i]))
    return arguments^


def _is_shortcut(flag: String) -> Bool:
    """Whether `flag` names a setting's value itself, so it takes none."""
    return (
        flag == "--gpu"
        or flag == "--cpu"
        or flag == "--windowed"
        or flag == "--maximized"
        or flag == "--fullscreen"
        or flag == "--borderless"
        or flag == "--light"
        or flag == "--dark"
    )


def _apply(
    mut settings: RunSettings, base: RunSettings, flag: String, value: String
) raises:
    """Set the setting `flag` names from the word after it. A colour scheme
    starts from `base`'s, so the last of several flags doesn't build on the
    ones before it."""
    var word = value.lower()
    if flag == "--title":
        settings.title = value
    elif flag == "--mode":
        var mode = WindowMode.from_name(value)
        if not mode:
            _not_one_of(
                flag, "windowed, maximized, fullscreen, borderless", value
            )
        settings.mode = mode.value()
    elif flag == "--backend":
        if word == "cpu":
            settings.backend = RenderBackend.CPU
        elif word == "gpu":
            settings.backend = RenderBackend.GPU
        elif word == "auto":
            settings.backend = RenderBackend.AUTO
        else:
            _not_one_of(flag, "auto, cpu, gpu", value)
    elif flag == "--resizable":
        settings.resizable = _boolean(flag, value)
    elif flag == "--headless":
        settings.headless = _boolean(flag, value)
    elif flag == "--antialiasing":
        if word == "off":
            settings.antialiasing = Antialiasing.OFF
        elif word == "low":
            settings.antialiasing = Antialiasing.LOW
        elif word == "medium":
            settings.antialiasing = Antialiasing.MEDIUM
        elif word == "high":
            settings.antialiasing = Antialiasing.HIGH
        else:
            _not_one_of(flag, "off, low, medium, high", value)
    elif flag == "--autoscale":
        var autoscale = Autoscale.from_name(value)
        if not autoscale:
            _not_one_of(flag, "fit, extend, off", value)
        settings.autoscale = autoscale.value()
    elif flag == "--color-scheme":
        if word == "light":
            settings.color_scheme = base.color_scheme._in_light()
        elif word == "dark":
            settings.color_scheme = base.color_scheme._in_dark()
        else:
            _not_one_of(flag, "light, dark", value)
    elif flag == "--width":
        settings.width = _number(flag, value, least=1)
    elif flag == "--height":
        settings.height = _number(flag, value, least=1)
    elif flag == "--frames":
        settings.frames = _number(flag, value, least=1)


def _not_one_of(flag: String, choices: String, value: String) raises:
    raise Error(flag, " must be one of ", choices, ', got "', value, '"')


def _boolean(flag: String, value: String) raises -> Bool:
    """`value` as `true` or `false`."""
    var word = value.lower()
    if word != "true" and word != "false":
        _not_one_of(flag, "true, false", value)
    return word == "true"


def _number(flag: String, value: String, least: Int) raises -> Int:
    """`value` as a whole number of at least `least`."""
    var number: Int
    try:
        number = Int(value)
    except:
        raise Error(flag, ' must be a whole number, got "', value, '"')
    if number < least:
        if least == 0:
            raise Error(flag, " must be 0 or more, got ", number)
        raise Error(flag, " must be more than ", least - 1, ", got ", number)
    return number


def _check_frames(
    subject: StaticString, frames: Optional[Int], at: SourceLocation
):
    """Stop the program if `frames` is a limit of no frames."""
    if frames and frames.value() < 1:
        _stop(
            subject,
            String("frames must be more than 0, got ", frames.value()),
            at,
        )


def _more(frames_run: Int, frames: Optional[Int]) -> Bool:
    """Whether a run that has run `frames_run` frames may run another under
    the limit `frames`."""
    return not frames or frames_run < frames.value()
