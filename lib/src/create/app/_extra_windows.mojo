"""PROTOTYPE of #311: the windows a program opens besides `run`'s own.

Create owns every window here, process-wide, and a program holds only an
`ExtraWindow`, whose id names one. The loop reaches them without looking into
the program: it measures them before `update`, and presents after it the ones
whose canvas the program asked for.
"""

from std.ffi import _Global
from std.memory import OwnedPointer
from std.os import abort

from create._native import address
from create.color.color_scheme import ColorScheme
from create.drawing._gpu_renderer import GPURenderer
from create.drawing._surface import Surface
from create.drawing._viewport import Viewport
from create.drawing.antialiasing import Antialiasing
from create.drawing.canvas import Canvas, _PersistentCanvasState
from ._platform import CPUWindow, GPUWindow
from .window import Window

comptime MAIN = 0
"""`run`'s own window, as `mouse_window` and `focus_window` name it."""
comptime NO_WINDOW = -1


struct _ExtraWindow(Movable):
    var id: Int
    var sdl_id: Int
    var dials: Window
    """Its settings, as `app.window` holds the main window's."""
    var state: Optional[_PersistentCanvasState]
    """What outlives a frame, except while `canvas` has it."""
    var canvas: Optional[Canvas]
    """This frame's canvas, once the program has asked for it."""
    var renderer: Optional[GPURenderer]
    var gpu: Optional[GPUWindow]
    var cpu: Optional[CPUWindow]
    var view: Viewport
    var pointer_scale: Float64
    var exposed: Bool
    var shown: Int
    """Frames presented."""
    var vsync: Bool

    def __init__(
        out self,
        id: Int,
        title: String,
        width: Int,
        height: Int,
        on_gpu: Bool,
        antialiasing: Antialiasing,
        color_scheme: ColorScheme,
    ) raises:
        self.id = id
        self.dials = Window()
        self.dials.set_title(title)
        self.dials.set_design_size(width, height)
        self.canvas = None
        self.renderer = None
        self.gpu = None
        self.cpu = None
        self.exposed = False
        self.shown = 0
        self.vsync = False
        self.pointer_scale = 1.0
        if on_gpu:
            var win = GPUWindow(title, width, height)
            var renderer = GPURenderer()
            # Never the one to wait: the main window waits for both.
            renderer.show_in(win.handle(), waits=False)
            self.sdl_id = win.id()
            win.settle()
            self.gpu = win^
            self.renderer = renderer^
        else:
            var win = CPUWindow(title, width, height)
            win.set_vsync(False)
            self.sdl_id = win.id()
            win.settle()
            self.cpu = win^
        var state = _PersistentCanvasState()
        state._backend[].antialiasing = antialiasing
        state.color_scheme = color_scheme
        self.view = state._view
        self.state = state^
        self.measure()

    def __deinit__(deinit self):
        # The renderer lets go of its window, so it goes first.
        _ = self.canvas^
        _ = self.state^
        _ = self.renderer^
        _ = self.gpu^
        _ = self.cpu^

    def is_open(self) -> Bool:
        return Bool(self.cpu) or Bool(self.gpu)

    def measure(mut self) raises:
        """Point the viewport at the window's size, as the loops'
        `_update_dimensions` does for the main one."""
        if not self.is_open() or self.canvas:
            return
        var window: Tuple[Int, Int]
        var drawable: Tuple[Int, Int]
        var logical: Tuple[Float64, Float64]
        if self.cpu:
            ref win = self.cpu.value()
            window = win.window_size()
            drawable = win.drawable_size()
            logical = win.logical_size()
        else:
            ref win = self.gpu.value()
            window = win.window_size()
            drawable = win.drawable_size()
            logical = win.logical_size()
        if min(window[0], window[1], drawable[0], drawable[1]) < 1:
            return
        self.dials._measure_display(logical[0], drawable[0])
        var frame = self.dials._frame_size(drawable)
        if self.cpu:
            self.cpu.value().resize(frame[0], frame[1])
        ref state = self.state.value()
        self.dials._set_viewport(state, frame[0], frame[1], logical)
        self.view = state._view
        self.pointer_scale = Float64(frame[0]) / Float64(window[0])

    def frame_canvas(mut self) -> Int:
        """The address of this frame's canvas, built the first time it is asked for. A
        closed window still gives one, whose drawing goes nowhere."""
        if not self.canvas:
            self.state.value().letterbox_color = self.dials.letterbox_color()
            self.canvas = Canvas(_state=self.state.take())
        return address(self.canvas.value())

    def finish(mut self, waits: Bool) raises -> Bool:
        """End the frame: present what was drawn, waiting for the display if
        `waits`. Return whether it was presented."""
        var drawn = Bool(self.canvas)
        if drawn:
            self.canvas.value()._render_letterbox(self.dials.letterbox_color())
            var canvas = self.canvas.take()
            self.state = canvas^._release()
        if self.dials._closing and self.is_open():
            # The renderer first: it lets go of the window.
            self.renderer = None
            self.gpu = None
            self.cpu = None
        if not self.is_open():
            if drawn:
                self.state.value()._backend[]._keep_last_frame()
            return False
        if not drawn and not self.exposed:
            return False
        self.exposed = False
        if self.cpu:
            # Said before every present: on Wayland, SDL's renderers turned out
            # to share the setting, so the last window told decides for all.
            self.cpu.value().set_vsync(waits)
        elif waits != self.vsync:
            self.vsync = waits
            if not self.gpu.value().waits_for_display():
                _ = self.renderer.value().set_vsync(waits)
        ref state = self.state.value()
        if self.cpu:
            ref win = self.cpu.value()
            if drawn:
                var w = win.width()
                var h = win.height()
                state._backend[].present(
                    Surface(win.pixels(), w, h), state._view.scale
                )
            win.present()
        else:
            ref renderer = self.renderer.value()
            if drawn:
                state._backend[].present_gpu(
                    renderer,
                    state._view.pixel_w,
                    state._view.pixel_h,
                    state._view.scale,
                )
            if waits:
                self.gpu.value().wait_for_display()
            if not renderer.present():
                return False
        self.shown += 1
        return True


struct _ExtraWindows(Movable):
    var windows: List[OwnedPointer[_ExtraWindow]]
    """Each on the heap, so a canvas handed out stays where it is when
    another window opens. A closed one stays until the run ends."""
    var next_id: Int
    """Never reused, so a handle never names another run's window."""
    var running: Bool
    var on_gpu: Bool
    var antialiasing: Antialiasing
    var color_scheme: ColorScheme
    var mouse_window: Int
    var focus_window: Int
    var main_closed: Bool

    def __init__(out self):
        self.windows = []
        self.next_id = 1
        self.running = False
        self.on_gpu = False
        self.antialiasing = Antialiasing.MEDIUM
        self.color_scheme = ColorScheme.light()
        self.mouse_window = MAIN
        self.focus_window = MAIN
        self.main_closed = False

    def start(
        mut self,
        on_gpu: Bool,
        antialiasing: Antialiasing,
        color_scheme: ColorScheme,
    ):
        self.windows.clear()
        self.running = True
        self.on_gpu = on_gpu
        self.antialiasing = antialiasing
        self.color_scheme = color_scheme
        self.mouse_window = MAIN
        self.focus_window = MAIN
        self.main_closed = False

    def stop(mut self):
        self.windows.clear()
        self.running = False

    def open(mut self, title: String, width: Int, height: Int) raises -> Int:
        if not self.running:
            raise Error("only a windowed run can open another window")
        var id = self.next_id
        self.next_id += 1
        self.windows.append(
            OwnedPointer(
                _ExtraWindow(
                    id,
                    title,
                    width,
                    height,
                    self.on_gpu,
                    self.antialiasing,
                    self.color_scheme,
                )
            )
        )
        return id

    def index(self, id: Int) -> Int:
        for i in range(len(self.windows)):
            if self.windows[i][].id == id:
                return i
        return -1

    def index_of_source(self, sdl_id: Int) -> Int:
        for i in range(len(self.windows)):
            if self.windows[i][].sdl_id == sdl_id:
                return i
        return -1

    def any_open(self) -> Bool:
        for i in range(len(self.windows)):
            if self.windows[i][].is_open():
                return True
        return False

    def measure(mut self) raises:
        for i in range(len(self.windows)):
            self.windows[i][].measure()

    def keep_styles(mut self):
        """Between `__init__` and frame 1's `update`, as for the main
        canvas."""
        for i in range(len(self.windows)):
            ref window = self.windows[i][]
            if window.canvas:
                window.canvas.value()._keep_style_and_reset_transform()

    def finish(mut self, main_waited: Bool) raises -> Bool:
        """End every window's frame; return whether one of them, or the main
        window, waited for the display. Exactly one has to: none lets the loop
        run away, and two can wait twice a frame."""
        var waited = main_waited
        for i in range(len(self.windows)):
            if self.windows[i][].finish(waits=not waited):
                waited = True
        return waited


def _new_extra_windows() -> _ExtraWindows:
    return _ExtraWindows()


comptime _EXTRA = _Global["create_extra_windows", _new_extra_windows]


def _extra_windows() -> Pointer[_ExtraWindows, MutUntrackedOrigin]:
    try:
        return _EXTRA.get_or_create_ptr()
    except e:
        abort(String("create: cannot allocate the extra windows (", e, ")"))
