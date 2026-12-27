"""Drawing one program after another with the same `GPURenderer`, for the tests
that share one: opening a graphics device takes far longer than a frame."""

from create.drawing._gpu_renderer import GPURenderer


def forget_program(mut renderer: GPURenderer) raises:
    """Drop the images and the glyphs of the program `renderer` drew last. The
    next program's have ids of their own, counted from the same start, so it
    would be drawn with this one's."""
    var ids = List[Int]()
    for id in renderer.planner.textures:
        ids.append(id)
    renderer.planner._reset_atlas()
    renderer.planner._drop_large_glyphs()
    renderer._draw_planned()
    renderer.forget_images(ids)
