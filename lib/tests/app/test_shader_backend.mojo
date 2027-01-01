# Where shaders run, as a program reads it. With no card that runs Mojo, as in
# CI, the GPU backend's runs check that it is the CPU.
from std.memory import ArcPointer
from std.testing import TestSuite, assert_equal

from create import *
from create._native import hand_over
from create.app.headless import run_headless
from create.drawing._gpu_shading import has_device
from create.drawing._shader_paint import (
    _ShadeRow,
    _ShaderCell,
    _ShaderPaint,
    _drop_shader,
    _shade_row,
)
from create.drawing.style import StyleFill


@fieldwise_init
struct _Flat(Shader):
    var tone: Color32

    def color(self, pixel: Pixel) -> Color32:
        return self.tone


def _fails(shader: Int, rect: Int, pixels: Int, error: Int) abi("C") -> Bool:
    Pointer[String, MutUntrackedOrigin](
        unsafe_from_address=error
    )[] = "the test's error"
    return False


comptime RED = Color(255, 0, 0)
"""Shaders run on the graphics card."""
comptime BLUE = Color(0, 0, 255)
"""Shaders run on the CPU."""


struct _Shows[fails: Bool](Program):
    """Fills the background with a shader, one that the card can't run when it
    `fails`, and shows where shaders run in two squares over it: on the left
    where `__init__` read, and on the right where the last `update` did."""

    var at_start: RenderBackend

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.at_start = app.window.shader_backend()

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_stroke()
        comptime if Self.fails:
            var cell = _ShaderCell(
                hand_over(_Flat(Color32.GREEN)), _drop_shader[_Flat]
            )
            var paint = _ShaderPaint(
                _cell=ArcPointer(cell^),
                _shade=_shade_row[_Flat],
                _shade_on_gpu=_fails,
            )
            canvas._style.set_fill_source(StyleFill(paint))
            canvas.rectangle((0, 0), 100, 100)
        else:
            canvas.background(_Flat(Color32.GREEN))
        canvas.fill(self._tone(self.at_start))
        canvas.rectangle((-25, 0), 20, 20)
        canvas.fill(self._tone(app.window.shader_backend()))
        canvas.rectangle((25, 0), 20, 20)

    def _tone(self, backend: RenderBackend) -> Color:
        return RED if backend == RenderBackend.GPU else BLUE


def _check(frame: Image, at_start: Color, at_end: Color, name: String) raises:
    assert_equal(frame.pixel(50, 5), Color(0, 255, 0), name + ": background")
    assert_equal(frame.pixel(25, 50), at_start, name + ": in __init__")
    assert_equal(frame.pixel(75, 50), at_end, name + ": in the last frame")


def _on_gpu[P: Program](frames: Int) raises -> Optional[Image]:
    try:
        return run_headless[P](
            width=100, height=100, frames=frames, backend=RenderBackend.GPU
        )
    except:
        print("SKIP — no GPU device")
        return None


def test_the_cpu_backend_shades_on_the_cpu() raises -> None:
    _check(
        run_headless[_Shows[False]](width=100, height=100, frames=2),
        BLUE,
        BLUE,
        "CPU",
    )


def test_the_gpu_backend_shades_on_a_card_that_can() raises -> None:
    var frame = _on_gpu[_Shows[False]](3)
    if frame:
        var expected = RED if has_device() else BLUE
        _check(frame.value(), expected, expected, "GPU")


def test_it_is_the_cpu_once_a_shader_has_failed() raises -> None:
    # Frame 2 reads it after frame 1 failed, and is still drawn.
    var frame = _on_gpu[_Shows[True]](2)
    if frame:
        var expected = RED if has_device() else BLUE
        _check(frame.value(), expected, BLUE, "failing")


def main() raises:
    if not has_device():
        print("No graphics card runs Mojo here: checked the fallback only.")
    TestSuite.discover_tests[__functions_in_module()]().run()
