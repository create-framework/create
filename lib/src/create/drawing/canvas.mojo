from std.collections import Optional
from std.math import ceil, floor, inf, nan
from std.os import abort
from std.reflection import SourceLocation, call_location
from std.sys import size_of

from create._stop import _stop
from create.color.color import Color
from create.drawing.gradient import Gradient
from create.image.shader import Shader
from ._shader_paint import _ShaderPaint
from create.geometry import Anchor
from .stroke_align import StrokeAlign
from .text_align import TextAlign
from .stroke_cap import StrokeCap
from .stroke_join import StrokeJoin
from .stroke_dash import StrokeDash
from create.color.blend_mode import BlendMode
from .antialiasing import Antialiasing
from .autoscale import Autoscale
from create.text.font import Font
from create.text.font_weight import FontWeight
from ._surface import MemorySurface
from ._viewport import Viewport
from .camera import Camera
from create.time._run_clock import _scaled_now
from create.geometry.bezier import Bezier
from create.geometry.spline import Spline
from create.geometry import Geometry, Region
from ._geometry_target import _GeometryTarget, draw_geometry
from .drawable import Drawable
from .drawing import Drawing
from .text import Text
from create.geometry import (
    Arc,
    Capsule,
    Circle,
    Ellipse,
    Line,
    Shape,
    Rectangle,
    Polygon,
    Sector,
    Triangle,
)
from create.math.point import Point
from create.math.vector import Vector
from create.math.transform import Transform
from create.image.image import Image
from create.animation.animator import Animator
from ._backend import Backend, _clear_off_screen, _seed
from ._backend_handle import BackendHandle
from create._native import Slot, address, at, check, entry
from ._captures import _Recording
from ._gif import GifWriter
from ._command import (
    clear_command,
    filter_command,
    letterbox_command,
    image_command,
    text_command,
)
from .style import Style, StyleFill, _ResolvedStyle
from .pattern import Pattern
from ._image_fill import _ImageFill
from .optional_fill import OptionalFill
from create.color.color_role import ColorRole
from create.color.color_scheme import ColorScheme
from create.color.optional_color import OptionalColor
from create.math import Number, OptionalNumber
from create._path import _caller_relative
from ._command import RenderCommand
from ._shape_command import RegionCapture, curves_command, shape_command
from ._svg_writer import frame_svg
from ._text import NO_WRAP, wrap_width
from ._transform import pixel_scale


# The library's entry points a canvas calls, by type; each takes the canvas's
# address first and an error `String`'s last, and returns whether it worked.
# See `create/_native.mojo`.
comptime _CanvasCall = def(Int, Int) thin abi("C") -> Bool
comptime _CanvasPath = def(Int, Int, Int) thin abi("C") -> Bool
comptime _ColorAt = def(Int, Int, Int, Int) thin abi("C") -> Bool
comptime _NewCanvas = def(
    Float64, Float64, Float64, Int, Int, Int, Int, Int
) thin abi("C") -> Bool
"""`create_canvas_new`: an offscreen canvas's width, height, and pixel
scale, the address of its `Antialiasing`, of the `Slot` holding the
program's line, the program's `size_of[Canvas]()`, and the addresses of
the `Optional[Canvas]` to build it into and of the error `String`;
`False`, having written the error, if it can't be built or the sizes
differ."""
comptime _Snapshot = def(Int, Int, Float64, Int, Int, Int) thin abi("C") -> Bool
comptime _SaveImage = def(
    Int, Int, Bool, Int, Float64, Bool, Int, Int
) thin abi("C") -> Bool
comptime _SaveSVG = def(Int, Int, Bool, Int, Bool, Int, Int) thin abi(
    "C"
) -> Bool
comptime _SaveScreenshot = def(Int, Int, Bool, Int, Int) thin abi("C") -> Bool
comptime _Measure = def(Int, Int, Float64, Int, Int, Int) thin abi("C") -> Bool
# What `Canvas._measure` is asked for.
comptime _TEXT_WIDTH = 0
comptime _TEXT_HEIGHT = 1
comptime _TEXT_ASCENT = 2
comptime _TEXT_DESCENT = 3
comptime _TEXT_LINE_HEIGHT = 4
comptime _InternImage = def(Int, Int) thin abi("C") -> Int


def intern_image(mut backend: Backend, image: Image) -> Int:
    """Intern `image` into `backend`, for a command to name by id."""
    return backend.resources.intern_image(
        image._id, image._pixels, image.width(), image.height()
    )


@fieldwise_init
struct _RecordingRequest(Movable):
    """`start_recording`'s arguments, passed to the library in one, with
    the program's line, for the checks the library makes before it numbers
    the path."""

    var path: String
    """The path, resolved but not yet numbered."""
    var numbered: Bool
    """Whether to number the path: when the program gave none."""
    var at: SourceLocation
    var region: Optional[Rectangle]
    """The region recorded, or `None` for the whole screen."""
    var seconds: OptionalNumber
    var frames: Optional[Int]
    var fps: Float64
    var scale: Float64
    var dither: Bool
    var transparent: Bool


struct _PersistentCanvasState(Movable):
    """The part of a `Canvas` that outlives the frame it was rendered in.

    A `Canvas` is built fresh each frame, so anything it must remember between
    frames (the backend, and through it the glyph cache and the interned
    images) is moved out at the end of one frame and into
    the next. The transform stack is deliberately absent: it starts fresh
    every frame by construction, so a missing pop cannot leak into the next
    frame.

    It also holds the frame-wide settings a program sets once and keeps
    (the autoclear, the colour scheme, the antialiasing, and the camera), so they can be
    set in `__init__` and last until changed, and the style every frame
    starts from: the one `__init__` left. A style call in `update` lasts
    only until the end of its frame, since nothing writes the frame's style
    back here, so every frame starts the same way. What decides the frame's
    geometry (the design size and the autoscale mode) is on the `Window`,
    which the loop reads to derive `_view` before a `Canvas` exists.

    It also owns what the run loop needs *before* a `Canvas` exists: event
    processing maps pointer positions through `_view`, and the dimension wait
    reads `_view.width`/`height` before the first frame exists at all.
    """

    var _backend: BackendHandle
    var _view: Viewport
    """The authoritative design-to-pixel mapping, re-derived by the loop every
    frame from the `Window`. A `Canvas` copies it; `Canvas._release` deliberately
    does not write it back, which would undo the loop's own resize handling."""
    var autoclear: Bool
    """Whether each frame opens with a clear, set through
    `canvas.set_autoclear_enabled`."""
    var color_scheme: ColorScheme
    """The colour scheme a style's colour roles are taken from, set through
    `canvas.set_color_scheme`."""
    var style: _ResolvedStyle
    """The style every frame starts from: the one `__init__` left, which
    `first_step` keeps. The defaults until then."""
    var camera: Camera
    """The camera the next frame's canvas starts with: the one the last
    frame's canvas had, which `Canvas._release` writes back."""
    var drew: Bool
    """Whether the last frame's program drew anything, as `Canvas._drew`
    says, set by the loop's `step`. A windowed loop in
    `FrameMode.ON_DEMAND` keeps the last image when it didn't."""
    var still: Bool
    """Whether the program has no `update` of its own, which the default
    `Program.update` says, so what `__init__` drew is its picture."""
    var letterbox_color: Color
    """The window's letterbox colour as the frame began, handed over by
    `App._new_canvas`: what a `save_screenshot` paints the bars in, since
    the bars themselves are only recorded once `update` returns."""

    def __init__(out self) raises:
        self._backend = BackendHandle()
        self._view = Viewport()
        self.autoclear = True
        self.color_scheme = ColorScheme.light()
        self.style = _ResolvedStyle._starting(self.color_scheme)
        self.camera = Camera()
        self.drew = True
        self.still = False
        self.letterbox_color = Color.BLACK

    def _set_viewport(
        mut self,
        autoscale: Autoscale,
        design_w: Float64,
        design_h: Float64,
        pixel_w: Int,
        pixel_h: Int,
        logical: Optional[Tuple[Float64, Float64]] = None,
    ):
        """Remap onto a framebuffer of this size, stretched over a window
        `logical` pixels in size: the framebuffer's own when not given.

        The design size and the autoscale mode are pushed in from the `Window`
        rather than stored here, so there is one authority for both and a
        dial the last frame turned is picked up at exactly one place: the
        top of the next frame. Plain values rather than the `Window`, which
        lives in `app` above this package.
        """
        self._view.autoscale = autoscale
        self._view.set_design(design_w, design_h)
        self._view.set_size(pixel_w, pixel_h, logical)


struct _TransformGuard[origin: Origin[mut=True]](Movable):
    """Pops the matrix `canvas.transform` pushed, on scope exit.

    Only `canvas.transform` builds one: its constructor's `_`-keywords are
    the library's own."""

    var _canvas: Pointer[Canvas, Self.origin]

    def __init__(out self, *, ref[Self.origin] _canvas: Canvas):
        self._canvas = Pointer(to=_canvas)

    def __enter__(mut self):
        pass

    def __exit__(mut self):
        self._canvas[]._pop_transform()


struct _OverlayGuard[origin: Origin[mut=True]](
    not Deinitable else (
        "`canvas.overlay()` only works in a `with` block:"
        " `with canvas.overlay():`"
    ),
    Movable,
):
    """Restores the camera and transform `canvas.overlay` suspended, on scope
    exit. Only `canvas.overlay` builds one.

    It can't be dropped without that, so `canvas.overlay()` outside a `with`
    doesn't compile: nothing would undo it, and the camera lasts from one
    frame to the next. `_ParallaxGuard` and `_ClipGuard` are the same."""

    var _canvas: Pointer[Canvas, Self.origin]
    var _saved_camera: Camera
    var _saved_user: Transform

    def __init__(out self, *, ref[Self.origin] _canvas: Canvas):
        self._saved_camera = _canvas.camera
        self._saved_user = _canvas._user
        _canvas.camera = Camera()
        _canvas._user = Transform()
        _canvas._sync_transform()
        self._canvas = Pointer(to=_canvas)

    def __enter__(mut self):
        pass

    def __exit__(deinit self):
        self._canvas[].camera = self._saved_camera
        self._canvas[]._user = self._saved_user
        self._canvas[]._sync_transform()


struct _ParallaxGuard[origin: Origin[mut=True]](
    not Deinitable else (
        "`canvas.parallax(...)` only works in a `with` block:"
        " `with canvas.parallax(0.5):`"
    ),
    Movable,
):
    """Restores the camera `canvas.parallax` scaled, on scope exit. Only
    `canvas.parallax` builds one."""

    var _canvas: Pointer[Canvas, Self.origin]
    var _saved_camera: Camera

    def __init__(
        out self, *, ref[Self.origin] _canvas: Canvas, _factor: Float64
    ):
        self._saved_camera = _canvas.camera
        _canvas.camera = _canvas.camera._parallax(_factor)
        _canvas._sync_transform()
        self._canvas = Pointer(to=_canvas)

    def __enter__(mut self):
        pass

    def __exit__(deinit self):
        self._canvas[].camera = self._saved_camera
        self._canvas[]._sync_transform()


struct _StyleGuard[origin: Origin[mut=True]](Movable):
    """Restores the style the frame had when the scope was entered.

    `Style` is a plain value, so the guard carries its own snapshot and no
    stack is needed: nesting works because each guard restores what it saw.
    The colours it restores by role are taken from the colour scheme current
    on exit, which a `set_color_scheme` inside the block may have changed.
    Only `canvas.style` and `canvas._with_style` build one.
    """

    var _canvas: Pointer[Canvas, Self.origin]
    var _saved: _ResolvedStyle

    def __init__(out self, *, ref[Self.origin] _canvas: Canvas):
        self._saved = _canvas._style
        self._canvas = Pointer(to=_canvas)

    def __init__(
        out self, *, ref[Self.origin] _canvas: Canvas, _style: _ResolvedStyle
    ):
        """Snapshot, then replace the canvas's style with `_style`, its
        colours kept as they are rather than taken from the scheme by role:
        the library resolved them against a scheme of its own, and may have
        adjusted them since."""
        self._saved = _canvas._style
        _canvas._style = _style
        _canvas._style._drop_roles()
        self._canvas = Pointer(to=_canvas)

    def __enter__(mut self):
        pass

    def __exit__(mut self):
        self._canvas[]._style = self._saved
        self._canvas[]._style._resolve_roles(self._canvas[]._state.color_scheme)


struct _ClipGuard[origin: Origin[mut=True]](
    not Deinitable else (
        "`canvas.clip(...)` only works in a `with` block:"
        " `with canvas.clip(shape):`"
    ),
    Movable,
):
    """Closes the clip `canvas.clip` opened, on scope exit. Only `canvas.clip`
    builds one.

    Holds the clip that was current before it rather than popping a stack, so
    nesting works the way `_StyleGuard`'s does.
    """

    var _canvas: Pointer[Canvas, Self.origin]
    var _saved: Int

    def __init__(
        out self,
        *,
        ref[Self.origin] _canvas: Canvas,
        var _region: RenderCommand,
        _invert: Bool,
    ):
        """Open a clip to `_region`, inverted by `_invert`, keeping the one
        it replaces."""
        self._saved = _canvas._state._backend[].buffer.push_clip(
            _region^, _invert
        )
        self._canvas = Pointer(to=_canvas)

    def __enter__(mut self):
        pass

    def __exit__(deinit self):
        self._canvas[]._state._backend[].buffer.clip = self._saved


struct Canvas(Movable, _GeometryTarget):
    """One frame: the geometry and the rendering API.

    This is the object a program is handed to render a frame with. `width`/`height`
    are the screen extent and `left`/`right`/`bottom`/`top` its edges: use
    those rather than width arithmetic, since the origin is centred and two of
    them are negative. `scale` is the autoscale factor. These are in screen space, which the
    camera doesn't move: `canvas.camera` changes where the world is drawn,
    not the geometry of the screen.

    A `mut` parameter because the program renders on it, and the recording it
    appends to is the frame's whole output. What it does *not* carry is a
    setting, the clock, or input: everything that outlives a frame is in
    `App`, handed to `update` beside it. A `Canvas` that carried a dial would be offering to
    change something it is not around to see the effect of.

    The canvas the loop hands to `__init__` and `update` is built fresh each
    frame and dropped before the frame is presented, so don't keep it in a
    field.

    `Canvas(width, height)` builds an *offscreen* canvas instead: a program's
    own, drawn into with the same calls and read back with `color_at` and
    `snapshot`, which may be kept as a field across frames. It starts
    transparent, and has no frames to present: each read replays what has
    been drawn since the last one onto its own pixels, so drawing after a
    read lands on what is already there.

    **It takes no parameters, and holds no `Surface`.** A `Canvas` touches no
    pixels: it records, and the backend replays onto a `Surface` the canvas
    never sees. So no origin parameter ties it to a framebuffer, which would
    appear in every `Program.update` signature and stop an existing `Canvas`
    from being pointed at a new framebuffer. Don't add a `Surface` field or a
    parameter to hold one.

    Its extent comes from the `Viewport` rather than from a framebuffer. The
    two can disagree for one frame after a resize, which is harmless here: the
    extent is only used for coordinate arithmetic, and the replay clips against
    the real surface it is handed.

    A render call touches no pixels: it appends a `RenderCommand` to the backend's
    recording, and the backend replays the whole frame afterwards. So a
    `Canvas` is a recorder, and the geometry it records is *local* (the shape
    as the program asked for it, paired with the current transform), never
    device pixels. A style is resolved at record time, so a later `fill(...)`
    cannot reach back and change what an earlier command paints.

    Every pixel write blends source-over, so a fill, stroke, image, glyph, or
    `background` with `a < 255` composites with what is already there,
    unless `blend_mode` picks another way to combine them.
    """

    var _width: Float64
    var _height: Float64
    var _scale: Float64
    var _view: Viewport
    var _state: _PersistentCanvasState
    # The frame's style, which starts as `_state.style` and is never written
    # back: what `update` sets lasts until the end of its frame.
    var _style: _ResolvedStyle
    var _base: Transform
    var _base_inv: Transform
    var camera: Camera
    """The camera the canvas draws through: which part of world space the
    canvas shows. Move it, and what is drawn after moves with it, in the same
    frame. It lasts from one frame to the next, like the autoclear and the
    colour scheme, so a camera set up in `__init__` holds until the program
    moves it. `canvas.overlay()` suspends it for a block.

    ```mojo
    # In `update`:
    canvas.camera.position = self.player.position
    canvas.image(self.level, (0, 0))  # world space, through the camera
    with canvas.overlay():
        canvas.text("Score: " + String(self.score), (0, canvas.top() - 20))
    ```
    """
    # The camera `_transform` was built for. A program assigns `camera` as a
    # field, without telling the canvas, so every reader of `_transform` calls
    # `_check_camera` first, which rebuilds it when the two differ.
    var _cached_camera: Camera
    # The run clock's time `_transform` was built at: a shaking camera's
    # transform changes with time while its value doesn't, and an offscreen
    # canvas outlives the frame.
    var _cached_time: Float64
    # `_user` is the composition of the matrices the program pushed, mapping
    # local coordinates to world. `_base` maps screen to pixels, `camera`
    # world to screen. Rendering uses the full product; `to_local`/`to_screen`
    # stop at screen space, the space of `app.input.mouse_position` and `color_at`, so a
    # program never sees the window's pixel mapping it did not ask for.
    var _user: Transform
    var _user_inv: Transform
    var _transform: Transform
    var _transform_inv: Transform
    var _transform_stack: List[Transform]

    def __init__(out self, *, var _state: _PersistentCanvasState):
        """Adopt the carried-over state, its starting style and this frame's
        mapping, and open the frame with a clear unless `autoclear` is
        off."""
        var state = _state^
        self._view = state._view
        self._width = state._view.width
        self._height = state._view.height
        self._scale = state._view.scale
        self._state = state^
        # The starting style's roles take the scheme's colours, in case
        # the last frame changed the scheme.
        self._style = self._state.style
        self._style._resolve_roles(self._state.color_scheme)
        self._base = self._view.base_matrix()
        self._base_inv = self._base.inverse()
        self.camera = self._state.camera
        self._cached_camera = self.camera
        self._cached_time = 0.0
        # The stack starts empty, so the base mapping under the camera is the
        # current transform; user transforms compose on top of it.
        self._user = Transform()
        self._user_inv = Transform()
        self._transform = self._base
        self._transform_inv = self._base_inv
        self._transform_stack = List[Transform]()
        self._sync_transform()
        self._state._backend[].begin_frame(
            self._base, self._width, self._height, self._view.content()
        )
        # Recorded here rather than by the loop so both loops get it from one
        # place, and so a program's own `background()` can coalesce with it.
        if self._state.autoclear:
            self._state._backend[].buffer.open_with_clear(
                clear_command(self._state.color_scheme.background)
            )
        ref buffer = self._state._backend[].buffer
        buffer.opened_at = buffer.recorded

    def _keep_style_and_reset_transform(mut self):
        """Keep the style as the one every frame starts from, and return the
        transforms to how a frame starts, keeping what was drawn and the
        camera: between `__init__` and frame 1's `update`, which share this
        canvas, so that `update` starts from the style `__init__` left and
        from no transform in frame 1 as in every later frame. The camera
        `__init__` set holds, as it does from one frame to the next."""
        self._state.style = self._style
        self._user = Transform()
        self._user_inv = Transform()
        self._transform_stack = List[Transform]()
        self._sync_transform()

    @always_inline
    def __init__(
        out self,
        width: Number,
        height: Number,
        *,
        pixel_scale: Number = 1.0,
        antialiasing: Antialiasing = Antialiasing.MEDIUM,
        color_scheme: Optional[ColorScheme] = None,
    ) raises:
        """An offscreen canvas of `width` by `height` screen units, with
        `pixel_scale` pixels to the unit: `pixel_scale=canvas.pixel_scale()` matches the
        window's density. The program stops unless `width`, `height`, and
        `pixel_scale` are each more than 0.

        Screen space as on the frame canvas: origin centred, y up. Always
        rasterised on the CPU, whatever backend the program runs on; what
        comes out of it is an `Image`, which any canvas can draw.

        Its colour roles and starting style come from a scheme of its own,
        `color_scheme`, or `ColorScheme.light()` when none is given, whatever
        the frame canvas's is. To draw in the frame's, pass
        `color_scheme=canvas.color_scheme()`.
        """
        # The library checks the size and builds the canvas, stopping the
        # program over a mistake, naming this line: its checks' messages and
        # the canvas's state would otherwise be compiled into the program.
        # The location crosses in a slot, as in `UI.update`.
        var location = Slot(call_location())
        var canvas = Slot(Optional[Canvas]())
        var error = Slot(String())
        var ok = entry[_NewCanvas, "create_canvas_new"]()(
            Float64(width),
            Float64(height),
            Float64(pixel_scale),
            address(antialiasing),
            location.address(),
            size_of[Canvas](),
            canvas.address(),
            error.address(),
        )
        _ = location^  # passed by address only: kept alive past the call
        check(ok, error^)
        var made = canvas^.take()
        self = made.take()
        if color_scheme:
            self.set_color_scheme(color_scheme.value())

    @staticmethod
    def _check_new(
        width: Float64,
        height: Float64,
        pixel_scale: Float64,
        at: SourceLocation,
    ):
        """Stop the program unless an offscreen canvas can be `width` by
        `height` at `pixel_scale`, naming `at`: in the library."""
        if not (width > 0 and height > 0):
            _stop(
                "Canvas",
                String(
                    "width and height must be more than 0, got width=",
                    width,
                    ", height=",
                    height,
                ),
                at,
            )
        _check_pixel_scale("Canvas", pixel_scale, at)

    def __init__(
        out self,
        *,
        _width: Float64,
        _height: Float64,
        _scale: Float64,
        _antialiasing: Antialiasing,
    ) raises:
        # At least a pixel a side: a canvas with none could map nothing.
        var pixel_w = max(Int(_width * _scale + 0.5), 1)
        var pixel_h = max(Int(_height * _scale + 0.5), 1)
        var state = _PersistentCanvasState()
        state.autoclear = False
        state._backend[].antialiasing = _antialiasing
        state._set_viewport(Autoscale.FIT, _width, _height, pixel_w, pixel_h)
        state._backend[].target = MemorySurface(pixel_w, pixel_h)
        self = Canvas(_state=state^)

    def _offscreen(self) -> Bool:
        """Whether this is a program's own canvas rather than a frame's."""
        return Bool(self._state._backend[].target)

    def _release(deinit self) -> _PersistentCanvasState:
        """Hand back the state the next frame's `Canvas` should start from.

        Consumes the canvas, so the recording is complete before the loop
        presents it: nothing can append to a frame that is being replayed.

        Only the camera is written back: it is a field the program assigns,
        so the canvas holds the live copy. `self._view` is this frame's copy
        of a mapping the loop re-derives every frame, and the other settings
        a program sets on the canvas that outlive the frame are written to
        `_state` directly.
        """
        var state = self._state^
        state.camera = self.camera
        return state^

    def width(self) -> Float64:
        """The width in screen units, `right() - left()`: the design width
        under `Autoscale.FIT`, more under `EXTEND` as the window grows (by
        a fraction of a unit too, as the window's pixels divide out), the
        window's pixels under `OFF`. Rebuilt every frame."""
        return self._width

    def height(self) -> Float64:
        """The height in screen units, `top() - bottom()`; see `width`."""
        return self._height

    def bounds(self) -> Rectangle:
        """The screen as a rectangle in screen space, `left()` to `right()`
        and `bottom()` to `top()`: centred on the origin, `width()` by
        `height()`. What `snapshot` and `clip` take, and what `contains`
        asks whether something is on the screen."""
        return Rectangle(Point(0.0, 0.0), self._width, self._height)

    def bounds(self, text: Text) -> Rectangle:
        """The rectangle `text` covers when drawn in the current style: as
        wide as its widest line and as tall as `text_height` measures it,
        placed where `text_alignment` anchors it on `text.position`.

        ```mojo
        # In `update`, with a `caption: Text` field: a plate behind it.
        var plate = canvas.bounds(self.caption).inset(-8)
        with canvas.style(fill=Color.BLACK, text_color=Color.WHITE):
            canvas.draw(plate)
            canvas.draw(self.caption)
        ```

        It is in the space the text is drawn in, as a shape's `bounds` is,
        and measured at the current transform's scale, so it matches what
        `canvas.draw(text)` draws there.
        """
        var wrap = text._wrap()
        var width = self._measure(text.value, wrap, _TEXT_WIDTH)
        var height = self._measure(text.value, wrap, _TEXT_HEIGHT)
        var align = self._style.text_alignment
        var center = text.position + align._anchor()._to_center(width, height)
        if align._is_baseline():
            # The box hangs from the top of the first line, which stands on
            # the position.
            center.y = text.position.y + self.text_ascent() - height / 2
        return Rectangle(center, width, height)

    def bounds(mut self, text: Text, *, style: Style) -> Rectangle:
        """The rectangle `text` covers when drawn in `style`, applied over the
        current style as `canvas.draw(text, style=style)` applies it."""
        var saved = self._style
        self._style.apply(style, self._state.color_scheme)
        var covered = self.bounds(text)
        self._style = saved
        return covered

    def pixel_scale(self) -> Float64:
        """Pixels per screen unit: what font size, stroke thickness, and image
        size are scaled by. On the window's canvas, the frame's pixel density
        times the design's scale under autoscale."""
        return self._scale

    def left(self) -> Float64:
        """Screen x of the left edge: negative, since the origin is centred."""
        return self._view.left()

    def right(self) -> Float64:
        """Screen x of the right edge: positive, since the origin is
        centred."""
        return self._view.right()

    def bottom(self) -> Float64:
        """Screen y of the bottom edge: negative, since y grows upward."""
        return self._view.bottom()

    def top(self) -> Float64:
        """Screen y of the top edge: positive, since y grows upward."""
        return self._view.top()

    def _drew(self) -> Bool:
        """Whether anything was recorded since the frame opened. A draw,
        `background`, or a frame-wide setting such as the antialiasing
        counts; the frame's own autoclear doesn't. Read before
        `_render_letterbox`, which is the loop's, not the program's."""
        ref backend = self._state._backend[]
        return backend.buffer.recorded != backend.buffer.opened_at

    def _is_empty(self) -> Bool:
        """Whether the frame holds nothing the program drew, only the clear
        it opened with, if that. Unlike `_drew`, a setting such as the
        autoclear or the colour scheme doesn't count as drawing."""
        ref buffer = self._state._backend[].buffer
        return len(buffer.commands) == (1 if buffer.autoclear_head else 0)

    def _keep_picture(mut self):
        """Keep what `__init__` drew as the still picture. It always opens
        with a clear, even with the autoclear off: that keeps the last
        frame's pixels, and every frame of a still picture is the whole of
        it."""
        self.set_autoclear_enabled(True)
        self._state._backend[].keep_picture()

    def _record_picture(mut self):
        """Record the still picture as this frame, at this frame's size."""
        self._state._backend[].record_picture(self._base, self._scale)

    def _render_letterbox(mut self, color: Color):
        """Record the window area outside the design bounds, in `color`.

        Runs after render, so it doubles as the clip for anything rendered past
        the edges of the design area. Nothing to do under `Autoscale.EXTEND`:
        the design covers the whole frame, so there is neither a bar to paint
        nor an out-of-bounds region to clip, and rounding the extended size
        could otherwise leave a one-pixel seam along an edge.
        """
        var bars = self._letterbox(color)
        if bars:
            self._state._backend[].buffer.record(bars.take())

    def _letterbox(self, color: Color) -> Optional[RenderCommand]:
        """The bars `_render_letterbox` records, in `color`, or `None` when
        the frame has none.

        The one command whose geometry is already in device pixels: it is the
        frame's clip rather than something the program drew, so no transform
        applies to it.
        """
        if not self._view.has_bars():
            return None
        var (x0, y0, x1, y1) = self._view.content()
        return letterbox_command(
            color, Float64(x0), Float64(y0), Float64(x1), Float64(y1)
        )

    # `_uniform`, `_pixel_scale`, `_device_bounds`, and `_stroke_thickness_px`
    # are properties of a matrix, not of a frame, and only the replay needs
    # them, so they live in `_transform.mojo`.

    def translate(mut self, delta: Vector):
        """Move everything drawn after this, until the end of the frame, by
        `delta`, as Processing's `translate` does.

        It applies inside whatever transform is already current, so a
        `rotate` after it turns about the point it moved to. Wrap the
        drawing in `with canvas.transform():` to undo it when the block
        ends.

        ```mojo
        with canvas.transform():
            canvas.translate(Vector(100, 0))
            canvas.rotate(PI / 4)
            canvas.rectangle((0, 0), 40, 40)  # turned about (100, 0)
        ```
        """
        self._apply_transform(Transform(translation=Vector(delta.x, delta.y)))

    def rotate(mut self, angle: Number, *, about: Point = Point(0, 0)):
        """Turn everything drawn after this, until the end of the frame,
        counter-clockwise by `angle` radians about the point `about`: the
        current origin unless given, as Processing's `rotate` does. See
        `translate`."""
        var around = Vector(about)
        self._apply_transform(
            Transform(translation=around - around.rotate(angle), rotation=angle)
        )

    def scale(mut self, factor: Number, *, about: Point = Point(0, 0)):
        """Make everything drawn after this, until the end of the frame,
        `factor` times as big about the point `about`, which stays where it
        is: the current origin unless given, as Processing's `scale` does.
        See `translate`."""
        self.scale(factor, factor, about=about)

    def scale(
        mut self,
        horizontal: Number,
        vertical: Number,
        *,
        about: Point = Point(0, 0),
    ):
        """Stretch everything drawn after this, until the end of the frame,
        by `horizontal` across and `vertical` up and down about the point
        `about`, which stays where it is: the current origin unless given. A
        negative value mirrors. See `translate`."""
        var x = Float64(horizontal)
        var y = Float64(vertical)
        self._apply_transform(
            Transform(
                translation=Vector(about.x * (1 - x), about.y * (1 - y)),
                scale_x=x,
                scale_y=y,
            )
        )

    def transform(mut self) -> _TransformGuard[origin_of(self)]:
        """Keep the current transform for a `with` block, and restore it when
        the block ends, as Processing's `pushMatrix` and `popMatrix` do.

        `translate`, `rotate`, and `scale` inside the block are undone at its
        end, so a helper that draws with them doesn't change what its
        caller draws next.

        ```mojo
        with canvas.transform():
            canvas.translate(Vector(self.position))
            canvas.rotate(self.angle)
            canvas.rectangle((0, 0), 40, 40)
        ```
        """
        self._push_transform(Transform())
        return _TransformGuard[origin_of(self)](_canvas=self)

    def transform(
        mut self, transform: Transform
    ) -> _TransformGuard[origin_of(self)]:
        """Apply `transform` to everything drawn inside a `with` block, on top of the
        current transform, and restore the current transform when the block
        ends.

        ```mojo
        with canvas.transform(Transform(translation=Vector(50, 50))):
            canvas.rectangle((0, 0), 100, 100)
        ```

        The block restores the transform on exit, including on an early
        return or a raise.
        """
        self._push_transform(transform)
        return _TransformGuard[origin_of(self)](_canvas=self)

    def style(
        mut self,
        *,
        fill: OptionalFill = None,
        fill_enabled: Optional[Bool] = None,
        stroke: OptionalColor = None,
        stroke_thickness: OptionalNumber = None,
        stroke_enabled: Optional[Bool] = None,
        stroke_alignment: Optional[StrokeAlign] = None,
        stroke_cap: Optional[StrokeCap] = None,
        stroke_join: Optional[StrokeJoin] = None,
        stroke_dash: Optional[StrokeDash] = None,
        corner_radius: OptionalNumber = None,
        text_color: OptionalColor = None,
        font: Optional[Font] = None,
        font_size: OptionalNumber = None,
        font_weight: Optional[FontWeight] = None,
        italic: Optional[Bool] = None,
        line_spacing: OptionalNumber = None,
        text_alignment: Optional[TextAlign] = None,
        tint: OptionalColor = None,
        opacity: OptionalNumber = None,
        blend_mode: Optional[BlendMode] = None,
        shadow: OptionalColor = None,
        shadow_offset: Optional[Vector] = None,
        shadow_blur: OptionalNumber = None,
        shadow_spread: OptionalNumber = None,
        shadow_inset: Optional[Bool] = None,
        shadow_follows_transform: Optional[Bool] = None,
        shadow_enabled: Optional[Bool] = None,
    ) -> _StyleGuard[origin_of(self)]:
        """Scope style changes to a `with` block, restoring the previous style
        on exit.

        Each keyword applied does what the style call named after it does:
        `fill=` what `fill(...)` does, `fill_enabled=` what `fill_enabled(...)`
        does, and a keyword for one detail of a part, such as `shadow_blur=`,
        what that keyword of the part's call does, `shadow(blur=...)`. The rest
        of the style is kept. `fill=` takes a colour, a role, a `Gradient`, a
        `Pattern`, an `Image`, or a `Shader`, as `fill(...)` does. With no keywords it only scopes: for helpers that
        set style before rendering, where without it a callee's
        `disable_stroke()` silently applies to whatever the caller renders
        next.

        ```mojo
        with canvas.style(fill=Color.RED, stroke_enabled=False):
            canvas.circle(position, 10)
        ```
        """
        var style_guard = _StyleGuard[origin_of(self)](_canvas=self)
        if fill._gradient:
            self.fill(fill._gradient.value())
        elif fill._pattern:
            self.fill(fill._pattern.value())
        elif fill._shader:
            self._style.set_fill_source(StyleFill(fill._shader.value()))
        elif fill:
            self._fill(fill._color)
        if stroke or stroke_thickness:
            self._stroke(stroke, stroke_thickness)
        # After the colors, which switch fill and stroke on: an explicit
        # `*_enabled=False` beside a colour wins.
        if fill_enabled:
            self.fill_enabled(fill_enabled.value())
        if stroke_enabled:
            self.stroke_enabled(stroke_enabled.value())
        if stroke_alignment:
            self.stroke_alignment(stroke_alignment.value())
        if stroke_cap:
            self.stroke_cap(stroke_cap.value())
        if stroke_join:
            self.stroke_join(stroke_join.value())
        if stroke_dash:
            self.stroke_dash(stroke_dash.value())
        if corner_radius:
            self.corner_radius(corner_radius.value())
        if text_color:
            self._style.set_text_color(text_color, self._state.color_scheme)
        if font:
            self.font(font.value())
        if font_size:
            self.font_size(font_size.value())
        if font_weight:
            self.font_weight(font_weight.value())
        if italic:
            self.italic(italic.value())
        if line_spacing:
            self.line_spacing(line_spacing.value())
        if text_alignment:
            self.text_alignment(text_alignment.value())
        if tint:
            self._style.set_tint(tint, self._state.color_scheme)
        if opacity:
            self.opacity(opacity.value())
        if blend_mode:
            self.blend_mode(blend_mode.value())
        if (
            shadow
            or shadow_offset
            or shadow_blur
            or shadow_spread
            or shadow_inset
            or shadow_follows_transform
        ):
            self.shadow(
                shadow,
                offset=shadow_offset,
                blur=shadow_blur,
                spread=shadow_spread,
                inset=shadow_inset,
                follows_transform=shadow_follows_transform,
            )
        # After the shadow parts, which switch it on: an explicit
        # `shadow_enabled=False` beside them wins.
        if shadow_enabled:
            self.shadow_enabled(shadow_enabled.value())
        return style_guard^

    def style(mut self, style: Style) -> _StyleGuard[origin_of(self)]:
        """Apply the parts `style` sets for a `with` block, then restore the
        whole style as it was.

        Each part does what the style call named after it does, and a part
        `style` leaves unset keeps its current value. Applied as soon as this is called, like
        `transform(m)`, so outside a `with` it holds for the rest of the
        frame.

        ```mojo
        with canvas.style(self.label_style):
            canvas.text("Score", (0, canvas.top() - 20))
        ```
        """
        var style_guard = _StyleGuard[origin_of(self)](_canvas=self)
        self._style.apply(style, self._state.color_scheme)
        return style_guard^

    def _with_style(
        mut self, style: _ResolvedStyle
    ) -> _StyleGuard[origin_of(self)]:
        """`style(s)` for a style already resolved: how the library applies
        the looks it built itself, such as a widget's."""
        return _StyleGuard[origin_of(self)](_canvas=self, _style=style)

    def _push_transform(mut self, m: Transform):
        # Parent first, then child: a point is mapped by the innermost matrix
        # before the ones it nests inside. Composing the other way round would
        # apply the outer transform last, so a nested translate would move in
        # the frame of its own children rather than its parent's.
        self._transform_stack.append(self._user)
        self._user = self._user @ m
        self._sync_transform()

    def _apply_transform(mut self, m: Transform):
        # Like `_push_transform`, composed inside the current transform, but
        # without a push: it lasts until a guard pops past it or the frame
        # ends.
        self._user = self._user @ m
        self._sync_transform()

    def _pop_transform(mut self):
        if len(self._transform_stack) > 0:
            self._user = self._transform_stack.pop()
            self._sync_transform()

    def _sync_transform(mut self):
        if self.camera._has_shaken():
            self._cached_time = _scaled_now()
            self.camera._forget_finished_shake(self._cached_time)
        self._user_inv = self._user.inverse()
        var cam_m = self.camera.transform()
        self._transform = self._base @ cam_m @ self._user
        self._transform_inv = self._user_inv @ cam_m.inverse() @ self._base_inv
        self._cached_camera = self.camera

    @always_inline
    def _check_camera(mut self):
        """Rebuild `_transform` if the program moved the camera, or the run's
        time moved on, since it was built. Every reader of `_transform` calls
        it first."""
        if self._camera_changed():
            self._sync_transform()

    def _camera_changed(self) -> Bool:
        if self.camera != self._cached_camera:
            return True
        return self.camera._has_shaken() and _scaled_now() != self._cached_time

    def _current_transform(self) -> Transform:
        """`_transform` as `_check_camera` would leave it, for a reader that
        can't rebuild the cache."""
        if self._camera_changed():
            return self._base @ self.camera.transform() @ self._user
        return self._transform

    def to_screen(self, local: Point) -> Point:
        """A point in the current transform's frame, in screen space: through
        the transform, then the camera (none inside `overlay`). Where
        something drawn at `local` lands on screen.

        For its position in world space, ask the camera:
        `canvas.camera.to_world(canvas.to_screen(local))`.
        """
        return (self.camera.transform() @ self._user).apply(local)

    def clip[
        S: Region
    ](mut self, shape: S, *, invert: Bool = False) -> _ClipGuard[
        origin_of(self)
    ]:
        """Render only inside `shape` for a `with` block, or, with
        `invert`, only outside it. `shape` is any `Region`: a `Rectangle`,
        `Circle`, `Triangle`, `Sector`, `Polygon`, or `Shape`, rounded by its
        own `corner_radius`; a polygon's inside is by the nonzero rule, and
        a path's by its `fill_rule`.

        ```mojo
        with canvas.clip(Rectangle((0, 0), 200, 120)):
            canvas.image(self.photo, (0, 0))
        ```

        `shape` is placed by the transform and camera current here, and
        stays there for the block: a `transform` or `overlay` inside it moves
        what is rendered, not the clip. A clip inside another keeps only what
        both keep. Every render call is clipped, its shadow and `background()`
        included; the letterbox is not. The clip's edge is the edge
        `canvas.draw(shape)` would have.

        Closes on exit, including on an early return or a raise. It works
        only as a `with` block: a bare `canvas.clip(shape)` doesn't compile.
        """
        self._check_camera()
        var capture = RegionCapture(
            self._transform,
            self._scale,
        )
        draw_geometry(shape, capture)
        return _ClipGuard[origin_of(self)](
            _canvas=self, _region=capture.command.take(), _invert=invert
        )

    def view(self) -> Rectangle:
        """The part of world space the canvas shows through its camera, as a
        rectangle: centred on the camera's position, the screen's size divided
        by the zoom, and turned with the camera. Test what to draw against it
        to skip what is off screen.

        It answers in world space whatever transform is current. Inside
        `overlay`, which suspends the camera, it is the screen, `bounds()`.

        ```mojo
        # In `update`:
        for tree in self.trees:
            if canvas.view().intersects(tree.bounds()):
                canvas.draw(tree)
        ```
        """
        var zoom = self.camera.zoom()
        return Rectangle(
            self.camera.to_world(self.bounds().center()),
            self._width / zoom,
            self._height / zoom,
            rotation=self.camera.rotation(),
        )

    def to_local(self, screen: Point) -> Point:
        """A screen-space point (`app.input.mouse_position`, say) in the current
        transform's frame: back through the camera (none inside `overlay`),
        then the transform. So `canvas.to_local(app.input.mouse_position)` picks
        in the frame a shape is drawn in, with or without a camera.

        A transform that can't be undone, such as `canvas.scale(0)`, squashes
        every local point onto a line or a point, so no local point answers
        for `screen`: the result is then `Point(nan, nan)`, which no shape
        contains.
        """
        if not self._user._invertible():
            return Point(nan[DType.float64](), nan[DType.float64]())
        return self._user_inv.apply(self.camera.to_world(screen))

    @always_inline
    def parallax(mut self, factor: Number) -> _ParallaxGuard[origin_of(self)]:
        """Draw a `with` block as a layer `factor` times as far as the camera
        moves: a factor of 0 stays put, as a sky does, 0.5 moves half as far,
        as distant hills do, 1 is the camera itself, and more than 1 moves
        further, as a foreground does. The camera's position and shake are
        scaled by `factor`, its zoom is raised to the power `factor`, and its
        rotation is kept.

        Restores the camera on exit, including on an early return or a raise,
        so a change to `canvas.camera` inside the block doesn't last. It
        works only as a `with` block: a bare `canvas.parallax(0.5)` doesn't
        compile. A negative factor stops the program.

        ```mojo
        # In `update`:
        with canvas.parallax(0):
            canvas.image(self.sky, (0, 0), canvas.width(), canvas.height())
        with canvas.parallax(0.5):
            canvas.image(self.hills, (0, -100))
        canvas.image(self.level, (0, 0))  # the world, through the camera
        with canvas.parallax(1.5):
            canvas.image(self.leaves, (0, -200))
        ```
        """
        if not Float64(factor) >= 0:
            _stop(
                "Canvas.parallax",
                String("factor must be 0 or more, got ", Float64(factor)),
                call_location(),
            )
        return _ParallaxGuard[origin_of(self)](
            _canvas=self, _factor=Float64(factor)
        )

    def overlay(mut self) -> _OverlayGuard[origin_of(self)]:
        """Suspend the camera and any active transform for a `with` block, so
        what's rendered inside lands in screen space regardless of where the
        camera looks: for a HUD or other UI that must stay put.

        Pops back to whatever camera and transform were active on exit,
        including on an early return or a raise. It works only as a `with`
        block: a bare `canvas.overlay()` doesn't compile.
        """
        return _OverlayGuard[origin_of(self)](_canvas=self)

    def fill(mut self, color: Color):
        """Paint the inside of shapes with `color`, switching the fill on. It
        replaces any gradient, pattern, or shader. The fill is *off* by
        default, so shapes have none until a `fill` call or `enable_fill()`
        switches it on.

        Holds until changed or until the frame ends. Called in `__init__`,
        it holds in every frame: each frame starts from the style `__init__`
        left, so what `update` sets never leaks into the next one.
        """
        self._fill(color)

    def fill(mut self, role: ColorRole):
        """Paint the inside of shapes in the colour scheme's colour for
        `role`, such as `ColorRole.PRIMARY`, switching the fill on, as
        `fill(color)` does. The colour follows the canvas's scheme,
        `color_scheme()`: a later `set_color_scheme` changes it for what is
        drawn after it, not for what was drawn before.
        """
        self._fill(role)

    def _fill(mut self, color: OptionalColor):
        """What both `fill` overloads for a colour or a role and
        `style(fill=...)` do: set the colour, clear any gradient, pattern,
        or shader, and switch the fill on."""
        self._style.set_fill_color(color, self._state.color_scheme)
        self._style.fill_source = None
        self._style.fill_enabled = True

    def fill(mut self, gradient: Gradient):
        """Paint the inside of shapes with `gradient`, switching the fill on.
        It spans each shape's own bounding box, so it moves and turns with
        the shape; see `Gradient`. Only fills take one: strokes, text, and
        shadows keep their colours.

        Holds until another `fill` replaces it or the frame ends. The fill
        colour is kept meanwhile, so `fill(color)` alone brings a solid back.
        """
        self._style.set_fill_source(StyleFill(gradient))

    def fill[S: Shader](mut self, shader: S):
        """Paint the inside of shapes with `shader`, a program's own
        per-pixel effect, switching the fill on. Each pixel of a shape takes
        the colour `shader.color` gives it; see `Shader` and `Pixel`.

        A fill's `Pixel` has its `position` in the coordinates the shape
        was drawn in, so the shader moves and turns with the shape, and its
        `local` across the shape's own bounding box, as a `Gradient` spans
        it. A fill has no source: `pixel.color` and `pixel.sample` are
        `Color.TRANSPARENT`. Tint and opacity multiply the colours it gives.
        Only fills take one: strokes, text, and shadows keep their colours.

        The shader is copied, so changing it afterwards changes nothing
        already set: build a new one with new settings and call `fill`
        again. Holds until another `fill` replaces it or the frame ends.

        ```mojo
        # In `update`:
        canvas.fill(Ripple(Float32(app.time.elapsed), (0, 0)))
        canvas.circle((0, 0), 120)
        ```
        """
        self._style.set_fill_source(StyleFill(_ShaderPaint.of(shader)))

    def fill(mut self, pattern: Pattern):
        """Paint the inside of shapes with `pattern`, its image repeated
        from the origin, switching the fill on. The tiles follow the
        transform, and two shapes side by side line up; see `Pattern`. Only
        fills take one: strokes, text, and shadows keep their colours.

        Holds until another `fill` replaces it or the frame ends. The fill
        colour is kept meanwhile, so `fill(color)` alone brings a solid back.
        """
        self._style.set_fill_source(StyleFill(pattern))

    def fill(mut self, image: Image):
        """Paint the inside of shapes with `image`, switching the fill on: a
        photo in a circle. The image covers each shape's bounding box, the
        box a `Gradient` spans: scaled to reach both of its edges, keeping
        its proportions, centred, and cropped where it overhangs. It moves
        and turns with the shape. To repeat an image instead, fill with a
        `Pattern`.

        It is tinted and faded by the style's `tint` and `opacity`, and holds
        as `fill(pattern)` does. An image with no pixels fills nothing.
        """
        self.fill(Pattern(_covering=image))

    def stroke(mut self, color: Color, thickness: OptionalNumber = None):
        """Stroke shapes with `color`, switching the stroke on. A `thickness`
        left unset keeps the current one. The stroke is *on* by default, in
        the colour scheme's `ColorRole.ON_SURFACE`, 1 unit thick, so a shape
        drawn without `disable_stroke()` has one.

        Thickness is in world units, scaled by autoscale like every other
        coordinate. A thickness of 0 or less draws no stroke. A positive
        thickness rounds to whole pixels once scaled, with a minimum of one.
        """
        self._stroke(color, thickness)

    def stroke(mut self, role: ColorRole, thickness: OptionalNumber = None):
        """Stroke shapes in the colour scheme's colour for `role`, such as
        `ColorRole.OUTLINE`, switching the stroke on, as `stroke(color)` does.
        The colour follows the canvas's scheme, as `fill(role)`'s does.
        """
        self._stroke(role, thickness)

    def stroke(mut self, *, thickness: Number):
        """Stroke shapes `thickness` world units thick, switching the stroke on
        and keeping its colour. A thickness of 0 or less draws no stroke."""
        self._stroke(None, thickness)

    def _stroke(mut self, color: OptionalColor, thickness: OptionalNumber):
        """What the `stroke` overloads and `style(stroke=...)` do: set what
        they are given and switch the stroke on."""
        if color:
            self._style.set_stroke_color(color, self._state.color_scheme)
        if thickness:
            self._style.stroke_thickness = thickness.value()
        self._style.stroke_enabled = True

    def enable_fill(mut self):
        """Switch the fill back on, with the colour, gradient, pattern, or
        shader it had: the colour scheme's `ColorRole.PRIMARY` if none was
        set. `fill(...)` switches it on too."""
        self._style.fill_enabled = True

    def disable_fill(mut self):
        """Switch the fill off, so shapes are drawn without one. Its colour
        and any gradient, pattern, or shader are kept, so `enable_fill()`
        brings the same fill back."""
        self._style.fill_enabled = False

    def fill_enabled(mut self, enabled: Bool):
        """Switch the fill on or off as `enabled` says, for a condition such
        as `canvas.fill_enabled(selected)`. For a fixed choice,
        `enable_fill()` and `disable_fill()` read better."""
        self._style.fill_enabled = enabled

    def enable_stroke(mut self):
        """Switch the stroke back on, with the colour and thickness it had.
        `stroke(...)` switches it on too."""
        self._style.stroke_enabled = True

    def disable_stroke(mut self):
        """Switch the stroke off, so shapes are drawn without an outline. Its
        colour and thickness are kept, so `enable_stroke()` brings the same
        stroke back."""
        self._style.stroke_enabled = False

    def stroke_enabled(mut self, enabled: Bool):
        """Switch the stroke on or off as `enabled` says, for a condition.
        For a fixed choice, `enable_stroke()` and `disable_stroke()` read
        better."""
        self._style.stroke_enabled = enabled

    def stroke_alignment(mut self, alignment: StrokeAlign):
        """Place the stroke of every region inside its edge
        (`StrokeAlign.INSIDE`, the default), centred on it (`CENTER`) or
        around it (`OUTSIDE`). The fill meets the stroke's inner edge. Lines
        and curves have no inside and are always stroked centred, so it
        changes nothing there. Doesn't switch the stroke on."""
        self._style.stroke_alignment = alignment

    def stroke_cap(mut self, cap: StrokeCap):
        """Finish the open ends of lines and curves with `cap`:
        `StrokeCap.FLAT` (the default) flush with the end point, `ROUND` a
        half disc, `SQUARE` pushed out by half the thickness. A region's
        stroke and a closed curve have no ends, so it changes nothing there
        unless the stroke is dashed, when it finishes every dash.
        Doesn't switch the stroke on."""
        self._style.stroke_cap = cap

    def stroke_join(mut self, join: StrokeJoin):
        """Turn every corner a stroke makes with `join`: `StrokeJoin.MITER`
        (the default) in a point, bevelled once its point would reach more
        than twice the thickness past it (sharper than about 29°), `ROUND`
        with an arc, `BEVEL` with a straight cut. A region's
        stroke sits inside its edge by default, so its convex corners stay
        sharp there; see `StrokeJoin`. Doesn't switch the stroke on."""
        self._style.stroke_join = join

    def stroke_dash(mut self, dash: StrokeDash):
        """Break every stroke into dashes: `StrokeDash.DASHED` or `DOTTED`,
        scaled to the stroke's thickness, or exact lengths in world units
        such as `StrokeDash(12, 6)`. `StrokeDash.SOLID` (the default) draws
        it unbroken again. Each dash's ends take `stroke_cap`, a region's
        too; see `StrokeDash` for where a pattern starts. Doesn't switch
        the stroke on."""
        self._style.stroke_dash = dash

    def corner_radius(mut self, radius: Number):
        """Round the shapes built from numbers by `rectangle`, `triangle`,
        `polygon`, and `sector`, in world units, unless a call names its own
        `corner_radius`. A shape value carries its own radius, so
        `draw(shape)` and `clip(shape)` ignore this one: what is drawn from
        a shape is what its `contains` tests. Clamped per shape as the shape
        describes."""
        self._style.corner_radius = Float64(radius)

    def clear(mut self):
        """Discard everything drawn so far, back to how the canvas started.

        An offscreen canvas is transparent again. The frame canvas starts
        the frame over: opened with the clear to the colour scheme's
        background while the autoclear is on, or from the last frame's pixels while it is off.
        Style, transform, camera, and settings are untouched (this undoes
        drawing, not state), and inside a `clip` block the clip still
        applies to what is drawn next. To paint over what is there instead,
        use `background()`.
        """
        self._state._backend[].discard()
        if self._state.autoclear and not self._offscreen():
            self._state._backend[].buffer.open_with_clear(
                clear_command(self._state.color_scheme.background)
            )

    def background(mut self, color: Color):
        """Paint the whole framebuffer: the usual first call in `update`.

        A translucent colour blends instead of clearing, which is how motion
        trails are rendered: `canvas.background(Color(0x11, 0x11, 0x11, 24))`
        fades the previous frame a little further each time. Trails need
        `canvas.disable_autoclear()` called in `__init__`, or the frame's own clear wipes
        what they were fading.

        An opaque colour replaces the autoclear rather than
        stacking on it, so opening `update` with this costs one clear, not two.
        """
        self._state._backend[].buffer.record_clear(clear_command(color))

    def background(mut self, role: ColorRole):
        """Paint the whole framebuffer in the colour scheme's colour for
        `role`, as `background(color)` paints it in a colour:
        `canvas.background(ColorRole.SURFACE_CONTAINER)`.

        The frame already opens cleared to the scheme's background, so
        `ColorRole.BACKGROUND` is needed only to paint over what was drawn,
        such as after the autoclear was switched off.
        """
        self.background(self._state.color_scheme[role])

    def background(mut self, gradient: Gradient):
        """Paint the whole framebuffer with `gradient`: a sky, a vignette.

        It spans the screen, `left()` to `right()` and `bottom()` to
        `top()`, whatever the camera is doing; under `EXTEND` that is the
        whole window. Where `FIT` leaves letterbox bars, the bars are painted
        over it as usual.

        Like a colour, it replaces the autoclear if every stop
        is opaque, and blends over what is there otherwise.
        """
        self._state._backend[].buffer.record_clear(
            clear_command(
                gradient,
                self._base,
                self._width,
                self._height,
            )
        )

    def background(mut self, pattern: Pattern):
        """Paint the whole framebuffer with `pattern`: a tiled floor, a
        starry sky.

        Its tiles start at the screen's centre and ignore the camera, as
        `background(gradient)` does; to scroll a pattern with the world,
        fill a rectangle with it instead. It blends over what is there,
        including the autoclear, even where the image is opaque.
        """
        var clear = clear_command(
            pattern, self._base, self._width, self._height
        )
        self._intern_fill(clear)
        self._state._backend[].buffer.record_clear(clear^)

    def background(mut self, image: Image):
        """Paint the whole framebuffer with `image`, covering the screen,
        `left()` to `right()` and `bottom()` to `top()`, as
        `fill(image)` covers a shape: its proportions kept, centred, and
        cropped where it overhangs. It ignores the camera, and blends over
        what is there as `background(pattern)` does. An image with no pixels
        paints nothing.
        """
        self.background(Pattern(_covering=image))

    def background[S: Shader](mut self, shader: S):
        """Paint the whole framebuffer with `shader`: a backdrop worked out
        pixel by pixel, such as a field of noise.

        Its `Pixel`'s `position` is in the canvas's coordinates without the
        camera, and its `local` spans the screen, `left()` to `right()` and
        `bottom()` to `top()`, as a gradient background does. It has no
        source, so `pixel.color` and `pixel.sample` are `Color.TRANSPARENT`.
        It blends over what is there, since its colours are known only once
        it is drawn, so it never replaces the autoclear.
        """
        self._state._backend[].buffer.record_clear(
            clear_command(
                _ShaderPaint.of(shader),
                self._base,
                self._width,
                self._height,
            )
        )

    def filter[S: Shader](mut self, shader: S):
        """Shade everything drawn on this canvas so far with `shader`: each
        pixel is replaced by the colour `shader.color` gives it. A CRT's
        scan lines, a ripple, a glow, or a palette over the whole frame.

        The `Pixel`'s source is the canvas as it was drawn just before this
        call, so `pixel.color` is the pixel being replaced and
        `pixel.sample` reads around it, from what was drawn, not from what
        the filter has already shaded. Its `position` is in the canvas's
        coordinates without the camera, and its `local` spans the screen,
        `left()` to `right()` and `bottom()` to `top()`. Inside a
        `canvas.clip`, only the pixels the clip keeps are replaced.

        What is drawn after the call lands on top, unfiltered, and a second
        filter shades what the first left. Each filter copies the whole frame
        before shading it, so it costs more than a shader fill over the whole
        canvas. It runs on the graphics card or the CPU as a fill does, as
        `app.window.shader_backend()` says.

        ```mojo
        # In `update`, after drawing the scene:
        var mouse = Point32(app.input.mouse_position)
        canvas.filter(Ripple(Float32(app.time.elapsed), mouse))
        ```
        """
        self._state._backend[].buffer.record(
            filter_command(
                _ShaderPaint.of(shader),
                self._base,
                self._width,
                self._height,
            )
        )

    @always_inline
    def save_image(
        mut self,
        path: Optional[String] = None,
        *,
        pixel_scale: OptionalNumber = None,
        transparent: Bool = False,
    ) raises:
        """Save this frame as a PNG at the design size, times `pixel_scale`,
        which is 1 unless given.

        Window-independent by construction: the size of the file is the space
        the program renders in, never the size of the window, and the letterbox
        bars are absent because they belong to a window this image is not of.
        The same call under either backend produces the same image: the
        capture is rasterised on the CPU from the recorded commands, so the
        GPU path needs no readback. That is what makes this the export to use
        for artwork, posters, and golden-image tests; use `save_screenshot` for
        what the user actually saw.

        `transparent` drops the frame's `background`, leaving alpha 0 wherever
        nothing was rendered. `pixel_scale` multiplies the output resolution.
        A scale that is not more than 0 stops the program.
        `pixel_scale=2.0` gives a 2x export of the identical layout.

        The file is written when this is called, and holds what the frame
        has drawn so far, as `color_at` and `snapshot` read it: a shape drawn
        after the call is not in it. So save at the end of `update` for the
        whole frame, or earlier to leave out what is drawn after, such as a
        HUD. With the autoclear off, it starts from the last frame's pixels,
        as the frame did: those are the window's, sampled to the image's
        size, so that part depends on the window and the backend. Every call writes a file, so one frame can be
        saved several times, at different sizes or to different paths.

        An offscreen canvas writes what it has drawn so far too. Its
        pixels are already rasterised, so it writes them as they are, at its
        own `pixel_scale()`, unless given another `pixel_scale`, which
        resamples them, and `transparent` keeps
        their alpha rather than dropping a `background` it has painted.

        The save happens whole or not at all, as `Image.save`'s does, so a
        crash or a full disk during it leaves an older file as it was. Any
        missing folders in the path are created. A failure to write, such as
        a full disk, raises here, so a `try` around the call can report it
        and carry on.

        Given a path, the file is saved there, replacing one already there.
        With no path, it is saved as `image-0001.png`, `image-0002.png`, and
        so on, numbered on from the highest already in the folder, so it
        never replaces an earlier one. To number a path of your own, or to
        know the name the file gets, pass `numbered_path("poster.png")`. A
        path that doesn't end in `.png`, in any case, stops the program.

        A relative `path` is resolved against the directory of the calling
        source file, not the working directory, as `Image.load`'s is.
        """
        self._save_image(
            _caller_relative(path.or_else("image.png")),
            not path,
            None,
            self._capture_scale(pixel_scale),
            transparent,
            call_location(),
        )

    @always_inline
    def save_image(
        mut self,
        region: Rectangle,
        path: Optional[String] = None,
        *,
        pixel_scale: OptionalNumber = None,
        transparent: Bool = False,
    ) raises:
        """Save what this frame has drawn inside `region` as a PNG of
        `region.width * pixel_scale` by `region.height * pixel_scale`
        pixels.

        Everything the whole-frame `save_image` says applies, with the
        region in place of the screen. `region` is in screen space, as
        `snapshot`'s is, so it is always upright. A turned region, a scale
        that is not more than 0, or a size that rounds to fewer than one
        pixel on either side stops the program. Outside the screen the file
        is transparent, or black unless `transparent` is set.

        ```mojo
        # In `update`, once the frame is drawn: the top-left quarter.
        var quarter = Rectangle(
            (canvas.left(), canvas.top()),
            canvas.width() / 2,
            canvas.height() / 2,
            anchor=Anchor.TOP_LEFT,
        )
        canvas.save_image(quarter, "quarter.png")
        ```
        """
        self._save_image(
            _caller_relative(path.or_else("image.png")),
            not path,
            region,
            self._capture_scale(pixel_scale),
            transparent,
            call_location(),
        )

    def _capture_scale(self, pixel_scale: OptionalNumber) -> Float64:
        """The scale a capture given `pixel_scale` is made at: when none was
        given, an offscreen canvas's own, which takes its pixels as they
        are, and 1 for the frame's, which doesn't depend on the window."""
        return pixel_scale.or_else(self._scale if self._offscreen() else 1.0)

    def _save_image(
        mut self,
        path: String,
        numbered: Bool,
        region: Optional[Rectangle],
        pixel_scale: Float64,
        transparent: Bool,
        at: SourceLocation,
    ) raises:
        """`save_image`, to a path already resolved, of `region`, or of the
        whole screen when it is `None`. The library checks `path`,
        `region`, and `pixel_scale`, stopping the program over a mistake in
        them, naming `at`, and then numbers the path when `numbered`."""
        # The location crosses in a slot, as in `UI.update`.
        var location = Slot(at)
        var error = Slot(String())
        var ok = entry[_SaveImage, "create_canvas_save_image"]()(
            address(self),
            address(path),
            numbered,
            address(region),
            pixel_scale,
            transparent,
            location.address(),
            error.address(),
        )
        _ = location^  # passed by address only: kept alive past the call
        check(ok, error^)

    def _save_image_here(
        mut self,
        path: String,
        region: Optional[Rectangle],
        pixel_scale: Float64,
        transparent: Bool,
    ) raises:
        """`_save_image`, in the library."""
        var area = region.or_else(self.bounds())
        if self._offscreen():
            var mem = self._read_offscreen(area, pixel_scale)
            mem.save(path, opaque=not transparent)
            return
        var capture = _capture_area(area, pixel_scale)
        var mem = self._state._backend[].capture(
            capture.width,
            capture.height,
            capture.scale,
            capture.to_target,
            transparent,
        )
        if region:
            # A clear paints the whole capture, which may reach past the
            # screen, where the frame has nothing.
            _clear_off_screen(mem, capture.to_target, self._width, self._height)
        mem.save(path, opaque=not transparent)

    @always_inline
    def save_svg(
        mut self,
        path: Optional[String] = None,
        *,
        transparent: Bool = False,
    ) raises:
        """Save this frame as an SVG at the design size.

        An SVG describes the shapes rather than their pixels, so it stays
        sharp at any size, and a drawing program such as Inkscape or
        Illustrator can edit it. Use it for print, for a logo, or to carry on
        drawing by hand, and `save_image` for pixels.

        **The file looks like the frame.** Shapes and curves are written as
        shapes and curves, with their gradients, patterns, strokes, dashes,
        outer shadows, transforms, and clips. Text is written as its letters' outlines, so it
        looks the same where the font isn't installed, but can't be edited as
        text. An image keeps its own pixels. An SVG can't hold everything
        Create draws, so the rest is embedded as an image, at two pixels to
        the unit, in its place among the shapes. `canvas.filter`, `BlendMode.ADD`,
        and `BlendMode.SUBTRACT` change what is already drawn in ways an SVG
        can't, so everything drawn up to there becomes one image.

        Like `save_image`, it saves the space the program draws in, whatever
        the window's size, without the letterbox bars, and it writes the file
        when it is called, holding what the frame has drawn so far. Only this
        frame's shapes are in it: with the autoclear off, what earlier frames
        left on the screen is embedded as an image underneath.

        `transparent` leaves out the frame's `background`, and what earlier
        frames left.

        Given a path, the file is saved there, replacing one already there.
        With no path, it is saved as `image-0001.svg`, `image-0002.svg`, and
        so on, numbered as `save_image`'s files are. A path that doesn't end
        in `.svg`, in any case, stops the program. A relative `path` is
        resolved against the directory of the calling source file.

        Any missing folders in the path are created, and the file is written
        whole or not at all, as `save_image`'s is. A failure to write, such
        as a full disk, raises. An offscreen canvas has already turned its shapes into pixels, so calling
        this on one stops the program.

        ```mojo
        # In `update`, once the frame is drawn:
        if app.input.just_pressed(Key.S):
            canvas.save_svg("poster.svg")
        ```
        """
        self._save_svg(
            _caller_relative(path.or_else("image.svg")),
            not path,
            None,
            transparent,
            call_location(),
        )

    @always_inline
    def save_svg(
        mut self,
        region: Rectangle,
        path: Optional[String] = None,
        *,
        transparent: Bool = False,
    ) raises:
        """Save what this frame has drawn inside `region` as an SVG of its
        size.

        Everything the whole-frame `save_svg` says applies, with the region in
        place of the screen. `region` is in screen space, as `save_image`'s
        is, so it is always upright: a turned region, or one whose width or
        height isn't more than 0, stops the program. Outside the screen the
        file is transparent.

        ```mojo
        # In `update`, once the frame is drawn:
        canvas.save_svg(Rectangle((0, 0), 300, 200), "logo.svg")
        ```
        """
        self._save_svg(
            _caller_relative(path.or_else("image.svg")),
            not path,
            region,
            transparent,
            call_location(),
        )

    def _save_svg(
        mut self,
        path: String,
        numbered: Bool,
        region: Optional[Rectangle],
        transparent: Bool,
        at: SourceLocation,
    ) raises:
        """`save_svg`, to a path already resolved, of `region`, or of the
        whole screen when it is `None`. The library checks the canvas and the
        region, stopping the program over a mistake, naming `at`, and then
        numbers the path when `numbered`."""
        # The location crosses in a slot, as in `UI.update`.
        var location = Slot(at)
        var error = Slot(String())
        var ok = entry[_SaveSVG, "create_canvas_save_svg"]()(
            address(self),
            address(path),
            numbered,
            address(region),
            transparent,
            location.address(),
            error.address(),
        )
        _ = location^  # passed by address only: kept alive past the call
        check(ok, error^)

    def _check_save_svg(
        self, path: String, region: Optional[Rectangle], at: SourceLocation
    ):
        """Stop the program unless `save_svg` can write `region` of this
        canvas to `path`, naming `at`: in the library."""
        comptime subject = "Canvas.save_svg"
        if self._offscreen():
            _stop(
                subject,
                (
                    "needs the frame canvas: an offscreen canvas has already"
                    " turned its shapes into pixels"
                ),
                at,
            )
        _check_extension(subject, path, ".svg", at)
        if not region:
            return
        ref area = region.value()
        if area.rotation != 0.0:
            _stop(subject, String("region must be upright, got ", area), at)
        if not (area.width > 0.0 and area.height > 0.0):
            _stop(
                subject,
                String(
                    "region's width and height must be more than 0, got ", area
                ),
                at,
            )

    def _save_svg_here(
        mut self, path: String, region: Optional[Rectangle], transparent: Bool
    ) raises:
        """`_save_svg`, in the library, which adds the subject to what this
        raises."""
        var document = frame_svg(
            self._state._backend[], region.or_else(self.bounds()), transparent
        )
        document._save(path, indent=2)

    def color_at(mut self, position: Point) raises -> Color:
        """The colour at `position` in what this frame has drawn so far.

        `position` is in screen space, whatever the camera or transform
        (a read is of the screen, not the scene), so
        `canvas.color_at(app.input.mouse_position)` picks under the mouse as it is.
        Outside the screen it is `Color.TRANSPARENT`.

        Reads what is drawn *so far*: a render call after this one does not
        change what it returned. The pixels are those `save_image` would
        write at scale 1, on either backend, without the letterbox. Reading
        replays the frame on the CPU once, and again only after something
        more is drawn, so many reads in a row cost one replay.

        With `canvas.disable_autoclear()`, a read starts from the last frame's
        pixels, as the frame did. On the GPU backend the first such read in a
        frame waits for the graphics card to hand them over.

        On an offscreen canvas a read replays what was drawn since the last
        one onto the canvas's own pixels, at its own `pixel_scale()`.
        """
        var color = Slot(Color.TRANSPARENT)
        var error = Slot(String())
        var ok = entry[_ColorAt, "create_canvas_color_at"]()(
            address(self),
            address(position),
            color.address(),
            error.address(),
        )
        check(ok, error^)
        return color^.take()

    def _color_at_here(mut self, position: Point) raises -> Color:
        """`color_at`, in the library."""
        if self._offscreen():
            self._state._backend[].bake(self._scale)
            var p = self._base._apply_xy(position.x, position.y)
            ref target = self._state._backend[].target.value()
            var px = Int(floor(p[0]))
            var py = Int(floor(p[1]))
            if px < 0 or py < 0 or px >= target.width or py >= target.height:
                return Color.TRANSPARENT
            return target.pixel(px, py)
        # The read is whole units, centred on the screen like the frame.
        ref backend = self._state._backend[]
        var x = Int(floor(position.x + Float64(backend.frame_w) / 2.0))
        var y = Int(floor(Float64(backend.frame_h) / 2.0 - position.y))
        if x < 0 or y < 0 or x >= backend.frame_w or y >= backend.frame_h:
            return Color.TRANSPARENT
        backend.read_frame(seeded=not self._state.autoclear)
        return backend.frame_read.value().pixel(x, y)

    @always_inline
    def snapshot(
        mut self, *, pixel_scale: OptionalNumber = None
    ) raises -> Image:
        """What this frame has drawn so far, as an `Image` of the whole
        screen: `width * pixel_scale` by `height * pixel_scale` pixels, at a
        `pixel_scale` of 1 unless given.

        Drawn back with `canvas.image(shot, (0, 0), canvas.width(),
        canvas.height())` it lines up with the frame exactly: a feedback
        effect is a snapshot kept as a field and drawn under the next frame.
        `pixel_scale=canvas.pixel_scale()` gives the window's own resolution instead.
        A scale that is not more than 0 or a size that rounds to zero pixels
        on either side stops the program. Everything `color_at` says about what
        is read applies.

        On an offscreen canvas `pixel_scale` is the canvas's own unless
        given, which reads its pixels as they are; any other value resamples
        them, nearest pixel. An image is drawn a unit to each of its pixels,
        so draw a snapshot of a canvas with a `pixel_scale` of 2 at the
        canvas's size to have it as it was drawn:
        `canvas.image(shot, (0, 0), layer.width(), layer.height())`.
        """
        return self._snapshot(
            self.bounds(), self._capture_scale(pixel_scale), call_location()
        )

    @always_inline
    def snapshot(
        mut self, region: Rectangle, *, pixel_scale: OptionalNumber = None
    ) raises -> Image:
        """What this frame has drawn so far inside `region`, as an `Image`
        of `region.width * pixel_scale` by `region.height * pixel_scale`
        pixels.

        `region` is in screen space, like `color_at`'s position, so it is always
        upright. A turned region, a scale that is not more than 0, or a size
        that rounds to fewer than one pixel on either side stops the program. Outside
        the screen the image is transparent.

        `pixel_scale` is 1 unless given, or on an offscreen canvas the
        canvas's own, which reads its pixels as they are; any other value
        resamples them, nearest pixel.
        """
        return self._snapshot(
            region, self._capture_scale(pixel_scale), call_location()
        )

    def _snapshot(
        mut self, region: Rectangle, pixel_scale: Float64, at: SourceLocation
    ) raises -> Image:
        """`snapshot`, through the library, which checks the region and
        stops the program over a mistake in it, naming `at`: the checks'
        messages write out the region, which a program would otherwise
        compile."""
        # The location crosses in a slot, as in `UI.update`.
        var location = Slot(at)
        var image = Slot(Optional[Image]())
        var error = Slot(String())
        var ok = entry[_Snapshot, "create_canvas_snapshot"]()(
            address(self),
            address(region),
            pixel_scale,
            location.address(),
            image.address(),
            error.address(),
        )
        _ = location^  # passed by address only: kept alive past the call
        check(ok, error^)
        var shot = image^.take()
        return shot.take()

    def _snapshot_here(
        mut self, region: Rectangle, pixel_scale: Float64
    ) raises -> Image:
        """`snapshot`, in the library."""
        var pw = Int(region.width * pixel_scale + 0.5)
        var ph = Int(region.height * pixel_scale + 0.5)
        if self._offscreen():
            var mem = self._read_offscreen(region, pixel_scale)
            return Image.from_rgba(pw, ph, mem.data)
        ref backend = self._state._backend[]
        if (
            pixel_scale == 1.0
            and pw == backend.frame_w
            and ph == backend.frame_h
            and region.position == Point(0.0, 0.0)
        ):
            # The whole screen at design size is what `color_at` reads,
            # so the two share one replay.
            backend.read_frame(seeded=not self._state.autoclear)
            return Image.from_rgba(pw, ph, backend.frame_read.value().data)
        var to_target = Transform(
            translation=Vector(
                (region.width / 2.0 - region.position.x) * pixel_scale,
                (region.height / 2.0 + region.position.y) * pixel_scale,
            )
        ) @ Transform(scale_x=pixel_scale, scale_y=-pixel_scale)
        var mem = backend.read(
            pw, ph, pixel_scale, to_target, not self._state.autoclear
        )
        return Image.from_rgba(pw, ph, mem.data)

    def _read_offscreen(
        mut self, region: Rectangle, scale: Float64
    ) raises -> MemorySurface:
        """An offscreen canvas's pixels inside `region`, `scale` pixels to
        the unit, once what was drawn since the last read is baked in."""
        ref backend = self._state._backend[]
        backend.bake(self._scale)
        ref target = backend.target.value()
        var pw = Int(region.width * scale + 0.5)
        var ph = Int(region.height * scale + 0.5)
        var mem = MemorySurface(pw, ph)
        if (
            pw == target.width
            and ph == target.height
            and region.position == Point(0.0, 0.0)
        ):
            # The whole canvas at its own density: the pixels as they are.
            mem.data = target.data.copy()
            return mem^
        var to_target = Transform(
            translation=Vector(
                (region.width / 2.0 - region.position.x) * scale,
                (region.height / 2.0 + region.position.y) * scale,
            )
        ) @ Transform(scale_x=scale, scale_y=-scale)
        _seed(mem, target, self._base, to_target)
        return mem^

    @always_inline
    def save_screenshot(
        mut self,
        path: Optional[String] = None,
    ) raises:
        """Save this frame as a PNG at the framebuffer's own resolution.

        The complement of `save_image`: this answers what the user *sees*, so
        it is the size of the frame's pixels, letterbox bars included, in
        the window's letterbox colour as the frame began. That makes it
        deliberately machine-dependent: the window's size and pixel density
        are in it, and two machines will not produce the same file. Right for
        a bug report or for sharing a running sketch; use `save_image` for
        anything that has to be reproducible.

        It is rendered on the CPU from what has been recorded, under either
        backend, so a GPU frame differs from it only along antialiased
        edges.

        As `save_image` does, it writes when it is called, holding what the
        frame has drawn so far, and starting from the last frame's pixels
        with the autoclear off. It creates any missing folders in the path
        and writes the file whole or not at all, as `save_image` does, and a
        failure to write raises here.

        An offscreen canvas writes at once: its own pixels, at its own
        density, alpha kept: it has no window to have been seen in.

        With no path, it is saved as `screenshot-0001.png`,
        `screenshot-0002.png`, and so on, numbered as `save_image`'s files
        are. A path that doesn't end in `.png`, in any case, stops the
        program.

        A relative `path` is resolved against the directory of the calling
        source file, as `save_image`'s is.
        """
        self._save_screenshot(
            _caller_relative(path.or_else("screenshot.png")),
            not path,
            call_location(),
        )

    def _save_screenshot(
        mut self, path: String, numbered: Bool, at: SourceLocation
    ) raises:
        """`save_screenshot`, to a path already resolved, which the library
        checks, stopping the program over one that isn't a PNG's, naming
        `at`, and then numbers when `numbered`."""
        # The location crosses in a slot, as in `UI.update`.
        var location = Slot(at)
        var error = Slot(String())
        var ok = entry[_SaveScreenshot, "create_canvas_save_screenshot"]()(
            address(self),
            address(path),
            numbered,
            location.address(),
            error.address(),
        )
        _ = location^  # passed by address only: kept alive past the call
        check(ok, error^)

    def _save_screenshot_here(mut self, path: String) raises:
        """`_save_screenshot`, in the library."""
        if self._offscreen():
            self._state._backend[].bake(self._scale)
            self._state._backend[].target.value().save(
                path, opaque=False, subject="Canvas.save_screenshot"
            )
            return
        # The window's pixels: commands carry the window's mapping already,
        # so the replay's own is the identity, `_base` after `screen_inv`.
        var mem = self._state._backend[].capture(
            self._view.pixel_w,
            self._view.pixel_h,
            self._view.scale,
            self._base,
            transparent=False,
            letterbox=self._letterbox(self._state.letterbox_color),
        )
        mem.save(path, subject="Canvas.save_screenshot")

    @always_inline
    def start_recording(
        mut self,
        path: Optional[String] = None,
        *,
        seconds: OptionalNumber = None,
        frames: Optional[Int] = None,
        fps: Number = 30.0,
        pixel_scale: Number = 1.0,
        dither: Bool = False,
        transparent: Bool = False,
    ) raises:
        """Record the frames from this one on as an animated GIF at `path`.

        Each frame is what `save_image` would save: the design size times
        `pixel_scale`, no letterbox, replayed on the CPU, so either backend and
        every machine records the same pixels, and a headless run records
        deterministically. Recording starts with the frame this is called
        in, captured whole however early in `update` it was called, and runs
        until `seconds` of the run's time or `frames` frames, until
        `stop_recording`, or until the run ends, which finishes the file;
        `cancel_recording` ends it without one. A new `start_recording`
        finishes the recording in progress first.

        Until it finishes, the frames stream to a temporary file of its own
        beside it, ending in `.partial`, which then replaces the file in one
        step: a file already there is untouched until then, and stays if the
        recording is cancelled. Any missing folders in the path are created.

        The run's clock is sampled `fps` times a second, so the GIF plays at
        the program's own speed whatever the display's rate: a window faster
        than `fps` skips frames, and a slow frame stays on screen longer. A
        GIF times frames in hundredths of a second, and many players slow
        anything faster than 50 fps, so `fps` is at most 50.

        Each frame gets a palette of its own: exact if it has 256 colours or
        fewer, the nearest 256 otherwise. `dither` mixes neighbouring pixels
        so smooth gradients don't band, at the cost of a grainier file. Only
        what changed is stored: a frame after the first holds the rectangle
        that changed, and an unchanged frame lengthens the one before.

        `transparent` leaves the background out, as `save_image`'s does:
        the frame's clears and `background` calls are dropped, and a pixel
        under half alpha is transparent. A GIF pixel is either transparent
        or opaque, so an antialiased edge comes out hard, though in its own
        colour, with no fringe. Each frame replaces the last rather than
        drawing over it, so nothing earlier shows through its holes. With
        the autoclear off, it starts from nothing rather than the picture on
        screen, which has the background in it.

        Each recorded frame is drawn again as it is presented, so recording
        a heavy scene slows it down. The frames are encoded and written on a
        thread of their own. The program waits for it when frames come
        faster than it can encode them, and when the recording finishes,
        while it writes the last few.

        So a failure to write while recording, such as a full disk or a
        folder deleted while it runs, can't raise here. It
        ends the recording and removes its `.partial` file instead, and
        `is_recording` reads false. The next `start_recording`,
        `stop_recording`, or `cancel_recording` raises it rather than doing
        its own work, so a `try` around that call reports it. A failure no
        call has reported by the time the run ends is raised as it ends.

        With the autoclear off, the recording keeps what earlier frames
        left, as the screen does: every frame is replayed into it, captured
        or not, so ink drawn between two captured frames is kept, at the
        cost of a CPU replay of every frame while it records. It starts from
        the picture already on screen: its first frame is the window's own,
        sampled to the recording's size, so that one frame, unlike the rest,
        depends on the window and the backend. Whatever
        starts the screen's picture over starts the recording's over too:
        resizing the window, and on the GPU changing the antialiasing.

        Recording on an offscreen canvas, a path without the `.gif` ending,
        or giving both `seconds` and `frames` stops the program. Each of
        `seconds`, `frames`, `fps`, and `pixel_scale` must be more than 0,
        and `fps` must be at most 50. A failure to open the file raises.

        With no path, it is saved as `recording-0001.gif`,
        `recording-0002.gif`, and so on, numbered as `save_image`'s files
        are.

        A relative `path` is resolved against the directory of the calling
        source file, as `save_image`'s is.
        """
        self._start_recording(
            _caller_relative(path.or_else("recording.gif")),
            not path,
            call_location(),
            None,
            seconds,
            frames,
            Float64(fps),
            Float64(pixel_scale),
            dither,
            transparent,
        )

    @always_inline
    def start_recording(
        mut self,
        region: Rectangle,
        path: Optional[String] = None,
        *,
        seconds: OptionalNumber = None,
        frames: Optional[Int] = None,
        fps: Number = 30.0,
        pixel_scale: Number = 1.0,
        dither: Bool = False,
        transparent: Bool = False,
    ) raises:
        """Record what the frames from this one on draw inside `region` as
        an animated GIF at `path`, `region.width * pixel_scale` by
        `region.height * pixel_scale` pixels.

        Everything the whole-screen `start_recording` says applies, with
        the region in place of the screen. Each frame is what
        `save_image(region)` would save. The region is the one given here
        for the whole recording: it doesn't follow anything that moves.
        Fewer pixels make a recording cheaper, so a small region slows a
        heavy scene down less than the whole screen does.

        `region` is in screen space, as `snapshot`'s is, so it is always
        upright. A turned region, or a size that rounds to fewer than one
        pixel on either side, stops the program. Outside the screen the
        recording is transparent, or black unless `transparent` is set.
        """
        self._start_recording(
            _caller_relative(path.or_else("recording.gif")),
            not path,
            call_location(),
            region,
            seconds,
            frames,
            Float64(fps),
            Float64(pixel_scale),
            dither,
            transparent,
        )

    def _check_recording(
        self,
        path: String,
        region: Optional[Rectangle],
        seconds: OptionalNumber,
        frames: Optional[Int],
        fps: Float64,
        scale: Float64,
        at: SourceLocation,
    ):
        comptime subject = "Canvas.start_recording"
        if self._offscreen():
            _stop(
                subject,
                "needs the frame canvas: an offscreen canvas has no frames",
                at,
            )
        _check_extension(subject, path, ".gif", at)
        if seconds and frames:
            _stop(
                subject,
                String(
                    "give either seconds or frames, got seconds=",
                    seconds.value(),
                    ", frames=",
                    frames.value(),
                ),
                at,
            )
        if seconds and not seconds.value() > 0:
            _stop(
                subject,
                String("seconds must be more than 0, got ", seconds.value()),
                at,
            )
        if frames and frames.value() <= 0:
            _stop(
                subject,
                String("frames must be more than 0, got ", frames.value()),
                at,
            )
        if not (fps > 0 and fps <= 50):
            _stop(
                subject,
                String("fps must be more than 0 and at most 50, got ", fps),
                at,
            )
        if region:
            _check_region(subject, region.value(), scale, at)
        else:
            _check_pixel_scale(subject, scale, at)

    def _start_recording(
        mut self,
        path: String,
        numbered: Bool,
        at: SourceLocation,
        region: Optional[Rectangle],
        seconds: OptionalNumber,
        frames: Optional[Int],
        fps: Float64,
        scale: Float64,
        dither: Bool,
        transparent: Bool,
    ) raises:
        """`start_recording`, to a path already resolved, of `region`, or of
        the whole screen when it is `None`. The library checks the arguments
        and stops the program over a mistake in them, naming `at`: the
        checks' messages would otherwise be compiled into the program. Only
        then does it number the path, when `numbered`."""
        var request = _RecordingRequest(
            path,
            numbered,
            at,
            region,
            seconds,
            frames,
            fps,
            scale,
            dither,
            transparent,
        )
        var error = Slot(String())
        var ok = entry[_CanvasPath, "create_canvas_start_recording"]()(
            address(self), address(request), error.address()
        )
        _ = request^  # passed by address only: kept alive past the call
        check(ok, error^)

    def _start_recording_here(
        mut self,
        path: String,
        region: Optional[Rectangle],
        seconds: OptionalNumber,
        frames: Optional[Int],
        fps: Float64,
        scale: Float64,
        dither: Bool,
        transparent: Bool,
    ) raises:
        """`_start_recording`, in the library."""
        var capture = _capture_area(region.or_else(self.bounds()), scale)
        var max_slots = Optional[Int]()
        if seconds:
            max_slots = Int(ceil(seconds.value() * fps - 1e-9))
        self._state._backend[].captures.start_recording(
            _Recording(
                GifWriter(path, capture.width, capture.height),
                capture.scale,
                capture.to_target,
                Bool(region),
                fps,
                dither,
                transparent,
                max_slots,
                frames,
            )
        )

    def stop_recording(mut self) raises:
        """Finish the recording in progress now and save it: the file is
        complete when this returns, and the frame it is called in is not in
        it. `cancel_recording` ends one without saving. Nothing happens when
        nothing is being recorded.

        A failure to finish the file raises here and removes it. So does a
        failure that ended the last recording while it ran (see
        `start_recording`), which is raised instead of stopping anything.
        So calling this once `is_recording` turns false by itself, at the
        recording's limit, tells whether the file was saved."""
        self._recording_call["create_canvas_stop_recording"]()

    def cancel_recording(mut self) raises:
        """End the recording in progress without saving it: no file appears
        at its path, and a file already there is left as it was. Nothing
        happens when nothing is being recorded.

        A failure to write the recording while it ran (see
        `start_recording`) is raised here instead. Its unfinished file is
        removed all the same."""
        self._recording_call["create_canvas_cancel_recording"]()

    def _recording_call[name: StaticString](mut self) raises:
        """Stop or cancel the recording, through the library."""
        var error = Slot(String())
        var ok = entry[_CanvasCall, name]()(address(self), error.address())
        check(ok, error^)

    def is_recording(self) -> Bool:
        """Whether a recording started by `start_recording` is in progress:
        false once it has finished, been cancelled, or failed to write."""
        return Bool(self._state._backend[].captures.recording)

    def rectangle(
        mut self,
        position: Point,
        width: Number,
        height: Number,
        *,
        anchor: Anchor = Anchor.CENTER,
        corner_radius: OptionalNumber = None,
        rotation: OptionalNumber = 0.0,
    ):
        """Draw the `width` by `height` rectangle with its `anchor` point,
        its centre by default, at `position`, its corners rounded by
        `corner_radius`, or by the style's when not given (clamped to half
        the shorter side), and turned about `position` by `rotation` radians
        counter-clockwise, as `Rectangle` describes it. A width, height, or
        corner radius below 0 draws as 0."""
        self.draw(
            Rectangle(
                position,
                width,
                height,
                anchor=anchor,
                corner_radius=corner_radius.or_else(self._style.corner_radius),
                rotation=rotation,
            )
        )

    def circle(mut self, position: Point, radius: Number):
        """Draw the circle centred on `position` with radius `radius`: a
        `Circle`. Its stroke is inset, inside the radius, unless the style's
        `stroke_alignment` says otherwise. A radius below 0 draws as 0."""
        self.draw(Circle(position, radius))

    def ellipse(
        mut self,
        position: Point,
        width: Number,
        height: Number,
        *,
        rotation: OptionalNumber = 0.0,
    ):
        """Draw the ellipse centred on `position`, `width` wide and `height`
        high: an `Ellipse`, filling the rectangle `rectangle(position, width,
        height)` would draw, and turned with it about its centre by
        `rotation` radians counter-clockwise. A width or height below 0 draws
        as 0.

        The stroke is inset, as a circle's is, and as thick all round: the
        fill stops where it starts, and a translucent ellipse composites
        once. It is drawn as a polygon, flattened as finely as a circle of
        its larger radius, so filled it costs what a circle does and
        stroked what a stroked `polygon` of its outline does, about three
        times a circle's. A blurred drop shadow or an inset one costs what a
        `bezier`'s blurred shadow does. With `width == height` it covers what
        `circle(position, width / 2)` does, to within its flattening.
        """
        self.draw(Ellipse(position, width, height, rotation=rotation))

    def capsule(mut self, start: Point, end: Point, radius: Number):
        """Draw the capsule round the segment from `start` to `end`: every
        point within `radius` of it, a `Capsule`, its ends half discs.

        The stroke is inset, as a circle's is: the fill stops where it
        starts, and a translucent capsule composites once. Unlike a
        round-capped `line`, it has a fill and a stroke of its own. It is
        drawn as a polygon, each end flattened as finely as a circle of
        `radius`, so filled it costs what a circle does and stroked what a
        stroked `polygon` of its outline does. A blurred drop shadow or an
        inset one costs what a `bezier`'s blurred shadow does. A radius
        of 0 or less draws nothing.
        """
        self.draw(Capsule(start, end, radius))

    def sector(
        mut self,
        position: Point,
        radius: Number,
        start_angle: Number,
        sweep_angle: Number,
        *,
        corner_radius: OptionalNumber = None,
    ):
        """Draw the pie slice of the circle around `position` with `radius`,
        from `start_angle` round by `sweep_angle`: a `Sector`, its tip at
        `position`.

        Angles are radians, counter-clockwise from the +x axis (y is up); a
        negative sweep runs clockwise, and a full turn or more is the whole
        disc. The stroke is inset, as a circle's is: the fill stops where it
        starts, and a translucent sector composites once. A blurred drop
        shadow or an inset one costs what a `bezier`'s blurred shadow does.
        A radius or corner radius below 0 draws as 0. A zero radius or
        sweep draws nothing.

        `corner_radius`, or the style's when not given, rounds the tip and
        both ends of the arc, as `Sector` describes. A rounded sector is
        drawn as a polygon, so it costs what a stroked `polygon` of its
        flattened outline does.
        """
        self.draw(
            Sector(
                position,
                radius,
                start_angle,
                sweep_angle,
                corner_radius=corner_radius.or_else(self._style.corner_radius),
            )
        )

    def polygon(
        mut self, *vertices: Point, corner_radius: OptionalNumber = None
    ):
        """Draw the polygon through `vertices`, closed back to the first.

        Filled by the nonzero rule, so a self-crossing polygon fills every
        area its edges wind round, whichever way they run. The stroke is
        inset along the outside, as a sector's is, and centred on an edge
        running through the inside (a pentagram's inner pentagon), so every
        edge is stroked as thick; a translucent polygon composites once. A
        blurred drop shadow or an inset one costs what a `bezier`'s blurred
        shadow does. Fewer than three vertices draw nothing.

        `corner_radius`, or the style's when not given, rounds every corner,
        as `Polygon` describes. A radius below 0 leaves the corners sharp.
        Each rounded corner adds vertices, and so cost. A `Polygon` value is drawn
        with `draw`.
        """
        var points = List[Point](capacity=len(vertices))
        for v in vertices:
            points.append(v)
        self.polygon(points^, corner_radius=corner_radius)

    def polygon(
        mut self,
        var vertices: List[Point],
        *,
        corner_radius: OptionalNumber = None,
    ):
        """Draw the polygon through `vertices`, a list built at run time:
        otherwise as the variadic `polygon`, and like `spline`'s `points`."""
        self.draw(
            Polygon(
                vertices^,
                corner_radius=corner_radius.or_else(self._style.corner_radius),
            )
        )

    def line(mut self, start: Point, end: Point):
        """Stroke the line from `start` to `end` in the stroke colour and
        thickness, its ends finished as `stroke_cap` says. A line has no
        interior, so `fill` never applies; a line of no length is a dot under
        `StrokeCap.ROUND` or `SQUARE` and nothing under `FLAT`."""
        self.draw(Line(start, end))

    def point(mut self, position: Point):
        """Draw a dot at `position` in the stroke colour, as wide as the
        stroke is thick: round, or square under `StrokeCap.SQUARE`. A point
        is never dashed, and draws nothing while the stroke is off."""
        var cap = self._style.stroke_cap
        var dash = self._style.stroke_dash
        if cap != StrokeCap.SQUARE:
            self._style.stroke_cap = StrokeCap.ROUND
        self._style.stroke_dash = StrokeDash.SOLID
        self.draw(Line(position, position))
        self._style.stroke_cap = cap
        self._style.stroke_dash = dash

    def bezier(
        mut self,
        start: Point,
        control1: Point,
        control2: Point,
        end: Point,
    ):
        """Stroke the cubic Bézier from `start` to `end`, shaped by the two
        controls, in the stroke colour and thickness.

        A curve, like a line, has no interior: `fill` never applies, and with
        the stroke off nothing is drawn. The curve is flattened at replay,
        in device pixels, so it stays smooth under any camera zoom; its ends
        are finished as `stroke_cap` says, like a line's, unless `end` is
        `start`: then the curve closes on a mitred joint and has none. Joints
        are mitred and caps share the end's edge, so a translucent stroke
        composites once, except at a sharp cusp, where it may overlap slightly.

        A blurred shadow is blurred afresh every frame (it cannot be cached
        like an image's), and on the GPU uploaded as a texture each frame.
        """
        self.draw(Bezier(start, control1, control2, end))

    def spline(
        mut self,
        var points: List[Point],
        *,
        alpha: Number = 0.5,
        closed: Bool = False,
    ):
        """Stroke a smooth curve through every one of `points`, in order, in
        the stroke colour and thickness: a `Spline`, which is Catmull-Rom.

        `alpha` sets how the spacing of the points shapes the curve: 0 can
        loop or cusp where points bunch up, 0.5 (centripetal) never does,
        1 hugs the points more loosely still. With `closed`, the curve runs
        on from the last point back to the first, and that joint is mitred
        like the rest.

        Drawn as one stroke, like `bezier`: no fill, nothing with the stroke
        off, ends as `stroke_cap` says when open, and a translucent stroke
        composites once. A blurred shadow costs what a `bezier`'s does. Fewer
        than two distinct
        points draw nothing.
        """
        self.draw(Spline(points^, alpha, closed))

    def arc(
        mut self,
        position: Point,
        radius: Number,
        start_angle: Number,
        sweep_angle: Number,
    ):
        """Stroke the arc of the circle around `position` with radius `radius`,
        from `start_angle` round by `sweep_angle`, in the stroke colour and
        thickness: an `Arc`.

        Angles are radians, counter-clockwise from the +x axis (y is up); a
        negative sweep runs clockwise, and a full turn or more is the whole
        circle, closed on a mitred joint.

        Drawn as one stroke, like `bezier`: no fill, nothing with the stroke
        off, ends as `stroke_cap` says short of a whole turn, and a translucent
        stroke composites once. A blurred shadow costs what a `bezier`'s does.
        A radius of 0 or less, or a zero sweep, draws nothing.
        """
        self.draw(Arc(position, radius, start_angle, sweep_angle))

    def triangle(
        mut self,
        a: Point,
        b: Point,
        c: Point,
        *,
        corner_radius: OptionalNumber = None,
    ):
        """Draw the triangle through `a`, `b`, and `c`, its corners rounded
        by `corner_radius`, or by the style's when not given, as `Triangle`
        describes it. A radius below 0 leaves the corners sharp."""
        self.draw(
            Triangle(
                a,
                b,
                c,
                corner_radius=corner_radius.or_else(self._style.corner_radius),
            )
        )

    def draw[G: Geometry](mut self, shape: G):
        """Draw `shape`, any shape or curve, in the current style and
        transform: `canvas.draw(Circle((0, 0), 20))` is
        `canvas.circle((0, 0), 20)`. A shape value carries its own
        `corner_radius`, so the style's doesn't round it."""
        draw_geometry(shape, self)

    def draw[D: Drawable](mut self, drawable: D):
        """Draw a `Drawable` of the program's own: its `draw` method
        draws its parts, each in the current style and transform.
        `canvas.draw(player)` is `player.draw(canvas)`."""
        drawable.draw(self)

    def draw[G: Geometry](mut self, shape: G, *, style: Style):
        """Draw `shape` in `style`, applied over the current style for this
        call alone: the parts `style` sets are used, and the rest keep their
        current values. The style is as it was afterwards.

        ```mojo
        # In `update`, with a `highlight: Style` field:
        canvas.draw(Circle((0, 0), 20), style=self.highlight)
        ```

        It reads best with a style you have named. A style written out in
        the call reads better as a `with canvas.style(...)` block around it.
        """
        var saved = self._style
        self._style.apply(style, self._state.color_scheme)
        draw_geometry(shape, self)
        self._style = saved

    def draw[D: Drawable](mut self, drawable: D, *, style: Style):
        """Draw a `Drawable` of the program's own in `style`, applied over the
        current style for this call alone. Its parts are drawn in it, and a
        part drawn with a style of its own applies that over it in turn.

        ```mojo
        # In a `Drawable`'s `draw`, with an `accent: Style` field: the
        # plate in the style around it, the disc in `accent` over that.
        canvas.draw(self.plate)
        canvas.draw(self.disc, style=self.accent)
        ```
        """
        var saved = self._style
        self._style.apply(style, self._state.color_scheme)
        drawable.draw(self)
        self._style = saved
        # The drawable may have changed the colour scheme.
        self._style._resolve_roles(self._state.color_scheme)

    def draw(
        mut self,
        drawing: Drawing,
        position: Point,
        *,
        width: OptionalNumber = None,
        height: OptionalNumber = None,
        style: Optional[Style] = None,
    ):
        """Draw `drawing` centred on `position`, sized to `width` or
        `height`, the other kept in proportion; given both, it is
        stretched to them, and given neither, it is its own size. It is
        scaled as a whole, so it stays sharp, and its strokes thicken with
        it. A size of 0 or less draws nothing, and nor does one for a side
        the drawing has no length along, such as the height of a level line.

        Given a `style`, it is drawn in it, applied over the current style
        for this call alone. Each shape has the fill and stroke the file
        gives it, so what shows is the rest, such as `opacity`, `tint`, and
        the shadow.

        ```mojo
        # In `update`, with a `logo: Drawing` field:
        canvas.draw(self.logo, (0, 0), width=300)
        canvas.draw(self.logo, (0, -200), width=80, style=Style(opacity=0.5))
        ```
        """
        var sx = 1.0
        var sy = 1.0
        if width:
            sx = width.value() / drawing.width()
            sy = sx
        if height:
            sy = height.value() / drawing.height()
            if not width:
                sx = sy
        if not (0.0 < sx < inf[DType.float64]()) or not (
            0.0 < sy < inf[DType.float64]()
        ):
            return
        var saved = self._style
        if style:
            self._style.apply(style.value(), self._state.color_scheme)
        with self.transform():
            self.translate(Vector(position))
            self.scale(sx, sy)
            self.translate(-Vector(drawing.center()))
            drawing.draw(self)
        self._style = saved
        # The drawing may have changed the colour scheme.
        self._style._resolve_roles(self._state.color_scheme)

    # The geometry primitives: the one place a shape becomes a recorded
    # command, in the current style and transform. `draw(shape)` reaches
    # them through `draw_geometry`, and every named method above through
    # its shape.

    def _record(mut self, var c: RenderCommand):
        """Record the region `c`, interning the image its fill paints."""
        self._intern_fill(c)
        self._state._backend[].buffer.record(c^)

    def _intern_fill(mut self, mut c: RenderCommand):
        """Intern the image `c`'s fill paints, if it paints one: the one
        place an image fill gets the backend id the GPU backend keys its
        texture by. Interning on every record keeps the image from being
        dropped while it is only a fill."""
        if c.paint.fill_source:
            ref source = c.paint.fill_source.value()
            if source.isa[_ImageFill]():
                ref fill = source[_ImageFill]
                fill.id = self._intern(fill.image)

    def _intern(mut self, image: Image) -> Int:
        """Intern `image` into the backend, for a command to name by id."""
        try:
            return entry[_InternImage, "create_backend_intern_image"]()(
                address(self._state._backend[]), address(image)
            )
        except:
            return 0  # unreachable: the library is open, it built the backend

    def _rectangle(mut self, r: Rectangle):
        self._check_camera()
        self._record(
            shape_command(r, self._transform, self._style, self._scale)
        )

    def _circle(mut self, c: Circle):
        self._check_camera()
        self._record(
            shape_command(c, self._transform, self._style, self._scale)
        )

    def _ellipse(mut self, e: Ellipse):
        self._check_camera()
        self._record(
            shape_command(
                e,
                self._transform,
                self._style,
                self._scale,
            )
        )

    def _capsule(mut self, c: Capsule):
        self._check_camera()
        self._record(
            shape_command(
                c,
                self._transform,
                self._style,
                self._scale,
            )
        )

    def _triangle(mut self, t: Triangle):
        self._check_camera()
        self._record(
            shape_command(t, self._transform, self._style, self._scale)
        )

    def _sector(mut self, s: Sector):
        self._check_camera()
        self._record(
            shape_command(
                s,
                self._transform,
                self._style,
                self._scale,
            )
        )

    def _polygon(mut self, p: Polygon):
        self._check_camera()
        self._record(
            shape_command(
                p,
                self._transform,
                self._style,
                self._scale,
            )
        )

    def _shape(mut self, p: Shape):
        self._check_camera()
        self._record(
            shape_command(
                p,
                self._transform,
                self._style,
                self._scale,
            )
        )

    def _line(mut self, l: Line):
        self._check_camera()
        # Recorded only when it would render: a stroke-less line is the one
        # shape with nothing left to paint, so the command would be pure
        # overhead.
        if not self._style.stroke_enabled:
            return
        self._state._backend[].buffer.record(
            shape_command(l, self._transform, self._style, self._scale)
        )

    def _curves(mut self, curves: List[Bezier], *, open: Bool):
        self._check_camera()
        # Recorded only when it would render, as `line` is; no curves, no
        # stroke.
        if not self._style.stroke_enabled or len(curves) == 0:
            return
        self._state._backend[].buffer.record(
            curves_command(curves, self._transform, self._style, open=open)
        )

    def image(
        mut self,
        image: Image,
        position: Point,
        width: OptionalNumber = None,
        height: OptionalNumber = None,
        *,
        anchor: Anchor = Anchor.CENTER,
        flip_horizontal: Bool = False,
        flip_vertical: Bool = False,
    ):
        """Draw `image` centred on `position` at its own size, one unit for
        each of its pixels. It follows the transform, and is tinted and
        faded by the style's `tint` and `opacity`.

        Given a `width` or a `height`, it is that size and the other side is
        kept in proportion; given both, it is stretched to them. A width or
        height of 0 or less draws nothing.

        `anchor` names the point of the image that lands on `position`, as a
        `Rectangle`'s does: `Anchor.BOTTOM` stands it on `position`.
        `flip_horizontal` swaps its left and right, so a character drawn
        facing right faces left, and `flip_vertical` its top and bottom. A
        flipped image covers the same place, and its shadow still falls the
        same way.

        ```mojo
        # In `update`, with a `player: Image` field:
        canvas.image(self.player, (0, 0), height=64)
        canvas.image(self.player, (100, 0), height=64, flip_horizontal=True)
        ```
        """
        var image_w = Float64(image.width())
        var image_h = Float64(image.height())
        if not (image_w > 0.0 and image_h > 0.0):
            return
        var w = image_w
        var h = image_h
        if width and height:
            w = width.value()
            h = height.value()
        elif width:
            w = width.value()
            h = image_h * (w / image_w)
        elif height:
            h = height.value()
            w = image_w * (h / image_h)
        if not (w > 0.0 and h > 0.0):
            return
        var center = position + anchor._to_center(w, h)
        # The image is interned *now*, not at replay: the command then carries
        # an id rather than a borrow of the program's pixels, which is what
        # keeps caller-owned memory out of a buffer that outlives the call.
        var id = self._intern(image)
        self._check_camera()
        var placed = self._transform
        var style = self._style
        if flip_horizontal or flip_vertical:
            # Mirrored about its centre, within the current transform.
            var x = -1.0 if flip_horizontal else 1.0
            var y = -1.0 if flip_vertical else 1.0
            placed = placed @ Transform(
                translation=Vector(center.x * (1 - x), center.y * (1 - y)),
                scale_x=x,
                scale_y=y,
            )
            if style.shadow_follows_transform:
                # The offset turns with the program's transform, not with
                # the flip, which only says how the picture is laid on it.
                style.shadow_offset = Vector(
                    style.shadow_offset.x * x, style.shadow_offset.y * y
                )
        self._state._backend[].buffer.record(
            image_command(
                placed,
                style,
                center.x,
                center.y,
                w,
                h,
                id,
                image.width(),
                image.height(),
            )
        )

    def image(
        mut self,
        animator: Animator,
        position: Point,
        width: OptionalNumber = None,
        height: OptionalNumber = None,
        *,
        anchor: Anchor = Anchor.CENTER,
        flip_horizontal: Bool = False,
        flip_vertical: Bool = False,
    ):
        """Draw the animator's current frame, sized, placed, and flipped as
        an image is: a walk drawn facing right walks left with
        `flip_horizontal=True`."""
        self.image(
            animator.animation().frame(animator.frame_index()),
            position,
            width,
            height,
            anchor=anchor,
            flip_horizontal=flip_horizontal,
            flip_vertical=flip_vertical,
        )

    def text_color(mut self, color: Color):
        """Paint glyphs in `color`. Separate from `fill`, so a shape colour and
        a label colour do not have to be set in turn; a fully transparent one
        skips the text entirely. The colour scheme's `ColorRole.ON_SURFACE`
        unless set."""
        self._style.set_text_color(color, self._state.color_scheme)

    def text_color(mut self, role: ColorRole):
        """Paint glyphs in the colour scheme's colour for `role`, such as
        `ColorRole.ON_SURFACE`. The colour follows the canvas's scheme, as
        `fill(role)`'s does."""
        self._style.set_text_color(role, self._state.color_scheme)

    def font_size(mut self, size: Number):
        """Text height in world units, scaled by autoscale like a coordinate.
        Glyphs are rasterised at whole pixel sizes, so a fractional size rounds
        once scaled."""
        self._style.font_size = Float64(size)

    def font_weight(mut self, weight: FontWeight):
        """Stroke weight of the face, a `FontWeight`. The packaged Noto
        faces are variable, so this interpolates rather than swapping files."""
        self._style.font_weight = weight

    def enable_italic(mut self):
        """Draw text in the face's italic: the font's `italic_path` file where
        it has one (the packaged Noto Sans does), otherwise its own italic
        axis, otherwise its upright glyphs slanted."""
        self._style.italic = True

    def disable_italic(mut self):
        """Draw text upright again, as it is by default."""
        self._style.italic = False

    def italic(mut self, enabled: Bool):
        """Draw text in the face's italic or upright as `enabled` says, for a
        condition such as `canvas.italic(is_quote)`. For a fixed choice,
        `enable_italic()` and `disable_italic()` read better."""
        self._style.italic = enabled

    def line_spacing(mut self, spacing: Number):
        """Set how far apart the lines of the next text are, as a multiple of
        the font's own line height: 1, the default, is the font's spacing,
        and 1.5 puts half a line of extra space between each pair. 0 draws
        every line over the first, as does a number below it."""
        self._style.line_spacing = Float64(spacing)

    def tint(mut self, color: Color):
        """Multiply whatever is rendered next by `color`, channel by channel.

        Reaches fill, gradient, stroke, text, image, and shadow alike, never
        `background`. `Color.WHITE` (the default) leaves it untouched; a
        colour recolours and darkens, and its alpha fades like `opacity`,
        which it stacks with. Tints a whole look at once, where `fill`,
        `stroke`, and `text_color` each set one part:

        ```mojo
        with canvas.style(tint=Color(255, 90, 90)):
            self.player.draw(canvas)
        ```

        Resolved at record time, like every other style setting."""
        self._style.set_tint(color, self._state.color_scheme)

    def tint(mut self, role: ColorRole):
        """Multiply whatever is rendered next by the colour scheme's colour
        for `role`, as `tint(color)` does. The colour follows the canvas's
        scheme, as `fill(role)`'s does."""
        self._style.set_tint(role, self._state.color_scheme)

    def opacity(mut self, value: Number):
        """Fade whatever is rendered next: fill, gradient, stroke, text,
        image, and shadow alike, never `background`. `1.0` (the default)
        leaves it untouched; `0.0`, or NaN, renders nothing visible. Each shape
        composites once, so a translucent one is evenly translucent, stroke
        and fill included. Resolved at record time, like every other style
        setting: it cannot reach back and fade what was already rendered."""
        self._style.opacity = Float64(value)

    def blend_mode(mut self, mode: BlendMode):
        """Combine whatever is rendered next with what is already there by
        `mode` (`BlendMode.ADD` for glows, `MULTIPLY` for shadows), instead
        of painting over it. `BlendMode.NORMAL` (the default) paints over.

        Applies to shapes, text, and images, never to `background`.
        """
        self._style.blend_mode = mode

    def shadow(
        mut self,
        color: OptionalColor = None,
        *,
        offset: Optional[Vector] = None,
        blur: OptionalNumber = None,
        spread: OptionalNumber = None,
        inset: Optional[Bool] = None,
        follows_transform: Optional[Bool] = None,
    ):
        """Cast a shadow behind what is rendered next, switching shadows on.
        Parts left unset keep their current values, so `shadow(blur=12)`
        changes only the blur, and `shadow()` with none switches the shadow
        on as it was; `enable_shadow()` says that more plainly. Shadows are
        off by default, and start at a translucent black, an offset of
        `(4, -4)` (down and right, since y is up), a blur of 8, and no
        spread. `color` is a `Color` or a `ColorRole`, whose colour follows
        the canvas's colour scheme, as `fill(role)`'s does.

        Works like CSS `drop-shadow`: the shadow is the shape's whole
        silhouette, fill and stroke together, cast once, so a translucent
        fill shows its own shadow through it. Lines cast their stroke, text
        its glyphs, and images their alpha. `blur` is the CSS blur radius,
        twice the Gaussian's standard deviation; `spread` grows the
        silhouette before blurring. Both are world units, scaled like a
        coordinate.

        `inset=True` paints the shadow inside the shape instead, over its
        fill and within its stroke, as if the shape were a hole cut in a
        surface: the band shows on the side the offset points away from.
        A line's or a curve's inside is its stroke, and `spread` thins it;
        text's is its letters and an image's its opaque pixels, which
        `spread` leaves as they are.

        The offset is fixed to the screen by default, as a light overhead
        would cast it: a rotated shape's shadow still falls the same way.
        Camera zoom and autoscale still scale it, so it stays in proportion.
        `follows_transform=True` applies the offset in the shape's own frame,
        before the transform, so it turns and shears with the shape, as a CSS
        shadow does under a CSS transform. The shadow combines with what is
        beneath it by the style's `blend_mode`, like the shape itself.

        ```mojo
        canvas.shadow(Color(0, 0, 0, 96), offset=Vector(6, -6), blur=12)
        canvas.rectangle((0, 0), 120, 80)
        ```
        """
        if color:
            self._style.set_shadow_color(color, self._state.color_scheme)
        if offset:
            self._style.shadow_offset = offset.value()
        if blur:
            self._style.shadow_blur = blur.value()
        if spread:
            self._style.shadow_spread = spread.value()
        if inset:
            self._style.shadow_inset = inset.value()
        if follows_transform:
            self._style.shadow_follows_transform = follows_transform.value()
        self._style.shadow_enabled = True

    def enable_shadow(mut self):
        """Switch shadows back on, with the colour, offset, blur, spread, and
        the rest they had. `shadow(...)` switches them on too. Off by
        default."""
        self._style.shadow_enabled = True

    def disable_shadow(mut self):
        """Switch shadows off. Their parts are kept, so `enable_shadow()`
        brings the same shadow back."""
        self._style.shadow_enabled = False

    def shadow_enabled(mut self, enabled: Bool):
        """Switch shadows on or off as `enabled` says, for a condition. For a
        fixed choice, `enable_shadow()` and `disable_shadow()` read better."""
        self._style.shadow_enabled = enabled

    def text_alignment(mut self, align: TextAlign):
        """Anchor the next text at one of the nine points of its box, or at
        its baseline.

        One argument covers both axes: `TextAlign.CENTER` (the default) centres
        the text on the position, like every other shape, and
        `TextAlign.TOP_LEFT` hangs it below and to the right of it. The one-word constants name an edge's
        midpoint: `TextAlign.TOP` is top-centre. These are edges of the text box,
        which leaves room for an accent above and a tail below. `TextAlign.BASELINE`,
        `BASELINE_LEFT`, and `BASELINE_RIGHT` put the line the first line's
        letters stand on at the position instead, so pieces of text in
        different sizes or fonts line up as one.
        """
        self._style.text_alignment = align

    def antialiasing(self) -> Antialiasing:
        """How smooth shape edges are: `run`'s `antialiasing` unless set."""
        return self._state._backend[].antialiasing

    def set_antialiasing(mut self, level: Antialiasing):
        """Smooth shape edges at `level`: `OFF` for hard pixels.

        A frame-wide setting: both backends rasterise the frame when it is
        presented, so the level covers every shape in this frame, including
        those drawn before the call, and lasts until changed. `run`'s
        `antialiasing` argument is the starting level; set it here, in
        `__init__` or any frame, to change it. See `Antialiasing`.
        """
        self._state._backend[].antialiasing = level
        # A read cached under the old level is stale now.
        self._state._backend[].buffer.recorded += 1

    def is_autoclear_enabled(self) -> Bool:
        """Whether frames open with the clear to the colour scheme's
        background. On unless set."""
        return self._state.autoclear

    def set_autoclear_enabled(mut self, enabled: Bool):
        """Switch the clear each frame opens with off or back on.

        On by default, clearing to the colour scheme's background, so a
        program that never calls `background()` is drawn on it. Off lets ink
        accumulate across frames, on either backend.

        A frame-wide setting: it applies to this whole frame, wherever in it
        it is called (off takes this frame's opening clear back out, on puts
        it back), and lasts until changed, so set it once in `__init__`. An
        opaque `background()` already drawn this frame stays either way.

        No effect on an offscreen canvas, which has no frames to open and
        starts transparent; it is only read back. For a fixed choice,
        `enable_autoclear()` and `disable_autoclear()` read better.
        """
        self._state.autoclear = enabled
        if self._offscreen():
            return
        self._state._backend[].buffer.set_autoclear(
            enabled, clear_command(self._state.color_scheme.background)
        )

    def enable_autoclear(mut self):
        """Open every frame cleared to the colour scheme's background again,
        as by default. A frame-wide setting, like `set_autoclear_enabled`."""
        self.set_autoclear_enabled(True)

    def disable_autoclear(mut self):
        """Stop clearing each frame, so what was drawn stays and new ink
        accumulates over it. A frame-wide setting that lasts until changed,
        so call it once in `__init__`; see `set_autoclear_enabled`."""
        self.set_autoclear_enabled(False)

    def color_scheme(self) -> ColorScheme:
        """The colour scheme a style's colour roles are taken from, and the
        frame is cleared to. `ColorScheme.light()` unless set, here or with
        `run`'s `color_scheme`."""
        return self._state.color_scheme

    def set_color_scheme(mut self, scheme: ColorScheme):
        """Take a style's colour roles, such as `ColorRole.PRIMARY`, from
        `scheme` from now on, clear each frame to its background, and draw a
        `UI` and a widget in it unless they are given colours of their own.

        The style a canvas starts with takes its colours by role: the
        stroke and the text are `ColorRole.ON_SURFACE`, and the fill, off
        until switched on, `ColorRole.PRIMARY`. So a program that sets no
        colours of its own is drawn in the scheme, and this one call turns
        all of it light or dark:

        ```mojo
        # In `__init__`:
        canvas.set_color_scheme(ColorScheme.light())

        # In `update`:
        canvas.enable_fill()
        canvas.circle((0, 0), 40)  # the light scheme's primary, outlined
        ```

        A colour set by role, in the style or in the style every frame
        starts from, takes the new scheme's colour, so the order of this
        call and the style calls in `__init__` doesn't matter. The frame's
        opening clear takes the new background too, unless a `background()`
        has replaced it. What was drawn before this call keeps its colours.
        It lasts until changed, so set it once in `__init__`.
        """
        # The opening clear holds the old scheme's background, so a scheme
        # with the same background leaves it, and the frame, as they are:
        # setting the scheme every frame draws nothing.
        var recolor = scheme.background != self._state.color_scheme.background
        self._state.color_scheme = scheme
        self._style._resolve_roles(scheme)
        if recolor and self._state.autoclear and not self._offscreen():
            self._state._backend[].buffer.recolor_autoclear(
                clear_command(scheme.background)
            )

    def font(mut self, font: Font):
        """Draw the next text in `font`, a face from `Font.load`.

        Part of the style, like `fill`: set in `__init__`, it holds for
        every frame; set in `update`, for the rest of the frame, or for a
        `with canvas.style(font=...)` block. Each `text` call keeps the
        face it was drawn with.
        """
        self._style.font = font

    def text_width[
        T: Writable
    ](self, text: T, *, width: OptionalNumber = None) -> Float64:
        """How wide `text(text, ...)` would render under the current font, size,
        and weight, in the units the next render call is positioned in: the
        width of its widest line. Given a `width`, the text is wrapped at it
        first, as `text(text, ..., width=width)` wraps it, so the result is
        at most `width` unless a single glyph is wider.

        Exact for any prefix of a line too, since glyphs sit advance to
        advance with no kerning, so a caret after a line's first few
        characters goes at the line's left edge plus the width of those
        characters. With the default `TextAlign.CENTER`, that left edge is
        `position.x - text_width(line) / 2`.
        """
        return self._measure(String(text), wrap_width(width), _TEXT_WIDTH)

    def text_height[
        T: Writable
    ](self, text: T, *, width: OptionalNumber = None) -> Float64:
        """How tall `text(text, ...)` would render under the current font and
        size, in the units the next render call is positioned in: from the
        font's ascent above the first line to its descent below the last, the
        box `text_alignment` anchors. Each line break adds
        `text_line_height()`. Given a `width`, the text is wrapped at it first, and every
        line it wraps onto is counted.
        """
        return self._measure(String(text), wrap_width(width), _TEXT_HEIGHT)

    def text_ascent(self) -> Float64:
        """How far the current font, at the current size, reaches above the
        baseline, in the units the next render call is positioned in: from
        the line the letters stand on to the top of the text's box. It is the
        font's own measure, room for an accented capital included, so it is
        the same whatever the text says."""
        return self._measure(String(), NO_WRAP, _TEXT_ASCENT)

    def text_descent(self) -> Float64:
        """How far the current font, at the current size, reaches below the
        baseline, as `text_ascent` measures above it: the room for the tail
        of a "g" or a "y". It is 0 or more. One line's `text_height` is the
        ascent and the descent together."""
        return self._measure(String(), NO_WRAP, _TEXT_DESCENT)

    def text_line_height(self) -> Float64:
        """How far apart the baselines of two lines of text are in the
        current style, in the units the next render call is positioned in:
        the font's own line height times `line_spacing`. Use it to place a
        line of your own under text drawn with another call."""
        return self._measure(String(), NO_WRAP, _TEXT_LINE_HEIGHT)

    def _measure(self, text: String, wrap: Float64, part: Int) -> Float64:
        """One measurement of `text` wrapped at `wrap`, the one `part` names
        (`_TEXT_WIDTH` and the constants after it), through the library,
        whose text renderer lays it out.

        It fails only where the font engine or the packaged fonts can't be
        opened, which no program can put right, so it ends the program
        rather than have every `draw` that measures text raise."""
        var result = Slot(0.0)
        var error = Slot(String())
        try:
            var ok = entry[_Measure, "create_canvas_measure"]()(
                address(self),
                address(text),
                wrap,
                part,
                result.address(),
                error.address(),
            )
            check(ok, error^)
        except e:
            abort(String("create: cannot measure text (", e, ")"))
        return result^.take()

    def _measure_here(
        self, text: String, wrap: Float64, part: Int
    ) raises -> Float64:
        """`_measure`, in the library."""
        var scale = pixel_scale(self._current_transform(), self._scale)
        var wrap_pixels = wrap * scale if wrap != NO_WRAP else NO_WRAP
        var style = self._style._text_style()
        ref renderer = self._state._backend[].resources.text[]
        var pixels: Int
        if part == _TEXT_WIDTH:
            pixels = renderer.width(text, style, scale, wrap_pixels)
        elif part == _TEXT_HEIGHT:
            pixels = renderer.height(text, style, scale, wrap_pixels)
        else:
            var (ascent, descent, line_height) = renderer.metrics(style, scale)
            if part == _TEXT_ASCENT:
                pixels = ascent
            elif part == _TEXT_DESCENT:
                pixels = -descent
            else:
                pixels = line_height
        return Float64(pixels) / scale

    def text[
        T: Writable
    ](mut self, text: T, position: Point, *, width: OptionalNumber = None):
        """Draw `text` at `position` in the current text style, anchored by
        `text_alignment`. `text` is a string, or anything else that can be
        printed, such as a number, which is drawn as `print` writes it.

        A newline starts a new line, `text_line_height()` below; each line
        is aligned on its own, and the alignment's top and bottom are those
        of the whole block (see `text_height`).

        Given a `width`, the text is wrapped onto as many lines as keep each
        at most `width` units wide. A line breaks at its last space that
        fits, the spaces dropped; a word wider than `width` alone breaks
        between its letters. Newlines still break, and each line is aligned
        on its own, so `text_alignment` both anchors the block and aligns its
        lines: `TextAlign.TOP_LEFT` sets ragged right text hanging from
        `position`. Measure the block with `text_width(text, width=...)` and
        `text_height(text, width=...)`.

        ```mojo
        # In `update`, with `score: Int` and `story: String` fields:
        canvas.text(self.score, (0, 100))
        canvas.text(self.story, (0, 0), width=300)
        ```
        """
        self._text(String(text), position, wrap_width(width))

    def _text(mut self, var text: String, position: Point, wrap: Float64):
        if self._style.text_color.alpha == 0:
            return
        self._check_camera()
        # Deferred whole. Nothing about the layout is decided here: the
        # advances, the line breaks, the alignment, and the baseline all come
        # out of the font, which the backend owns, so they are resolved at
        # replay.
        self._state._backend[].buffer.record(
            text_command(
                self._transform,
                self._style,
                position.x,
                position.y,
                text^,
                wrap,
            )
        )


def _check_extension(
    subject: StaticString,
    path: String,
    extension: StaticString,
    at: SourceLocation,
):
    """Stop the program unless `path` ends in `extension`, in any case,
    naming `at`: in the library."""
    if not path.lower().endswith(extension):
        _stop(subject, String("path must end in ", extension, ": ", path), at)


def _check_pixel_scale(
    subject: StaticString, scale: Float64, at: SourceLocation
):
    if not scale > 0:
        _stop(
            subject, String("pixel_scale must be more than 0, got ", scale), at
        )


def _check_region(
    subject: StaticString,
    region: Rectangle,
    pixel_scale: Float64,
    at: SourceLocation,
):
    """Stop the program unless `subject` can capture `region` at
    `pixel_scale`, naming `at`: in the library. The scale is checked
    first, since the region's size is measured with it."""
    _check_pixel_scale(subject, pixel_scale, at)
    if region.rotation != 0.0:
        _stop(subject, String("region must be upright, got ", region), at)
    if not (
        region.width * pixel_scale + 0.5 >= 1
        and region.height * pixel_scale + 0.5 >= 1
    ):
        _stop(
            subject,
            String(
                "region must cover at least one pixel, got region=",
                region,
                ", pixel_scale=",
                pixel_scale,
            ),
            at,
        )


@fieldwise_init
struct _CaptureArea(ImplicitlyCopyable):
    """Where a capture of a region of the screen puts its pixels."""

    var width: Int
    var height: Int
    var scale: Float64
    """Pixels per screen unit: the fallback for commands whose transform
    flattens them, as the live frame's autoscale factor is."""
    var to_target: Transform
    """Screen space to the capture's pixels."""


def _capture_area(region: Rectangle, pixel_scale: Float64) -> _CaptureArea:
    """The pixels `save_image` and `start_recording` capture `region` into,
    `pixel_scale` to the unit: the region fitted to its rounded pixel size
    as `Autoscale.FIT` fits the design to a window, and centred on it.

    For the whole screen the region is the design size, not the window's:
    under `EXTEND` that is the extended space, exactly the area drawn into.
    """
    var width = Int(region.width * pixel_scale + 0.5)
    var height = Int(region.height * pixel_scale + 0.5)
    var scale = min(
        Float64(width) / region.width, Float64(height) / region.height
    )
    var to_target = (
        Transform(
            translation=Vector(Float64(width) / 2.0, Float64(height) / 2.0)
        )
        @ Transform(scale_x=scale, scale_y=-scale)
        @ Transform(translation=Vector(-region.position.x, -region.position.y))
    )
    return _CaptureArea(width, height, scale, to_target)
