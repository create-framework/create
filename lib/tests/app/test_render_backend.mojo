# RenderBackend: how it prints, the graphics drivers that draw on the CPU,
# and what `AUTO` picks, with a window and headless. The windowed runs are a
# program of their own, since SDL reads the video driver once a process:
# `dummy` shows no graphics card's frames, and `offscreen` shows some drivers'
# without a display. macOS has no `offscreen`, and would need a window on the
# screen: there every run uses `dummy`, and which backend a graphics card gives
# `AUTO` isn't tested.

from std.reflection import call_location
from std.subprocess import run as run_command
from std.sys import CompilationTarget
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from _stops import _built
from create import *
from create.drawing._gpu import is_software_renderer


struct ShowsBackend(Program):
    """Fills the frame with red on the GPU, and blue on the CPU."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var on_gpu = app.window.backend() == RenderBackend.GPU
        canvas.background(Color.RED if on_gpu else Color.BLUE)


comptime _GPU_DRIVER = (
    "dummy" if CompilationTarget.is_macos() else "offscreen"
)
"""SDL's driver that shows a graphics card's frames and needs no display, where
the platform has one."""


def _run_under(
    driver: String, arguments: String, environment: String = ""
) raises -> String:
    """Run `_backend_program.mojo` with `arguments` under SDL's `driver`, with
    the variables `environment` sets, and return what it printed, then `EXIT:`
    and its exit status."""
    var test_file = String(call_location().file_name())
    var program = String(
        test_file[byte = 0 : test_file.rfind("/").or_else(-1) + 1],
        "_backend_program.mojo",
    )
    return run_command(
        String(
            "SDL_VIDEODRIVER=",
            driver,
            " ",
            environment,
            " '",
            _built(program),
            "' ",
            arguments,
            " 2>&1; echo EXIT:$?",
        )
    )


def _assert_ran_on_cpu(output: String) raises:
    assert_true(
        "built on RenderBackend.CPU\nframe 3 on RenderBackend.CPU\nEXIT:0"
        in output,
        String("it printed:\n", output),
    )
    assert_equal(output.count("built on"), 1, output)


def test_a_backend_prints_as_its_name() raises -> None:
    assert_equal(String(RenderBackend.AUTO), "RenderBackend.AUTO")
    assert_equal(String(RenderBackend.CPU), "RenderBackend.CPU")
    assert_equal(String(RenderBackend.GPU), "RenderBackend.GPU")
    assert_equal(String(RenderBackend(9)), "RenderBackend(9)")


def test_a_renderer_that_draws_on_the_cpu_is_known_by_name() raises -> None:
    var software: List[String] = [
        "llvmpipe (LLVM 22.1.8, 256 bits)",
        "softpipe",
        "Software Rasterizer",
        "zink Vulkan 1.4(llvmpipe (LLVM 22.1.8, 256 bits) (MESA_LLVMPIPE))",
        "ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device (Subzero)))",
        "D3D12 (Microsoft Basic Render Driver)",
        "Apple Software Renderer",
    ]
    for name in software:
        assert_true(is_software_renderer(name), name)
    var hardware: List[String] = [
        "NVIDIA GeForce RTX 2070/PCIe/SSE2",
        "AMD Radeon RX 6600 (radeonsi, navi23, LLVM 17.0.6, DRM 3.57)",
        "Mesa Intel(R) UHD Graphics 620 (KBL GT2)",
        "D3D12 (NVIDIA GeForce RTX 3060)",
        "Apple M2",
        "V3D 7.1",
    ]
    for name in hardware:
        assert_false(is_software_renderer(name), name)


def test_auto_falls_back_to_the_cpu_where_no_frame_can_be_shown() raises -> (
    None
):
    _assert_ran_on_cpu(_run_under("dummy", "--backend auto"))
    # the default
    _assert_ran_on_cpu(_run_under("dummy", ""))


def test_gpu_raises_where_no_frame_can_be_shown() raises -> None:
    var output = _run_under("dummy", "--gpu")
    assert_false("built on" in output, output)
    assert_false("EXIT:0" in output, output)


comptime _NO_DRIVER = (
    "VK_DRIVER_FILES=/nonexistent VK_ICD_FILENAMES=/nonexistent"
)
"""Hides every Vulkan driver of the machine from the program."""


def test_without_a_vulkan_driver_auto_draws_on_the_cpu() raises -> None:
    comptime if CompilationTarget.is_macos():
        # Metal is part of macOS.
        return
    _assert_ran_on_cpu(_run_under(_GPU_DRIVER, "", _NO_DRIVER))
    var output = _run_under(_GPU_DRIVER, "--gpu", _NO_DRIVER)
    assert_false("built on" in output, output)
    assert_false("EXIT:0" in output, output)
    # The error says what to install, and what draws without it.
    assert_true("no graphics card Create can draw with" in output, output)
    assert_true("mesa-vulkan-drivers" in output, output)
    assert_true("RenderBackend.CPU" in output, output)


def test_auto_picks_the_gpu_only_where_a_graphics_card_draws() raises -> None:
    comptime if CompilationTarget.is_macos():
        # Not a skip, which CI takes for a missing device.
        return
    var gpu = _run_under(_GPU_DRIVER, "--gpu")
    if "built on GPU:" not in gpu:
        print("SKIP — no GPU device:", gpu)
        return
    var auto = _run_under(_GPU_DRIVER, "--backend auto")
    if is_software_renderer(gpu):
        _assert_ran_on_cpu(auto)
    else:
        assert_true("built on GPU:" in auto, auto)
        assert_true("frame 3 on RenderBackend.GPU\nEXIT:0" in auto, auto)


def test_cpu_stays_on_the_cpu() raises -> None:
    _assert_ran_on_cpu(_run_under(_GPU_DRIVER, "--cpu"))


def test_a_program_that_fails_is_not_run_again_on_the_cpu() raises -> None:
    # Whichever backend `AUTO` picks, the program is built once and its error
    # raises.
    var output = _run_under(_GPU_DRIVER, "--frames 1")
    assert_equal(output.count("built"), 1, output)
    assert_true("the program failed" in output, output)
    assert_false("EXIT:0" in output, output)


def test_headless_auto_is_the_cpu() raises -> None:
    var image = run_headless[ShowsBackend](
        RunSettings(width=8, height=8, frames=1)
    )
    assert_equal(image.pixel(4, 4), Color.BLUE)


def test_a_headless_gpu_run_reads_its_backend() raises -> None:
    var image: Image
    try:
        image = run_headless[ShowsBackend](
            width=8, height=8, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    assert_equal(image.pixel(4, 4), Color.RED)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
