"""The platform layer: native windows, the event loop, and what each kind of
window shows, over SDL3.

Internal, like `_bytes`: the root preamble does not import it, since no
program opens a window itself; `run` does. `app` is its only consumer, and
`drawing` never imports it (see `_gl.mojo`), so the rendering stack stays
usable with no window at all.

`CPUWindow` presents a CPU-side RGBA8 buffer; `GLWindow` owns a current OpenGL
3.3 Core context and binds no GL itself; `GPUWindow` shows what a graphics device
opened through SDL draws, and calls none of it. Each is a `NativeWindow` over one
shared `_SDLWindow`, so the event pump, clock, and gamepads exist once. Every SDL event is translated into
a typed `Event` before it leaves this package, and nothing SDL-specific
crosses into a signature outside `_sdl.mojo`.
"""

from ._sdl_window import (
    NativeWindow,
    SYSTEM_CURSOR_ARROW,
    SYSTEM_CURSOR_CROSSHAIR,
    SYSTEM_CURSOR_HAND,
    SYSTEM_CURSOR_MOVE,
    SYSTEM_CURSOR_NOT_ALLOWED,
    SYSTEM_CURSOR_PROGRESS,
    SYSTEM_CURSOR_RESIZE_DIAGONAL_FALLING,
    SYSTEM_CURSOR_RESIZE_DIAGONAL_RISING,
    SYSTEM_CURSOR_RESIZE_HORIZONTAL,
    SYSTEM_CURSOR_RESIZE_VERTICAL,
    SYSTEM_CURSOR_TEXT,
    SYSTEM_CURSOR_WAIT,
)
from .cpu_window import CPUWindow
from .gl_window import GLWindow
from .gpu_window import GPUWindow, HeadlessVideo
from .event import (
    Event,
    Quit,
    Resized,
    Exposed,
    FocusLost,
    ClipboardChanged,
    KeyDown,
    KeyUp,
    TextInput,
    MouseMoved,
    MouseButtonDown,
    MouseButtonUp,
    MouseWheel,
    GamepadAdded,
    GamepadRemoved,
    GamepadAxisMoved,
    GamepadButtonDown,
    GamepadButtonUp,
)
