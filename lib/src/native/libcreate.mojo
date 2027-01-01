"""The compiled library's entry points: `libcreate`, built by `pixi run
native`.

Each entry point takes plain addresses, reads the values there as the types
both halves share, and calls the code a program would otherwise have
compiled itself. One that can fail writes the error's message into the
`String` at `error` and returns `False`; the program's side raises it again.
See `lib/src/create/_native.mojo` for why the library exists and how a program
finds it.

Outside the package, so that precompiling `create` doesn't export these
from every program.
"""

from std.reflection import SourceLocation
from std.sys import size_of, stderr

from create._native import (
    DIFFERENT_VERSION,
    address,
    at,
    hand_over,
    layout_of,
    stale_source,
    take,
)
from create.animation.animation import Animation, _ANIMATION_LAYOUT
from create._path import _numbered_path, _read_text_file, _write_text_file
from create.audio._analyser import _Analyser
from create.audio._feed import _Feed, _feed
from create.audio._listener import _Listener, _listen
from create.audio._tap import _Tap, _postmix
from create.audio.sound import Sound
from create.audio.synth import Synth
from create.data.json import JSON, _JSON_LAYOUT
from create.data.table import Table, _TABLE_LAYOUT
from create.data.xml import XML, _XML_LAYOUT
from create.drawing.drawing import Drawing, _DRAWING_LAYOUT
from create.app._driver import _Driver, _RunSettings
from create.app._launcher import _launch
from create.app.app import App
from create.app._headless_loop import _HeadlessLoop
from create.app.headless import _run_headless
from create.app.run import _run
from create.geometry import Rectangle
from create.image.image import Image
from create.math.point import Point
from create.color.color import Color
from create.drawing._backend import Backend
from create.drawing._backend_handle import free_backend, new_backend
from create.drawing.antialiasing import Antialiasing
from create.drawing.canvas import (
    Canvas,
    _check_pixel_scale,
    _check_region,
    _RecordingRequest,
    intern_image,
)
from create.text.font import Font, _FONT_LAYOUT
from create.ui._layout import _Placement
from create.ui._node import (
    _draw_alone,
    _settle_look_of,
    _blank_look_of,
    _update_alone,
    _widget_layout,
)
from create.ui._standalone import _STANDALONE_LAYOUT
from create.ui._widgets import free_widgets
from create.ui.ui import UI, _UI_LAYOUT


@export
def create_check_source(library: Int, source: Int, error: Int) abi("C") -> Bool:
    var why = stale_source(at[String](library), at[String](source))
    if why:
        at[String](error) = why^
        return False
    return True


@export
def create_backend_new(size: Int, error: Int) abi("C") -> Int:
    if size != size_of[Backend]():
        at[String](error) = DIFFERENT_VERSION
        return 0
    try:
        return new_backend()
    except e:
        at[String](error) = String(e)
        return 0


@export
def create_backend_free(backend: Int) abi("C"):
    free_backend(backend)


@export
def create_backend_intern_image(backend: Int, image: Int) abi("C") -> Int:
    return intern_image(at[Backend](backend), at[Image](image))


@export
def create_canvas_color_at(
    canvas: Int, position: Int, result: Int, error: Int
) abi("C") -> Bool:
    try:
        at[Color](result) = at[Canvas](canvas)._color_at_here(
            at[Point](position)
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_canvas_new(
    width: Float64,
    height: Float64,
    pixel_scale: Float64,
    antialiasing: Int,
    location: Int,
    size: Int,
    canvas: Int,
    error: Int,
) abi("C") -> Bool:
    if size != size_of[Canvas]():
        at[String](error) = DIFFERENT_VERSION
        return False
    Canvas._check_new(width, height, pixel_scale, at[SourceLocation](location))
    try:
        at[Optional[Canvas]](canvas) = Canvas(
            _width=width,
            _height=height,
            _scale=pixel_scale,
            _antialiasing=at[Antialiasing](antialiasing),
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_canvas_snapshot(
    canvas: Int,
    region: Int,
    pixel_scale: Float64,
    location: Int,
    image: Int,
    error: Int,
) abi("C") -> Bool:
    ref shot = at[Canvas](canvas)
    _check_region(
        "Canvas.snapshot",
        at[Rectangle](region),
        pixel_scale,
        at[SourceLocation](location),
    )
    try:
        at[Optional[Image]](image) = shot._snapshot_here(
            at[Rectangle](region), pixel_scale
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


def _capture_path(path: String, numbered: Bool) raises -> String:
    """The file a capture writes: `path`, or, when `numbered`, `path` with its
    next number. Called once the capture's arguments are checked, so a mistake
    in them stops the program before a number is used up."""
    return _numbered_path(path) if numbered else path


@export
def create_canvas_save_image(
    canvas: Int,
    path: Int,
    numbered: Bool,
    region: Int,
    pixel_scale: Float64,
    transparent: Bool,
    location: Int,
    error: Int,
) abi("C") -> Bool:
    comptime subject = "Canvas.save_image"
    ref area = at[Optional[Rectangle]](region)
    if area:
        _check_region(
            subject, area.value(), pixel_scale, at[SourceLocation](location)
        )
    else:
        _check_pixel_scale(subject, pixel_scale, at[SourceLocation](location))
    try:
        var named = _capture_path(at[String](path), numbered)
        at[Canvas](canvas)._save_image_here(
            named, area, pixel_scale, transparent
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_canvas_save_svg(
    canvas: Int,
    path: Int,
    numbered: Bool,
    region: Int,
    transparent: Bool,
    location: Int,
    error: Int,
) abi("C") -> Bool:
    ref area = at[Optional[Rectangle]](region)
    at[Canvas](canvas)._check_save_svg(area, at[SourceLocation](location))
    try:
        var named = _capture_path(at[String](path), numbered)
        try:
            at[Canvas](canvas)._save_svg_here(named, area, transparent)
        except e:
            at[String](error) = String("Canvas.save_svg: ", e)
            return False
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_numbered_path(path: Int, result: Int, error: Int) abi("C") -> Bool:
    try:
        at[String](result) = _numbered_path(at[String](path))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_canvas_save_screenshot(
    canvas: Int, path: Int, numbered: Bool, error: Int
) abi("C") -> Bool:
    try:
        at[Canvas](canvas)._save_screenshot_here(
            _capture_path(at[String](path), numbered)
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_canvas_start_recording(
    canvas: Int, request: Int, error: Int
) abi("C") -> Bool:
    ref r = at[_RecordingRequest](request)
    at[Canvas](canvas)._check_recording(
        r.path, r.region, r.seconds, r.frames, r.fps, r.scale, r.at
    )
    try:
        # A failure the last recording kept is reported before this one
        # starts, so it isn't lost under the new one.
        at[Canvas](canvas)._state._backend[].captures.raise_failure()
        at[Canvas](canvas)._start_recording_here(
            _capture_path(r.path, r.numbered),
            r.region,
            r.seconds,
            r.frames,
            r.fps,
            r.scale,
            r.dither,
            r.transparent,
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_canvas_stop_recording(canvas: Int, error: Int) abi("C") -> Bool:
    try:
        ref captures = at[Canvas](canvas)._state._backend[].captures
        captures.raise_failure()
        captures.finish_recording()
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_canvas_cancel_recording(canvas: Int, error: Int) abi("C") -> Bool:
    try:
        ref captures = at[Canvas](canvas)._state._backend[].captures
        captures.raise_failure()
        captures.cancel_recording()
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_canvas_measure(
    canvas: Int, text: Int, wrap: Float64, height: Bool, result: Int, error: Int
) abi("C") -> Bool:
    try:
        ref c = at[Canvas](canvas)
        if height:
            at[Float64](result) = c._measure_height_here(at[String](text), wrap)
        else:
            at[Float64](result) = c._measure_width_here(at[String](text), wrap)
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_run(settings: Int, driver: Int, error: Int) abi("C") -> Bool:
    try:
        ref s = at[_RunSettings](settings)
        s.check_layout()
        _run(s, at[_Driver](driver))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_launch(error: Int) abi("C") -> Bool:
    try:
        _launch()
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_run_headless(
    settings: Int, driver: Int, image: Int, error: Int
) abi("C") -> Bool:
    try:
        ref s = at[_RunSettings](settings)
        s.check_layout()
        at[Optional[Image]](image) = _run_headless(s, at[_Driver](driver))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_headless_new(
    settings: Int, driver: Int, run: Int, app: Int, error: Int
) abi("C") -> Bool:
    try:
        ref s = at[_RunSettings](settings)
        s.check_layout()
        var loop = _HeadlessLoop(s)
        loop.start(at[_Driver](driver))
        var kept = hand_over(loop^)
        at[Int](run) = kept
        at[Int](app) = address(at[_HeadlessLoop](kept).app)
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_headless_step(
    run: Int, driver: Int, frames: Int, has_input: Bool, error: Int
) abi("C") -> Bool:
    try:
        ref loop = at[_HeadlessLoop](run)
        for i in range(frames):
            if loop.has_ended:
                break
            _ = loop.step(at[_Driver](driver), has_input=has_input and i == 0)
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_headless_image(run: Int, image: Int, error: Int) abi("C") -> Bool:
    try:
        at[Optional[Image]](image) = at[_HeadlessLoop](run).image()
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_headless_free(run: Int) abi("C"):
    var loop = take[_HeadlessLoop](run)
    try:
        loop.finish()
    except e:
        # Nothing calls this that could catch it.
        print("create: the recording could not be finished:", e, file=stderr)


@export
def create_image_load(
    path: Int, image: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != layout_of[Image]():
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[Image]](image) = Image._load(at[String](path))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_image_save(
    image: Int, path: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != layout_of[Image]():
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Image](image)._save(at[String](path))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_animation_from_folder(
    path: Int, fps: Float64, animation: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _ANIMATION_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[Animation]](animation) = Animation._from_folder(
            at[String](path), fps
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_font_load(
    path: Int, italic_path: Int, font: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _FONT_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[Font]](font) = Font._load(
            at[String](path), at[Optional[String]](italic_path)
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_sound_load(
    path: Int, sound: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != layout_of[Sound]():
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[Sound]](sound) = Sound._load(at[String](path))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_sound_save(
    sound: Int, path: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != layout_of[Sound]():
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Sound](sound)._save(at[String](path))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_sound_synthesize(
    synth: Int, duration: Int, sample_rate: Int, sound: Int, layout: Int
) abi("C") -> Bool:
    if layout != layout_of[Synth, Sound]():
        return False
    at[Optional[Sound]](sound) = Sound._synthesize(
        at[Synth](synth), at[Float64](duration), sample_rate
    )
    return True


@export
def create_audio_layout() abi("C") -> Int:
    """The layout of the values the audio thread's callbacks and the
    analysis read, for `Audio` to compare with its own before it hands them
    any."""
    return layout_of[_Feed, _Tap, Synth, _Analyser, _Listener]()


@export
def create_analyser_level(analyser: Int) abi("C") -> Float64:
    return at[_Analyser](analyser).level()


@export
def create_analyser_spectrum(analyser: Int, count: Int, bands: Int) abi("C"):
    at[List[Float64]](bands) = at[_Analyser](analyser).spectrum(count)


@export
def create_audio_feed(
    userdata: Int, stream: Int, additional: Int32, total: Int32
) abi("C"):
    """Every playback's stream callback, `_feed`: SDL calls it on the audio
    thread."""
    _feed(userdata, stream, additional, total)


@export
def create_microphone_listen(
    userdata: Int, stream: Int, additional: Int32, total: Int32
) abi("C"):
    """A microphone's recording stream's callback, `_listen`."""
    _listen(userdata, stream, additional, total)


@export
def create_audio_postmix(
    userdata: Int, spec: Int, buffer: Int, length: Int32
) abi("C"):
    """The device's postmix callback, `_postmix`."""
    _postmix(userdata, spec, buffer, length)


@export
def create_json_load(
    path: Int, json: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _JSON_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[JSON]](json) = JSON._load(at[String](path))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_json_parse(
    text: Int, json: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _JSON_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[JSON]](json) = JSON._parse_here(at[String](text))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_json_save(
    json: Int, path: Int, indent: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _JSON_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[JSON](json)._save(at[String](path), indent)
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_xml_load(
    path: Int, xml: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _XML_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[XML]](xml) = XML._load(at[String](path))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_xml_parse(
    text: Int, xml: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _XML_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[XML]](xml) = XML._parse_here(at[String](text))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_drawing_load(
    path: Int, drawing: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _DRAWING_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[Drawing]](drawing) = Drawing._load(at[String](path))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_drawing_parse(
    text: Int, drawing: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _DRAWING_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[Drawing]](drawing) = Drawing._parse_here(at[String](text))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_xml_save(
    xml: Int, path: Int, indent: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _XML_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[XML](xml)._save(at[String](path), indent)
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_table_load(
    path: Int,
    header: Bool,
    separator: Int,
    table: Int,
    layout: Int,
    error: Int,
) abi("C") -> Bool:
    if layout != _TABLE_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[Table]](table) = Table._load(
            at[String](path), header, at[String](separator)
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_table_parse(
    text: Int,
    header: Bool,
    separator: Int,
    table: Int,
    layout: Int,
    error: Int,
) abi("C") -> Bool:
    if layout != _TABLE_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Optional[Table]](table) = Table._parse_here(
            at[String](text), header, at[String](separator)
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_table_save(
    table: Int, path: Int, separator: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _TABLE_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[Table](table)._save(at[String](path), at[String](separator))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_load_text(path: Int, text: Int, error: Int) abi("C") -> Bool:
    try:
        at[String](text) = _read_text_file(at[String](path))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_save_text(path: Int, text: Int, error: Int) abi("C") -> Bool:
    try:
        _write_text_file(at[String](path), at[String](text))
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_ui_update(
    ui: Int, app: Int, canvas: Int, location: Int, layout: Int, error: Int
) abi("C") -> Bool:
    if layout != _UI_LAYOUT:
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        at[UI](ui)._update(
            at[App](app),
            at[Canvas](canvas),
            at[SourceLocation](location),
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_widget_update(
    kind: Int,
    widget: Int,
    app: Int,
    canvas: Int,
    location: Int,
    layout: Int,
    error: Int,
) abi("C") -> Bool:
    if layout != _widget_layout(kind, _STANDALONE_LAYOUT):
        at[String](error) = DIFFERENT_VERSION
        return False
    try:
        _update_alone(
            kind,
            widget,
            at[App](app),
            at[Canvas](canvas),
            at[SourceLocation](location),
        )
        return True
    except e:
        at[String](error) = String(e)
        return False


@export
def create_widget_draw(
    kind: Int, widget: Int, canvas: Int, layout: Int
) abi("C") -> Bool:
    if layout != _widget_layout(kind, _STANDALONE_LAYOUT):
        return False
    _draw_alone(kind, widget, at[Canvas](canvas))
    return True


@export
def create_widget_blank_look(kind: Int, layout: Int) abi("C") -> Int:
    if layout != _widget_layout(kind, _STANDALONE_LAYOUT):
        return 0
    return _blank_look_of(kind)


@export
def create_widget_look(kind: Int, widget: Int, layout: Int) abi("C") -> Bool:
    if layout != _widget_layout(kind, _STANDALONE_LAYOUT):
        return False
    _settle_look_of(kind, widget)
    return True


@export
def create_ui_draw(ui: Int, canvas: Int, layout: Int) abi("C") -> Bool:
    if layout != _UI_LAYOUT:
        return False
    at[UI](ui)._draw_here(at[Canvas](canvas))
    return True


@export
def create_ui_add_node(
    ui: Int, kind: Int, widget: Int, parent: Int, placement: Int, layout: Int
) abi("C") -> Int:
    if layout != _widget_layout(kind, _UI_LAYOUT):
        return -1
    var inside = Optional[Int](None)
    if parent >= 0:
        inside = parent
    return at[UI](ui)._new_node_here(
        kind, widget, inside, at[_Placement](placement).copy()
    )


@export
def create_ui_widgets_free(widgets: Int) abi("C"):
    free_widgets(widgets)


@export
def create_ui_remove(ui: Int, index: Int, layout: Int) abi("C") -> Bool:
    if layout != _UI_LAYOUT:
        return False
    at[UI](ui)._remove(index)
    return True
