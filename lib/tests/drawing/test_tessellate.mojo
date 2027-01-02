"""Geometry assertions for the GPU backend, with no graphics driver involved.

Everything the GPU path decides about *where* a triangle goes is decided in
`_tessellate.mojo`, which is pure arithmetic — so it is asserted here against
plain numbers rather than against a framebuffer. That is the whole reason
tessellation is its own module: a graphics device, a window, and a GPU would
otherwise be prerequisites for testing a coordinate flip.
"""
from create.math import PI
from std.memory import bitcast
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_true,
)

from create.drawing._command import (
    bezier_command,
    circle_command,
    letterbox_command,
    line_command,
    rect_command,
    RenderCommand,
    polygon_command,
    sector_command,
    image_command,
    triangle_command,
)
from create.drawing.style import Style
from create.drawing._shadow import shadow_command
from create.math.vector import Vector
from create.math.transform import Transform
from create.drawing._tessellate import (
    MODE_SHADOW_BOX,
    MODE_SHADOW_EDGES,
    MODE_SOLID,
    MODE_TEXTURE,
    VertexBuffer,
    circle_segments,
    emit_blurred_shadow,
    emit_circle,
    emit_letterbox,
    emit_rect,
    emit_image,
    emit_pieces,
    emit_plain_triangle,
)
from create.drawing.autoscale import Autoscale
from create.color.color import Color
from create.image.image_scaling import ImageScaling
from create.drawing._viewport import Viewport
from create.drawing._curve import bezier_device_points, stroke_quads
from create.drawing._sector import sector_quads
from create.drawing._polygon import polygon_quads
from create.drawing._lower import is_plain_triangle, shape_pieces
from create.geometry.bezier import Bezier
from create.geometry import Polygon
from create.drawing.style import _ResolvedStyle


def _emit(mut vb: VertexBuffer, c: RenderCommand, scale: Float64):
    """A lowered kind as `FramePlanner._one` emits it."""
    if is_plain_triangle(c):
        emit_plain_triangle(vb, c)
    else:
        emit_pieces(vb, c, shape_pieces(c, c.transform, scale))


comptime _FLOATS = 10
"""Mirrors `_tessellate._VERTEX_FLOATS`; spelled out so a change to the vertex
format fails here rather than silently re-slicing these assertions."""
comptime _COLOR = 4
comptime _MODE = 5
comptime _SHAPE = 6
"""Mirror `_tessellate`'s slots of a vertex's colour, mode, and `s0`."""


def _viewport(design: Int, pixels: Int) -> Viewport:
    """A `FIT` viewport of `design` world units across `pixels` pixels."""
    var v = Viewport()
    v.autoscale = Autoscale.FIT
    v.set_design(Float64(design), Float64(design))
    v.set_size(pixels, pixels)
    return v^


def _plain() -> _ResolvedStyle:
    """Fill only — the stroke that `_ResolvedStyle()` enables by default would double
    every vertex count these tests are asserting on."""
    var s = _ResolvedStyle()
    s.fill_color = Color.RED
    s.fill_enabled = True
    s.stroke_enabled = False
    return s^


def _slot(vb: VertexBuffer, i: Int, k: Int) -> Float32:
    """Slot `k` of the vertex at triangle corner `i`: corners count three a
    triangle, as `index_count` does, whichever vertex each one shares."""
    return vb.data[Int(vb.indices[i]) * _FLOATS + k]


def _x(vb: VertexBuffer, i: Int) -> Float64:
    return Float64(_slot(vb, i, 0))


def _y(vb: VertexBuffer, i: Int) -> Float64:
    return Float64(_slot(vb, i, 1))


def test_a_rect_fill_is_two_triangles() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    emit_rect(
        vb,
        rect_command(v.base_matrix(), _plain(), 0.0, 0.0, 10.0, 20.0),
        v.scale,
    )
    assert_equal(vb.index_count(), 6)


def test_a_rect_lands_where_the_viewport_maps_it() raises -> None:
    # 100 world units over 100 pixels is 1:1 with the origin at pixel (50, 50),
    # so a 10x20 rect at the origin spans x 45..55 and y 40..60.
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    emit_rect(
        vb,
        rect_command(v.base_matrix(), _plain(), 0.0, 0.0, 10.0, 20.0),
        v.scale,
    )
    var min_x = _x(vb, 0)
    var max_x = _x(vb, 0)
    var min_y = _y(vb, 0)
    var max_y = _y(vb, 0)
    for i in range(1, vb.index_count()):
        min_x = min(min_x, _x(vb, i))
        max_x = max(max_x, _x(vb, i))
        min_y = min(min_y, _y(vb, i))
        max_y = max(max_y, _y(vb, i))
    assert_equal(min_x, 45.0)
    assert_equal(max_x, 55.0)
    assert_equal(min_y, 40.0)
    assert_equal(max_y, 60.0)


def test_positive_world_y_is_a_smaller_device_y() raises -> None:
    # The y-up convention, asserted on the vertices themselves: the rect above
    # the origin must come out nearer the top of the framebuffer.
    var v = _viewport(100, 100)
    var high = VertexBuffer()
    emit_rect(
        high,
        rect_command(v.base_matrix(), _plain(), 0.0, 20.0, 4.0, 4.0),
        v.scale,
    )
    var low = VertexBuffer()
    emit_rect(
        low,
        rect_command(v.base_matrix(), _plain(), 0.0, -20.0, 4.0, 4.0),
        v.scale,
    )
    assert_true(_y(high, 0) < _y(low, 0))


def test_the_scale_factor_reaches_the_vertices() raises -> None:
    # 100 design units over 200 pixels doubles everything, bars included.
    var vb = VertexBuffer()
    var v = _viewport(100, 200)
    emit_rect(
        vb,
        rect_command(v.base_matrix(), _plain(), 0.0, 0.0, 10.0, 10.0),
        v.scale,
    )
    var min_x = _x(vb, 0)
    var max_x = _x(vb, 0)
    for i in range(1, vb.index_count()):
        min_x = min(min_x, _x(vb, i))
        max_x = max(max_x, _x(vb, i))
    assert_equal(max_x - min_x, 20.0)


def test_an_stroked_rect_emits_a_fill_and_a_four_quad_ring() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var s = _plain()
    s.stroke_enabled = True
    s.stroke_thickness = 2
    emit_rect(
        vb, rect_command(v.base_matrix(), s, 0.0, 0.0, 20.0, 20.0), v.scale
    )
    # One inset fill quad plus four ring quads, six vertices each.
    assert_equal(vb.index_count(), 30)


def test_an_stroke_wider_than_the_rect_leaves_no_fill() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var s = _plain()
    s.stroke_enabled = True
    s.stroke_thickness = 40
    emit_rect(
        vb, rect_command(v.base_matrix(), s, 0.0, 0.0, 10.0, 10.0), v.scale
    )
    assert_equal(vb.index_count(), 6)


def test_an_stroked_rect_fill_is_inset_not_full_size() raises -> None:
    # The fill stops at the stroke's inner edge so a translucent shape is not
    # blended twice where the stroke overlaps it.
    var v = _viewport(100, 100)
    var s = _plain()
    s.stroke_enabled = True
    s.stroke_thickness = 2
    var vb = VertexBuffer()
    emit_rect(
        vb, rect_command(v.base_matrix(), s, 0.0, 0.0, 20.0, 20.0), v.scale
    )
    # The fill quad is emitted first: its corners are inset by the 2px stroke.
    var min_x = _x(vb, 0)
    var max_x = _x(vb, 0)
    for i in range(1, 6):
        min_x = min(min_x, _x(vb, i))
        max_x = max(max_x, _x(vb, i))
    assert_equal(min_x, 42.0)
    assert_equal(max_x, 58.0)


def test_circle_segments_grow_with_the_device_radius() raises -> None:
    assert_equal(circle_segments(1.0), 12)
    assert_equal(circle_segments(50.0), 50)
    assert_equal(circle_segments(10_000.0), 256)


def test_a_circle_fan_is_one_triangle_per_segment() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    emit_circle(
        vb, circle_command(v.base_matrix(), _plain(), 0.0, 0.0, 30.0), v.scale
    )
    assert_equal(vb.index_count(), circle_segments(30.0) * 3)


def test_a_circle_fan_shares_its_centre_and_rim() raises -> None:
    # One vertex for the centre and one for each point of the rim, the
    # first point repeated as the last.
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    emit_circle(
        vb, circle_command(v.base_matrix(), _plain(), 0.0, 0.0, 30.0), v.scale
    )
    assert_equal(vb.count(), circle_segments(30.0) + 2)


def test_a_quad_is_four_vertices() raises -> None:
    var vb = VertexBuffer()
    vb.quad(0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0, Color.RED)
    assert_equal(vb.count(), 4)
    assert_equal(vb.index_count(), 6)


def test_a_circle_reaches_its_radius_in_pixels() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    emit_circle(
        vb, circle_command(v.base_matrix(), _plain(), 0.0, 0.0, 30.0), v.scale
    )
    var max_x = _x(vb, 0)
    for i in range(1, vb.index_count()):
        max_x = max(max_x, _x(vb, i))
    # The fan's outermost vertex sits exactly on the radius at angle 0.
    assert_equal(max_x, 80.0)


def test_a_line_is_one_quad_of_the_stroke_thickness() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var s = _plain()
    s.stroke_enabled = True
    s.stroke_thickness = 4
    s.stroke_color = Color.BLUE
    _emit(vb, line_command(v.base_matrix(), s, -10.0, 0.0, 10.0, 0.0), v.scale)
    assert_equal(vb.index_count(), 6)
    var min_y = _y(vb, 0)
    var max_y = _y(vb, 0)
    for i in range(1, vb.index_count()):
        min_y = min(min_y, _y(vb, i))
        max_y = max(max_y, _y(vb, i))
    assert_equal(max_y - min_y, 4.0)


def test_an_unstroked_line_emits_nothing() raises -> None:
    # A line has no interior, so a fill-only style has nothing to render.
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    _emit(
        vb,
        line_command(v.base_matrix(), _plain(), -10.0, 0.0, 10.0, 0.0),
        v.scale,
    )
    assert_equal(vb.index_count(), 0)


def test_a_bezier_is_two_triangles_per_stroke_quad() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var s = _plain()
    s.stroke_enabled = True
    s.stroke_thickness = 3
    var c = bezier_command(
        v.base_matrix(),
        s,
        Bezier((-40.0, -30.0), (-40.0, 60.0), (40.0, -60.0), (40.0, 30.0)),
    )
    _emit(vb, c, v.scale)
    var corners = stroke_quads(bezier_device_points(c, c.transform), 3.0)
    assert_true(len(corners) > 4)
    assert_equal(vb.index_count(), 6 * (len(corners) // 4))
    # The first quad's corners are the CPU's, vertex for vertex.
    assert_equal(_x(vb, 0), Float64(Float32(corners[0].x)))
    assert_equal(_y(vb, 1), Float64(Float32(corners[1].y)))


def test_a_sector_is_two_triangles_per_quad() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var s = _plain()
    s.stroke_enabled = True
    s.stroke_thickness = 3
    var c = sector_command(v.base_matrix(), s, 0.0, 0.0, 40.0, 0.5, 4.0)
    _emit(vb, c, v.scale)
    var quads = sector_quads(c, c.transform, v.scale)
    assert_true(len(quads.fill_quads) > 0)
    assert_true(len(quads.stroke_quads) > 0)
    assert_equal(
        vb.index_count(),
        6 * ((len(quads.fill_quads) + len(quads.stroke_quads)) // 4),
    )
    # Fill first, its corners the CPU's, vertex for vertex.
    assert_equal(_x(vb, 0), Float64(Float32(quads.fill_quads[0].x)))
    assert_equal(_y(vb, 1), Float64(Float32(quads.fill_quads[1].y)))


def test_a_sector_emits_only_its_visible_parts() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    # `_plain` fills only.
    var c = sector_command(v.base_matrix(), _plain(), 0.0, 0.0, 40.0, 0.5, 4.0)
    _emit(vb, c, v.scale)
    var quads = sector_quads(c, c.transform, v.scale)
    assert_equal(len(quads.stroke_quads), 0)
    assert_equal(vb.index_count(), 6 * (len(quads.fill_quads) // 4))


def _star_command(v: Viewport, style: _ResolvedStyle) -> RenderCommand:
    var p = Polygon.star((0.0, 0.0), 40.0, 16.0, 5)
    return polygon_command(v.base_matrix(), style, p.vertices.copy())


def test_a_polygon_is_two_triangles_per_quad() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var s = _plain()
    s.stroke_enabled = True
    s.stroke_thickness = 3
    var c = _star_command(v, s)
    _emit(vb, c, v.scale)
    var quads = polygon_quads(c, c.transform, v.scale)
    assert_true(len(quads.fill_quads) > 0)
    assert_true(len(quads.stroke_quads) > 0)
    assert_equal(
        vb.index_count(),
        6 * ((len(quads.fill_quads) + len(quads.stroke_quads)) // 4),
    )
    # Fill first, its corners the CPU's, vertex for vertex.
    assert_equal(_x(vb, 0), Float64(Float32(quads.fill_quads[0].x)))
    assert_equal(_y(vb, 1), Float64(Float32(quads.fill_quads[1].y)))


def test_a_polygon_emits_only_its_visible_parts() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    # `_plain` fills only.
    var c = _star_command(v, _plain())
    _emit(vb, c, v.scale)
    var quads = polygon_quads(c, c.transform, v.scale)
    assert_equal(len(quads.stroke_quads), 0)
    assert_equal(vb.index_count(), 6 * (len(quads.fill_quads) // 4))


def test_an_unstroked_bezier_emits_nothing() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    _emit(
        vb,
        bezier_command(
            v.base_matrix(),
            _plain(),
            Bezier((0.0, 0.0), (10.0, 10.0), (20.0, 10.0), (30.0, 0.0)),
        ),
        v.scale,
    )
    assert_equal(vb.index_count(), 0)


def test_an_stroked_triangle_is_a_shrunk_triangle_in_a_ring_of_quads() raises -> (
    None
):
    # One ring quad per edge around the fill, the triangle shrunk by the
    # stroke.
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var s = _plain()
    s.stroke_enabled = True
    _emit(
        vb,
        triangle_command(
            v.base_matrix(), s, 0.0, 10.0, -10.0, -10.0, 10.0, -10.0
        ),
        v.scale,
    )
    assert_equal(vb.index_count(), 3 + 3 * 6)


def test_letterbox_geometry_skips_the_transform() raises -> None:
    # `letterbox_command` records device pixels and an identity matrix, so the
    # bars must come out exactly as recorded — this is the one kind that is
    # already in device space, and mapping it would be meaningless.
    var vb = VertexBuffer()
    emit_letterbox(
        vb, letterbox_command(Color.BLACK, 20.0, 0.0, 80.0, 100.0), 100, 100
    )
    # Left and right bars only: the content rect spans the full height.
    assert_equal(vb.index_count(), 12)
    var max_x = _x(vb, 0)
    var min_x = _x(vb, 0)
    for i in range(vb.index_count()):
        max_x = max(max_x, _x(vb, i))
        min_x = min(min_x, _x(vb, i))
    assert_equal(min_x, 0.0)
    assert_equal(max_x, 100.0)


def test_letterbox_emits_all_four_bars_when_inset_on_both_axes() raises -> None:
    var vb = VertexBuffer()
    emit_letterbox(
        vb, letterbox_command(Color.BLACK, 10.0, 20.0, 90.0, 80.0), 100, 100
    )
    assert_equal(vb.index_count(), 24)


def test_a_full_frame_content_rect_emits_no_bars() raises -> None:
    var vb = VertexBuffer()
    emit_letterbox(
        vb, letterbox_command(Color.BLACK, 0.0, 0.0, 100.0, 100.0), 100, 100
    )
    assert_equal(vb.index_count(), 0)


def test_a_image_is_one_textured_quad_over_the_full_image() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    emit_image(
        vb,
        image_command(
            v.base_matrix(), _plain(), 0.0, 0.0, 10.0, 10.0, 7, 32, 32
        ),
        v.scale,
    )
    assert_equal(vb.index_count(), 6)
    assert_equal(_slot(vb, 0, _MODE), MODE_TEXTURE)
    var min_u = Float32(1.0)
    var max_u = Float32(0.0)
    for i in range(vb.index_count()):
        min_u = min(min_u, _slot(vb, i, 2))
        max_u = max(max_u, _slot(vb, i, 2))
    assert_equal(min_u, Float32(0.0))
    assert_equal(max_u, Float32(1.0))


def _flags(
    m: Transform, width: Float64, height: Float64, scaling: ImageScaling
) -> Float32:
    """`s1` of a 32 x 32 image drawn `width` by `height` under `m`."""
    var vb = VertexBuffer()
    emit_image(
        vb,
        image_command(m, _plain(), 0.0, 0.0, width, height, 7, 32, 32, scaling),
        1.0,
    )
    return _slot(vb, 0, _SHAPE + 1)


def test_a_sharp_image_reads_whole_texels_where_enlarged() raises -> None:
    var m = _viewport(100, 100).base_matrix()
    var turned = m @ Transform(rotation=0.5)
    for at in [m, turned]:
        assert_equal(_flags(at, 64.0, 64.0, ImageScaling.SMOOTH), 1.0)
        assert_equal(_flags(at, 64.0, 64.0, ImageScaling.SHARP), 7.0)
        assert_equal(_flags(at, 64.0, 16.0, ImageScaling.SHARP), 3.0)
        assert_equal(_flags(at, 16.0, 64.0, ImageScaling.SHARP), 5.0)
        assert_equal(_flags(at, 16.0, 16.0, ImageScaling.SHARP), 1.0)


def test_a_image_is_not_flipped() raises -> None:
    # Row 0 of the image belongs at the top of the quad, which in device
    # space — y down — is the smallest y.
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    emit_image(
        vb,
        image_command(
            v.base_matrix(), _plain(), 0.0, 0.0, 10.0, 10.0, 7, 32, 32
        ),
        v.scale,
    )
    # Vertex 0 is uv (0, 0); vertex 2 is uv (1, 1).
    assert_equal(_slot(vb, 0, 3), Float32(0.0))
    assert_equal(_slot(vb, 2, 3), Float32(1.0))
    assert_true(_y(vb, 0) < _y(vb, 2))


def test_a_image_turns_with_the_transform() raises -> None:
    # A quarter turn counter-clockwise: the image's top edge becomes its
    # left one, so its top-left corner lands bottom-left on the device and
    # its top-right corner top-left.
    var v = _viewport(100, 100)
    var vb = VertexBuffer()
    emit_image(
        vb,
        image_command(
            v.base_matrix() @ Transform(rotation=PI / 2.0),
            _plain(),
            0.0,
            0.0,
            10.0,
            10.0,
            7,
            32,
            32,
        ),
        v.scale,
    )
    assert_equal(vb.index_count(), 6)
    assert_almost_equal(_x(vb, 0), 45.0, atol=1e-9)
    assert_almost_equal(_y(vb, 0), 55.0, atol=1e-9)
    assert_almost_equal(_x(vb, 1), 45.0, atol=1e-9)
    assert_almost_equal(_y(vb, 1), 45.0, atol=1e-9)


def test_a_mirrored_image_is_mirrored() raises -> None:
    # Flipped left to right, uv (0, 0) lands on the right edge.
    var v = _viewport(100, 100)
    var vb = VertexBuffer()
    emit_image(
        vb,
        image_command(
            v.base_matrix() @ Transform(scale_x=-1.0, scale_y=1.0),
            _plain(),
            0.0,
            0.0,
            10.0,
            10.0,
            7,
            32,
            32,
        ),
        v.scale,
    )
    assert_equal(_slot(vb, 0, 2), Float32(0.0))
    assert_true(_x(vb, 0) > _x(vb, 1))


def test_a_vertex_carries_its_colour_and_mode() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var s = _plain()
    s.fill_color = Color(255, 0, 0, 128)
    emit_rect(vb, rect_command(v.base_matrix(), s, 0.0, 0.0, 4.0, 4.0), v.scale)
    # Four bytes in one slot, red first in memory.
    var rgba = bitcast[DType.uint8, 4](_slot(vb, 0, _COLOR))
    assert_equal(rgba, SIMD[DType.uint8, 4](255, 0, 0, 128))
    assert_equal(_slot(vb, 0, _MODE), MODE_SOLID)


def test_clearing_keeps_the_allocation() raises -> None:
    # The frame loop reuses one buffer; a clear that dropped the capacity
    # would allocate on every frame.
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    emit_rect(
        vb,
        rect_command(v.base_matrix(), _plain(), 0.0, 0.0, 4.0, 4.0),
        v.scale,
    )
    var cap = vb.data.capacity()
    var index_cap = vb.indices.capacity()
    vb.clear()
    assert_equal(vb.count(), 0)
    assert_equal(vb.index_count(), 0)
    assert_equal(vb.data.capacity(), cap)
    assert_equal(vb.indices.capacity(), index_cap)


def test_shape_parameters_default_to_zero() raises -> None:
    var vb = VertexBuffer()
    vb.push(1.0, 2.0, 0.0, 0.0, Color.RED, MODE_SOLID)
    vb.push(1.0, 2.0, 0.0, 0.0, Color.RED, MODE_SOLID, 3.0, 4.0, 5.0, 6.0)
    assert_equal(len(vb.data), 2 * _FLOATS)
    for i in range(_SHAPE, _SHAPE + 4):
        assert_equal(vb.data[i], Float32(0.0))
    for i in range(4):
        assert_equal(vb.data[_FLOATS + _SHAPE + i], Float32(3 + i))


def _blurred(var s: _ResolvedStyle) -> _ResolvedStyle:
    """`s` casting an unshifted shadow with blur 8: sigma 4, so the shape
    parameters are local units times 1/4 and the quad reaches 16 past."""
    s.shadow_enabled = True
    s.shadow_offset = Vector(0, 0)
    s.shadow_blur = 8.0
    return s^


def _shape_parameter(vb: VertexBuffer, vertex: Int, i: Int) -> Float64:
    return Float64(_slot(vb, vertex, _SHAPE + i))


def test_a_blurred_rect_shadow_is_one_box_quad() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var c = rect_command(
        v.base_matrix(), _blurred(_plain()), 0.0, 0.0, 20.0, 10.0
    )
    emit_blurred_shadow(vb, shadow_command(c, v.scale), v.scale)
    assert_equal(vb.index_count(), 6)
    for i in range(6):
        assert_equal(_slot(vb, i, _MODE), MODE_SHADOW_BOX)
        assert_equal(_shape_parameter(vb, i, 0), 2.5)
        assert_equal(_shape_parameter(vb, i, 1), 1.25)
        assert_equal(_shape_parameter(vb, i, 2), 0.0)
        assert_equal(_shape_parameter(vb, i, 3), 0.0)
    # The first corner sits reach (16) past the half-extents, in sigmas.
    assert_equal(_slot(vb, 0, 2), Float32(-6.5))
    assert_equal(_slot(vb, 0, 3), Float32(-5.25))
    assert_equal(_x(vb, 0), 50.0 - 26.0)


def test_an_stroke_only_blurred_rect_shadow_carries_its_ring() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var s = _ResolvedStyle()
    s.fill_enabled = False
    s.stroke_thickness = 4
    var c = rect_command(v.base_matrix(), _blurred(s^), 0.0, 0.0, 20.0, 20.0)
    emit_blurred_shadow(vb, shadow_command(c, v.scale), v.scale)
    assert_equal(_shape_parameter(vb, 0, 3), 1.0)


def test_a_blurred_triangle_shadow_is_one_edges_quad() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var c = triangle_command(
        v.base_matrix(),
        _blurred(_plain()),
        -10.0,
        -10.0,
        10.0,
        -10.0,
        0.0,
        10.0,
    )
    emit_blurred_shadow(vb, shadow_command(c, v.scale), v.scale)
    assert_equal(vb.index_count(), 6)
    for i in range(6):
        assert_equal(_slot(vb, i, _MODE), MODE_SHADOW_EDGES)
        assert_equal(_shape_parameter(vb, i, 3), 0.0)
    # Every quad corner lies outside the triangle, so some edge distance is
    # negative there.
    for i in range(6):
        var d0 = _shape_parameter(vb, i, 0)
        var d1 = _shape_parameter(vb, i, 1)
        var d2 = _shape_parameter(vb, i, 2)
        assert_true(min(d0, min(d1, d2)) < 0.0)


def test_a_blurred_line_shadow_is_a_box_along_the_stroke() raises -> None:
    var vb = VertexBuffer()
    var v = _viewport(100, 100)
    var s = _ResolvedStyle()
    s.stroke_thickness = 2
    var c = line_command(v.base_matrix(), _blurred(s^), -10.0, 0.0, 10.0, 0.0)
    emit_blurred_shadow(vb, shadow_command(c, v.scale), v.scale)
    assert_equal(vb.index_count(), 6)
    for i in range(6):
        assert_equal(_slot(vb, i, _MODE), MODE_SHADOW_BOX)
        # Half the length and half the thickness, in sigmas.
        assert_equal(_shape_parameter(vb, i, 0), 2.5)
        assert_equal(_shape_parameter(vb, i, 1), 0.25)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
