"""The GPU half of `Backend`: a frame's commands as batched `glDrawElements`.

The split with `_tessellate.mojo` is deliberate and load-bearing: *where* a
triangle goes is arithmetic and is decided there, testable with no context and
no GPU; this file is only the GL plumbing that uploads and renders it. Nothing
here decides geometry.

**One batch spans as many commands as it can.** The vertex buffer accumulates
across commands and is flushed only when something makes a shared draw call
impossible: more distinct image textures than there are image units
(`_IMAGE_SLOTS`; a blurred image shadow's mask counts: it is a texture of its
own), a change of `DrawState` (`_frame_plan.mojo`: the blending and the
stencil are per draw call), and the end of the frame. Solids, glyphs, and images share a batch
because they sample different things: the atlas is permanently on texture
unit 0 and images go on units of their own, each vertex naming its unit, so
an image between two glyphs costs no rebind and text rendered over an image
(the obvious way to write a HUD) costs no break either. That is the
whole point of baking the
transform per vertex rather than passing it as a uniform: a per-command
uniform would force a draw call per command and there would be no batching to
speak of.

**A clip is the stencil buffer.** Each command carries the id of the
innermost `canvas.clip` it was rendered under; when that changes, the batch
flushes and `_apply_clip` redraws the stencil from the clip's chain of
regions, each through the same fill emitters a render call of that shape
uses. A clip change therefore costs a flush plus one draw call per level
of its chain: a few per frame for a typical program, never per command.

**Clearing follows the CPU replay rather than the obvious GL call.**
`_raster.fill_all` *composites* (a `background` with `a < 255` blends over
what was already rendered), so only an opaque clear that nothing has been drawn before
becomes `glClear`. Any other is a full-drawable quad in the batch, which
blends, and an `a == 0` one renders nothing at all.
"""

from std.collections import Dict, Optional
from std.math import ceil, floor
from std.memory import unsafe_memcpy

from create._bytes import cstr
from create.math.transform import Transform

from ._command import (
    CirclePayload,
    ClearPayload,
    CurvesPayload,
    FilterPayload,
    ImagePayload,
    LetterboxPayload,
    LinePayload,
    PolygonPayload,
    RectPayload,
    SectorPayload,
    TextPayload,
    TrianglePayload,
    RenderCommand,
    covers_pixels,
)
from ._frame_plan import PAINTED, DrawState, StencilUse
from ._gl import (
    GL,
    GL_ALWAYS,
    GL_ARRAY_BUFFER,
    GL_ELEMENT_ARRAY_BUFFER,
    GL_BLEND,
    GL_CLAMP_TO_EDGE,
    GL_COLOR_ATTACHMENT0,
    GL_COLOR_BUFFER_BIT,
    GL_COMPILE_STATUS,
    GL_DEPTH24_STENCIL8,
    GL_DEPTH_STENCIL_ATTACHMENT,
    GL_DRAW_FRAMEBUFFER,
    GL_DRAW_FRAMEBUFFER_BINDING,
    GL_FRAMEBUFFER,
    GL_FRAMEBUFFER_COMPLETE,
    GL_MAX_SAMPLES,
    GL_MAX_TEXTURE_SIZE,
    GL_READ_FRAMEBUFFER,
    GL_READ_FRAMEBUFFER_BINDING,
    GL_RENDERBUFFER,
    GL_DECR,
    GL_DST_COLOR,
    GL_EQUAL,
    GL_NOTEQUAL,
    GL_FALSE,
    GL_FLOAT,
    GL_FRAGMENT_SHADER,
    GL_FUNC_ADD,
    GL_FUNC_REVERSE_SUBTRACT,
    GL_INCR,
    GL_INVERT,
    GL_REPLACE,
    GL_INFO_LOG_LENGTH,
    GL_KEEP,
    GL_LINEAR,
    GL_LINK_STATUS,
    GL_MULTISAMPLE,
    GL_NEAREST,
    GL_ONE,
    GL_ONE_MINUS_DST_COLOR,
    GL_ONE_MINUS_SRC_ALPHA,
    GL_PACK_ALIGNMENT,
    GL_R8,
    GL_RGBA,
    GL_RGBA8,
    GL_RED,
    GL_SRC_ALPHA,
    GL_STENCIL_BUFFER_BIT,
    GL_STENCIL_TEST,
    GL_STREAM_DRAW,
    GL_TRUE,
    GL_TEXTURE0,
    GL_TEXTURE2,
    GL_TEXTURE_2D,
    GL_TEXTURE_MAG_FILTER,
    GL_TEXTURE_MIN_FILTER,
    GL_TEXTURE_WRAP_S,
    GL_TEXTURE_SWIZZLE_A,
    GL_TEXTURE_SWIZZLE_B,
    GL_TEXTURE_SWIZZLE_G,
    GL_TEXTURE_SWIZZLE_R,
    GL_TEXTURE_WRAP_T,
    GL_TRIANGLES,
    GL_UNPACK_ALIGNMENT,
    GL_UNSIGNED_BYTE,
    GL_UNSIGNED_INT,
    GL_VERTEX_SHADER,
    GL_ZERO,
    _Bytes,
    _Address,
    _Ints,
    _Strings,
    _UInts,
)
from create.image._blur import blur_reach
from .antialiasing import Antialiasing
from ._blur import (
    SHADOW_MASK_LIMIT,
    BlurredMask,
    PlacedMask,
    blur_image_alpha,
    shadow_mask_key,
)
from ._clip import _Clip
from ._lower import (
    is_lowered,
    is_plain_triangle,
    strokes_over_itself,
    shape_pieces,
    shape_shadow_mask,
)
from ._inset import inset_layer, inset_uncovered, interior_pieces
from ._pieces import Pieces
from ._surface import PlacedSurface
from ._image_mapping import upright, upright_rect
from ._interned_image import _InternedImage
from ._tessellate import (
    MODE_SILHOUETTE,
    MODE_SOLID,
    MODE_TEXTURE,
    VertexBuffer,
    _MODE,
    _SHAPE,
    _shade_fill,
    emit_blurred_shadow,
    emit_circle,
    emit_fill,
    emit_glyph,
    emit_inset_shadow,
    emit_letterbox,
    emit_masked_pieces,
    emit_pieces,
    emit_plain_triangle,
    emit_rect,
    emit_silhouette_mask,
    emit_image,
    emit_mapped_glyph,
)
from ._shade import placed_shader, shade_rect
from create.image._source import _Source
from ._stroke import aligned_stroke, stroke_offset
from ._shadow import (
    blurs_analytically,
    casts_inset_shadow,
    casts_outer_shadow,
    image_shadow_mask,
    insets_analytically,
    shadow_blur_px,
    shadow_command,
    shadow_transform,
)
from ._text import PlacedGlyph, TextRenderer
from ._texture_size import shrunk, texture_size
from ._transform import (
    glyph_transform,
    pixel_scale,
    text_upright,
)
from create.color.blend_mode import BlendMode
from create.color.color import Color
from create.drawing.gradient import Gradient, _RAMP_SIZE

comptime _EMPTY_BOX = SIMD[DType.float32, 4](
    Float32.MAX, Float32.MAX, -Float32.MAX, -Float32.MAX
)
"""A box around nothing, which growing by another box makes that box."""
comptime _VERTEX_FLOATS = 10
"""Mirrors `_tessellate._VERTEX_FLOATS`, which the attribute layout below
unpacks into five attributes: the colour is four normalised bytes in one
slot."""

comptime _IMAGE_SLOTS = 12
"""Image textures one batch can sample, each on a texture unit of its own,
from `_FIRST_IMAGE_UNIT` on. OpenGL 3.3 promises 16 units to the fragment
shader: the atlas, the ramps, and the upload unit take three of them."""
comptime _FIRST_IMAGE_UNIT = 3
"""The texture unit of image slot 0."""
comptime _UPLOAD_UNIT = 1
"""The texture unit a new texture is bound to while it is uploaded: one no
batch samples, so an upload never forces a flush."""

comptime _RAMP_ROWS = 256
"""Gradient ramps the ramp texture holds at once, one per row. A frame with
more distinct gradients than this flushes and starts the texture over, so it
still renders, at a draw call per refill."""

comptime ATLAS_SIZE = 1024
"""The glyph atlas is square and fixed: a resize would have to re-pack and
re-upload every glyph mid-frame. A glyph too large for it is drawn from a
texture of its own (`GLRenderer._large_glyph`)."""

comptime _LARGE_GLYPH_LIMIT = 32
"""Glyphs too large for the atlas kept as textures before they are dropped
whole. Each takes a megabyte or more, so far fewer than the glyphs an atlas
holds, but more than a line of text that large shows at once."""

comptime _ATLAS_PAD = 1
"""Texels of blank left between packed glyphs, and before the first one.

`GL_LINEAR` samples a neighbourhood, so without a gutter a glyph's edge would
pick up the one packed beside it. The leading pad, above the first shelf as
well as left of every glyph, keeps texel (0, 0) (the white texel) out of
the allocator's reach, and gives every glyph a blank texel all round, which
a turned glyph's quad reaches half into (`emit_mapped_glyph`)."""

comptime _FIRST_SHELF_Y = 2 * _ATLAS_PAD
"""Where the first shelf starts: below row 0, which holds the white texel,
and below a gutter row of its own, so a turned glyph's quad reaching half
a texel past its corner reads blank rather than the white texel."""


comptime _VERTEX_SHADER = String(
    """#version 330 core
layout (location = 0) in vec2 a_pos;
layout (location = 1) in vec2 a_uv;
layout (location = 2) in vec4 a_color;
layout (location = 3) in float a_mode;
layout (location = 4) in vec4 a_shape;

uniform vec2 u_viewport;

out vec2 v_uv;
out vec4 v_color;
out float v_mode;
out vec4 v_shape;

void main() {
    // Device pixels, y down, to NDC. The y flip is here rather than in the
    // tessellator so vertices stay in the same space the CPU replay scans.
    vec2 ndc = vec2(
        a_pos.x / u_viewport.x * 2.0 - 1.0,
        1.0 - a_pos.y / u_viewport.y * 2.0
    );
    gl_Position = vec4(ndc, 0.0, 1.0);
    v_uv = a_uv;
    v_color = a_color;
    v_mode = a_mode;
    v_shape = a_shape;
}
"""
)

comptime _FRAGMENT_SHADER = String(
    """#version 330 core
in vec2 v_uv;
in vec4 v_color;
in float v_mode;
in vec4 v_shape;

uniform sampler2D u_atlas;
uniform sampler2D u_images[12];
uniform sampler2D u_ramp;
uniform int u_premultiply;
uniform vec2 u_viewport;

// `gradient.mojo`'s `_BAYER`, entry for entry.
const float BAYER[16] = float[16](
    0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
    3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0
);

out vec4 frag_color;

// The texel of the image on slot `slot`, a vertex's `s0`: a sampler array
// is indexed by constants alone in GLSL 3.30, so each slot is a branch.
vec4 image_texel(float slot, vec2 uv) {
    int k = int(slot + 0.5);
    if (k < 6) {
        if (k == 0) return texture(u_images[0], uv);
        if (k == 1) return texture(u_images[1], uv);
        if (k == 2) return texture(u_images[2], uv);
        if (k == 3) return texture(u_images[3], uv);
        if (k == 4) return texture(u_images[4], uv);
        return texture(u_images[5], uv);
    }
    if (k == 6) return texture(u_images[6], uv);
    if (k == 7) return texture(u_images[7], uv);
    if (k == 8) return texture(u_images[8], uv);
    if (k == 9) return texture(u_images[9], uv);
    if (k == 10) return texture(u_images[10], uv);
    return texture(u_images[11], uv);
}

// The size in texels of the image on slot `slot`, as `image_texel` picks
// the slot.
vec2 image_size(float slot) {
    int k = int(slot + 0.5);
    if (k < 6) {
        if (k == 0) return vec2(textureSize(u_images[0], 0));
        if (k == 1) return vec2(textureSize(u_images[1], 0));
        if (k == 2) return vec2(textureSize(u_images[2], 0));
        if (k == 3) return vec2(textureSize(u_images[3], 0));
        if (k == 4) return vec2(textureSize(u_images[4], 0));
        return vec2(textureSize(u_images[5], 0));
    }
    if (k == 6) return vec2(textureSize(u_images[6], 0));
    if (k == 7) return vec2(textureSize(u_images[7], 0));
    if (k == 8) return vec2(textureSize(u_images[8], 0));
    if (k == 9) return vec2(textureSize(u_images[9], 0));
    if (k == 10) return vec2(textureSize(u_images[10], 0));
    return vec2(textureSize(u_images[11], 0));
}

// Texel `p` of the image on slot `slot`, read whole, as `image_texel`
// picks the slot.
vec4 image_fetch(float slot, ivec2 p) {
    int k = int(slot + 0.5);
    if (k < 6) {
        if (k == 0) return texelFetch(u_images[0], p, 0);
        if (k == 1) return texelFetch(u_images[1], p, 0);
        if (k == 2) return texelFetch(u_images[2], p, 0);
        if (k == 3) return texelFetch(u_images[3], p, 0);
        if (k == 4) return texelFetch(u_images[4], p, 0);
        return texelFetch(u_images[5], p, 0);
    }
    if (k == 6) return texelFetch(u_images[6], p, 0);
    if (k == 7) return texelFetch(u_images[7], p, 0);
    if (k == 8) return texelFetch(u_images[8], p, 0);
    if (k == 9) return texelFetch(u_images[9], p, 0);
    if (k == 10) return texelFetch(u_images[10], p, 0);
    return texelFetch(u_images[11], p, 0);
}

vec4 premultiplied(vec4 c) {
    return vec4(c.rgb * c.a, c.a);
}

// Texel index `i` wrapped into an image `n` texels across. In integers,
// since a driver may round a float division, and so `mod(n, n)`, either
// way; and never `%` of a negative number, which GLSL 3.30 leaves undefined.
int wrapped(int i, int n) {
    return i >= 0 ? i % n : n - 1 - (-1 - i) % n;
}

// An image fill: `_image_fill.mojo`'s `_ImageFill._sample`, term for term.
// Bilinear by hand between the four nearest texels rather than through
// `GL_REPEAT`: a texture's wrap mode belongs to the texture, and the same
// image may be drawn clamped by `canvas.image` in the same batch.
vec4 image_fill(vec2 uv, float slot, bool cover, vec2 size) {
    vec2 p = uv - 0.5;
    vec2 f = floor(p);
    vec2 t = p - f;
    // Rounded, since interpolation may leave `size` just under a whole number.
    ivec2 n = ivec2(size + 0.5);
    ivec2 lo = ivec2(f);
    ivec2 hi = lo + 1;
    if (cover) {
        lo = clamp(lo, ivec2(0), n - 1);
        hi = clamp(hi, ivec2(0), n - 1);
    } else {
        lo = ivec2(wrapped(lo.x, n.x), wrapped(lo.y, n.y));
        hi = ivec2(wrapped(hi.x, n.x), wrapped(hi.y, n.y));
    }
    vec4 a = premultiplied(image_fetch(slot, ivec2(lo.x, lo.y)));
    vec4 b = premultiplied(image_fetch(slot, ivec2(hi.x, lo.y)));
    vec4 c = premultiplied(image_fetch(slot, ivec2(lo.x, hi.y)));
    vec4 d = premultiplied(image_fetch(slot, ivec2(hi.x, hi.y)));
    vec4 m = mix(mix(a, b, t.x), mix(c, d, t.x), t.y);
    return m.a > 0.0 ? vec4(m.rgb / m.a, m.a) : vec4(0.0);
}

// Blurred shadow coverage: `_shadow.mojo`'s functions, term for term.
float gaussian_cdf(float x) {
    if (x >= 4.0) return 1.0;
    if (x <= -4.0) return 0.0;
    float z = abs(x) * 0.70710678118654752;
    float t = 1.0 / (1.0 + 0.3275911 * z);
    float poly = t * (0.254829592 + t * (-0.284496736
        + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))));
    float erf = 1.0 - poly * exp(-z * z);
    return x >= 0.0 ? 0.5 * (1.0 + erf) : 0.5 * (1.0 - erf);
}

float box_coverage(vec2 p, vec2 half_size, float radius) {
    if (radius <= 0.0) {
        float x = gaussian_cdf(half_size.x + p.x)
            + gaussian_cdf(half_size.x - p.x) - 1.0;
        float y = gaussian_cdf(half_size.y + p.y)
            + gaussian_cdf(half_size.y - p.y) - 1.0;
        return max(x, 0.0) * max(y, 0.0);
    }
    float r = min(radius, min(half_size.x, half_size.y));
    vec2 q = abs(p) - (half_size - r);
    float sdf = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    return gaussian_cdf(-sdf);
}

float edge_coverage(vec3 d) {
    return gaussian_cdf(d.x) * gaussian_cdf(d.y) * gaussian_cdf(d.z);
}

const float CAP_NODES[4] = float[4](
    0.1834346424956498, 0.5255324099163290,
    0.7966664774136267, 0.9602898564975363
);
const float CAP_WEIGHTS[4] = float[4](
    0.3626837833783620, 0.3137066458778873,
    0.2223810344533745, 0.1012285362903763
);

float cap_coverage(vec2 p, float core_half, float radius) {
    float base = gaussian_cdf(core_half - p.x);
    if (base >= 1.0) return 0.0;
    float lo = max((p.y - 4.0) / radius, -1.0);
    float hi = min((p.y + 4.0) / radius, 1.0);
    if (lo >= hi) return 0.0;
    float a0 = asin(lo);
    float a1 = asin(hi);
    float half_step = (a1 - a0) / 4.0;
    float sum = 0.0;
    for (int panel = 0; panel < 2; panel++) {
        float mid = a0 + half_step * float(2 * panel + 1);
        for (int i = 0; i < 8; i++) {
            float node = (i < 4 ? 1.0 : -1.0) * CAP_NODES[i & 3];
            float a = mid + half_step * node;
            float w = radius * cos(a);
            float u = radius * sin(a) - p.y;
            float across = exp(-0.5 * u * u) * 0.3989422804014327;
            float along = gaussian_cdf(core_half + w - p.x) - base;
            sum += CAP_WEIGHTS[i & 3] * across * along * w;
        }
    }
    return sum * half_step;
}

float capsule_coverage(vec2 p, float core_half, float radius) {
    float x = gaussian_cdf(core_half + p.x)
        + gaussian_cdf(core_half - p.x) - 1.0;
    float y = gaussian_cdf(radius + p.y) + gaussian_cdf(radius - p.y) - 1.0;
    return max(x, 0.0) * max(y, 0.0)
        + cap_coverage(p, core_half, radius)
        + cap_coverage(vec2(-p.x, p.y), core_half, radius);
}

void main() {
    if (v_mode < 0.5) {
        frag_color = v_color;
    } else if (v_mode < 1.5) {
        // An upright glyph (`v_shape.x` 1) reads its texel whole, wherever
        // in the pixel the driver shades; a turned one reads bilinearly.
        float coverage = v_shape.x > 0.5
            ? texelFetch(
                u_atlas, ivec2(v_uv * vec2(textureSize(u_atlas, 0))), 0
            ).r
            : texture(u_atlas, v_uv).r;
        frag_color = vec4(v_color.rgb, v_color.a * coverage);
    } else if (v_mode < 2.5) {
        frag_color = v_color * image_texel(v_shape.x, v_uv);
    } else if (v_mode < 3.5) {
        // An upright glyph too large for the atlas (`v_shape.y` 1) reads its
        // texel whole, as one in the atlas does.
        float coverage = v_shape.y > 0.5
            ? image_fetch(
                v_shape.x, ivec2(v_uv * image_size(v_shape.x))
            ).a
            : image_texel(v_shape.x, v_uv).a;
        frag_color = vec4(v_color.rgb, v_color.a * coverage);
    } else if (v_mode > 9.5) {
        frag_color = v_color * image_fill(
            v_uv, v_shape.x, v_shape.y > 0.5, v_shape.zw
        );
    } else if (v_mode > 8.5) {
        float c = capsule_coverage(v_uv, v_shape.x, v_shape.y);
        frag_color = vec4(v_color.rgb, v_color.a * max(c, 0.0));
    } else if (v_mode > 7.5) {
        // Gradient: `Gradient._sample`, with texture filtering reading
        // between ramp entries and the dither indexed by device pixel, rows
        // counted from the top as the CPU counts them.
        float t = clamp(v_shape.x > 0.5 ? length(v_uv) : v_uv.x, 0.0, 1.0);
        vec4 c = texture(u_ramp, vec2(
            (t * 255.0 + 0.5) / 256.0, (v_shape.y + 0.5) / 256.0
        ));
        ivec2 p = ivec2(gl_FragCoord.x, u_viewport.y - gl_FragCoord.y);
        float d = (BAYER[(p.y & 3) * 4 + (p.x & 3)] + 0.5) / 16.0;
        frag_color = min(floor(c * 255.0 + d), 255.0) / 255.0;
    } else {
        // `s3` is the ring: subtract the silhouette shrunk by it. Mode 6
        // is 4 inverted, for an inset shadow.
        float ring = v_shape.w;
        bool inset = v_mode > 5.5;
        float c;
        if (v_mode < 4.5 || inset) {
            c = box_coverage(v_uv, v_shape.xy, v_shape.z);
            if (ring > 0.0 && c > 0.0) {
                c -= box_coverage(
                    v_uv, v_shape.xy - ring, max(v_shape.z - ring, 0.0)
                );
            }
        } else {
            c = edge_coverage(v_shape.xyz);
            if (ring > 0.0 && c > 0.0) {
                c -= edge_coverage(v_shape.xyz - ring);
            }
        }
        if (inset) {
            c = 1.0 - c;
        }
        frag_color = vec4(v_color.rgb, v_color.a * max(c, 0.0));
    }
    // Every blend mode but NORMAL is written against premultiplied colour;
    // see `GLRenderer._apply_blending`.
    if (u_premultiply != 0) {
        frag_color.rgb *= frag_color.a;
    }
}
"""
)


def _gen_object(gen: def(Int32, _UInts) thin abi("C") -> None) -> UInt32:
    """One GL object name, read back off the heap.

    Rule 2 from `_gl.mojo`: the name is a C out-parameter, so it comes back
    through a `List` rather than a local array.
    """
    var buf = List[UInt32](length=1, fill=0)
    gen(1, _UInts(unsafe_from_address=Int(buf.unsafe_ptr())))
    return buf[0]


def _delete_object(
    delete: def(Int32, _UInts) thin abi("C") -> None, name: UInt32
):
    var buf = List[UInt32](length=1, fill=name)
    delete(1, _UInts(unsafe_from_address=Int(buf.unsafe_ptr())))
    _ = buf^


struct _FrameTarget(Copyable, Movable):
    """The framebuffer every frame is drawn into and then copied (resolved,
    when multisampled) from: colour and depth-stencil renderbuffers
    (`canvas.clip` needs the stencil) at one size and sample count, 0 for
    single-sampled.

    It outlives the frame, so a frame drawn with the autoclear off starts
    from the last one's pixels, as the CPU backend's do; a window's own
    back buffer holds nothing defined after a swap. It starts transparent,
    as a resized window's pixels do on the CPU.

    Owned by `GLRenderer`, which deletes it through its own `GL`: this holds
    names only, so it needs no `GL` of its own.
    """

    var fbo: UInt32
    var color: UInt32
    var stencil: UInt32
    var width: Int
    var height: Int
    var samples: Int

    def __init__(
        out self, gl: GL, width: Int, height: Int, samples: Int
    ) raises:
        self.width = width
        self.height = height
        self.samples = samples
        self.fbo = _gen_object(gl.gen_framebuffers)
        gl.bind_framebuffer(GL_FRAMEBUFFER, self.fbo)
        self.color = _gen_object(gl.gen_renderbuffers)
        gl.bind_renderbuffer(GL_RENDERBUFFER, self.color)
        gl.renderbuffer_storage_multisample(
            GL_RENDERBUFFER,
            Int32(samples),
            UInt32(GL_RGBA8),
            Int32(width),
            Int32(height),
        )
        gl.framebuffer_renderbuffer(
            GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, self.color
        )
        self.stencil = _gen_object(gl.gen_renderbuffers)
        gl.bind_renderbuffer(GL_RENDERBUFFER, self.stencil)
        gl.renderbuffer_storage_multisample(
            GL_RENDERBUFFER,
            Int32(samples),
            GL_DEPTH24_STENCIL8,
            Int32(width),
            Int32(height),
        )
        gl.framebuffer_renderbuffer(
            GL_FRAMEBUFFER,
            GL_DEPTH_STENCIL_ATTACHMENT,
            GL_RENDERBUFFER,
            self.stencil,
        )
        if (
            gl.check_framebuffer_status(GL_FRAMEBUFFER)
            != GL_FRAMEBUFFER_COMPLETE
        ):
            self.delete(gl)
            # The failure's own GL error, such as being out of memory, so a
            # later check doesn't report it once a smaller target is made.
            _ = gl.get_error()
            raise Error("the frame's framebuffer is incomplete")
        gl.clear_color(0.0, 0.0, 0.0, 0.0)
        gl.clear(GL_COLOR_BUFFER_BIT | GL_STENCIL_BUFFER_BIT)

    def delete(self, gl: GL):
        _delete_object(gl.delete_framebuffers, self.fbo)
        _delete_object(gl.delete_renderbuffers, self.color)
        _delete_object(gl.delete_renderbuffers, self.stencil)


def _info_log(
    length: Int,
    get: def(UInt32, Int32, _Address, _Bytes) thin abi("C") -> None,
    name: UInt32,
) -> String:
    if length <= 0:
        return String("(no log)")
    var buf = List[UInt8](length=length + 1, fill=0)
    get(
        name,
        Int32(length),
        0,
        _Bytes(unsafe_from_address=Int(buf.unsafe_ptr())),
    )
    var out = String(unsafe_from_utf8_ptr=buf.unsafe_ptr())
    _ = buf^
    return out^


def _uniform_location(gl: GL, program: UInt32, name: String) -> Int32:
    """Where the program keeps the uniform `name`, or -1 if it has none.

    The name is passed NUL-terminated and kept alive across the call: rule 1.
    """
    var nul_terminated = cstr(name)
    var location = gl.get_uniform_location(
        program, _Bytes(unsafe_from_address=Int(nul_terminated.unsafe_ptr()))
    )
    _ = nul_terminated^
    return location


def _compile(gl: GL, kind: UInt32, src: String) raises -> UInt32:
    """One compiled shader, or an error carrying the driver's log.

    The source is passed NUL-terminated with a null length array, and
    `_ = nul_terminated^` keeps it alive across the call: rule 1.
    """
    var shader = gl.create_shader(kind)
    var nul_terminated = cstr(src)
    var ptrs = List[_Bytes](
        length=1,
        fill=_Bytes(unsafe_from_address=Int(nul_terminated.unsafe_ptr())),
    )
    gl.shader_source(
        shader,
        1,
        _Strings(unsafe_from_address=Int(ptrs.unsafe_ptr())),
        0,
    )
    _ = ptrs^
    _ = nul_terminated^
    gl.compile_shader(shader)

    var status = List[Int32](length=1, fill=0)
    gl.get_shaderiv(
        shader,
        GL_COMPILE_STATUS,
        _Ints(unsafe_from_address=Int(status.unsafe_ptr())),
    )
    if status[0] == 0:
        var length = List[Int32](length=1, fill=0)
        gl.get_shaderiv(
            shader,
            GL_INFO_LOG_LENGTH,
            _Ints(unsafe_from_address=Int(length.unsafe_ptr())),
        )
        var log = _info_log(Int(length[0]), gl.get_shader_info_log, shader)
        gl.delete_shader(shader)
        raise Error("GL shader failed to compile: " + log)
    return shader


def _link(gl: GL) raises -> UInt32:
    var vertex = _compile(gl, GL_VERTEX_SHADER, _VERTEX_SHADER)
    var fragment = _compile(gl, GL_FRAGMENT_SHADER, _FRAGMENT_SHADER)
    var program = gl.create_program()
    gl.attach_shader(program, vertex)
    gl.attach_shader(program, fragment)
    gl.link_program(program)
    # Attached shaders are freed with the program once it is linked.
    gl.delete_shader(vertex)
    gl.delete_shader(fragment)

    var status = List[Int32](length=1, fill=0)
    gl.get_programiv(
        program,
        GL_LINK_STATUS,
        _Ints(unsafe_from_address=Int(status.unsafe_ptr())),
    )
    if status[0] == 0:
        var length = List[Int32](length=1, fill=0)
        gl.get_programiv(
            program,
            GL_INFO_LOG_LENGTH,
            _Ints(unsafe_from_address=Int(length.unsafe_ptr())),
        )
        var log = _info_log(Int(length[0]), gl.get_program_info_log, program)
        gl.delete_program(program)
        raise Error("GL shader program failed to link: " + log)
    return program


struct _AtlasRect(ImplicitlyCopyable, Movable):
    """Where one glyph's mask sits in the atlas, in texels."""

    var x: Int
    var y: Int
    var w: Int
    var h: Int

    def __init__(out self, x: Int, y: Int, w: Int, h: Int):
        self.x = x
        self.y = y
        self.w = w
        self.h = h


def _fits_atlas(g: PlacedGlyph) -> Bool:
    """Whether an empty atlas has room for `g`."""
    return (
        g.width + 2 * _ATLAS_PAD <= ATLAS_SIZE
        and _FIRST_SHELF_Y + g.height + _ATLAS_PAD <= ATLAS_SIZE
    )


struct GLRenderer(Movable):
    """Everything the GPU path owns: the entry points, one VAO/VBO, the shader
    program, the glyph atlas, and the vertex buffer they are fed from.

    Constructing one requires a current GL context (`GL()` does), so it is
    built by the GL run loop after the window, never eagerly.
    """

    var gl: GL
    var vao: UInt32
    var vbo: UInt32
    var ebo: UInt32
    """The index buffer: three indices into `vbo` a triangle."""
    var program: UInt32
    var u_viewport: Int32
    var u_premultiply: Int32
    var state: DrawState
    """How the vertices accumulated now are to be drawn."""
    var reference: Int
    """What `state`'s use of the stencil compares with."""
    var applied: DrawState
    """The state OpenGL is set for. A new one's between frames, so whatever
    else is drawn or cleared then writes every channel and stencil bit."""
    var applied_reference: Int
    """The reference OpenGL is set for."""
    var viewport_w: Int
    var viewport_h: Int
    """What `u_viewport` and `glViewport` were last set to. The program, the
    VAO, and the sampler uniforms are set once at construction and never
    touched again, so a steady frame's only fixed cost is the atlas bind."""
    var atlas: UInt32
    var glyphs: Dict[Int, _AtlasRect]
    """Glyph cache key to its rect in the atlas. Keyed by `TextRenderer`'s own
    key, so a size or weight that misses there misses here too and the two
    caches cannot disagree about what a key means."""
    var shelf_x: Int
    var shelf_y: Int
    var shelf_h: Int
    """The shelf allocator's cursor: glyphs fill a row left to right, then a
    new row starts below the tallest glyph of the last one. Nothing is ever
    freed: the atlas is reset whole or not at all."""
    var atlas_generation: Int
    """The `TextRenderer.atlas_generation` these rects were packed against."""
    var large_glyphs: Dict[Int, UInt32]
    """Glyph cache key to texture name, for the glyphs too large for the
    atlas, each with a blank texel all round as the atlas's have."""
    var textures: Dict[Int, UInt32]
    """Backend image id to GL texture name. The id is already the interning
    key on `Resources.images`, so an image rendered a thousand times is one entry
    and one upload; the pixels are read from the `_InternedImage` only the first
    time."""
    var shadow_textures: Dict[Int, UInt32]
    """Blurred image silhouettes as textures, keyed by `shadow_mask_key`
    like the CPU's `CpuReplay.shadow_masks`. Each is a texture of its own on
    an image slot, where a hard shadow samples the image's own texture."""
    var frame_textures: List[UInt32]
    """Textures used for one frame only (blurred curve shadows, whose masks
    have no stable key to cache by) deleted once the frame's last batch has
    drawn."""
    var ramps: UInt32
    """Gradient ramps, `_RAMP_SIZE` texels a row, permanently on unit 2."""
    var ramp_rows: Dict[Int, List[Int]]
    """`Gradient._stops_key` to the rows holding ramps of that key: usually
    one; more only on a hash collision, told apart by `ramp_gradients`."""
    var ramp_gradients: List[Gradient]
    """The gradient whose ramp each row holds, in row order. Kept across
    frames, so a gradient built once in `__init__` uploads once."""
    var bound: List[UInt32]
    """What is on each image slot's texture unit right now. Kept across
    frames, since nothing else in the library binds there."""
    var batch_slots: Int
    """The image slots the batch so far samples, a bit each: a slot not
    among them may take another texture without a flush."""
    var vertices: VertexBuffer
    var clip: Int
    """The clip id the stencil holds and tests now, or 0 with the test
    off. Reset to 0 at the end of every `render`, since the next frame's
    ids name different clips."""
    var clip_depth: Int
    """How many levels of clips the stencil holds for `clip`: the value a
    pixel inside it holds, 0 with no clip."""
    var tag: Int
    """The stencil value the last stroke `_once` drew without a clip marked
    its samples with, 1 to 255; 0 when the stencil may hold anything else,
    such as a clip's levels or the last frame's tags, so the next such
    stroke clears it first."""
    var stencil_box: SIMD[DType.float32, 4]
    """The device pixels, as `(x0, y0, x1, y1)`, the stencil may hold
    anything but 0 in: what was drawn into it since its last clear, which
    clears only this box. Empty at the start of a `render`, which clears the
    whole stencil."""
    var draw_calls: Int
    """Batches flushed by the last `render`. Read by the bench example and the
    Phase 8 performance work; it costs one increment a batch."""
    var frame: Optional[_FrameTarget]
    """Where the frame is drawn before it is copied into the destination,
    sized to the frame and the sample count of the last frame. Kept
    while neither changes, which is what keeps a frame's pixels for the
    next one."""
    var asked_samples: Int
    """The sample count `frame` was asked to have. It has fewer when the
    graphics card had no room for them (`_fit_frame`)."""
    var resolved: Optional[_FrameTarget]
    """A multisampled frame resolved, single-sampled, at the frame's size,
    for a frame stretched over a larger drawable: a multisampled
    framebuffer is only copied at its own size. None while the last frame
    was neither stretched nor multisampled."""
    var drawn: Optional[UInt32]
    """The framebuffer holding the last frame at its own size, which
    `read_frame` reads: the destination, or `resolved` or `frame` when the
    frame was stretched. None before the first `render`."""
    var max_samples: Int
    """The driver's `GL_MAX_SAMPLES`, which caps the sample count."""
    var grid: Int
    """The samples along each axis of a pixel a mask built on the CPU is
    antialiased with: the CPU's at the frame's antialiasing level."""

    def __init__(out self) raises:
        self.gl = GL()
        self.program = _link(self.gl)
        self.vao = _gen_object(self.gl.gen_vertex_arrays)
        self.vbo = _gen_object(self.gl.gen_buffers)
        self.ebo = _gen_object(self.gl.gen_buffers)
        self.viewport_w = 0
        self.viewport_h = 0
        self.clip = 0
        self.clip_depth = 0
        self.tag = 0
        self.stencil_box = _EMPTY_BOX
        self.atlas = _gen_object(self.gl.gen_textures)
        self.glyphs = Dict[Int, _AtlasRect]()
        self.shelf_x = _ATLAS_PAD
        self.shelf_y = _FIRST_SHELF_Y
        self.shelf_h = 1
        self.atlas_generation = 0
        self.large_glyphs = Dict[Int, UInt32]()
        self.textures = Dict[Int, UInt32]()
        self.shadow_textures = Dict[Int, UInt32]()
        self.frame_textures = List[UInt32]()
        self.ramps = _gen_object(self.gl.gen_textures)
        self.ramp_rows = Dict[Int, List[Int]]()
        self.ramp_gradients = List[Gradient]()
        self.bound = List[UInt32](length=_IMAGE_SLOTS, fill=0)
        self.batch_slots = 0
        self.vertices = VertexBuffer()
        self.vertices.max_texture_size = self.gl.read_int(GL_MAX_TEXTURE_SIZE)
        self.draw_calls = 0
        self.frame = None
        self.asked_samples = 0
        self.resolved = None
        self.drawn = None
        self.max_samples = self.gl.read_int(GL_MAX_SAMPLES)
        self.grid = 1

        self.u_viewport = _uniform_location(self.gl, self.program, "u_viewport")
        self.u_premultiply = _uniform_location(
            self.gl, self.program, "u_premultiply"
        )
        self.state = DrawState()
        self.reference = 0
        self.applied = DrawState()
        self.applied_reference = 0
        self._setup_vertex_array()
        self._setup_atlas()
        self._setup_ramps()

        # Set once: nothing here varies per frame, and the program and VAO are
        # the only ones this process ever binds.
        self.gl.use_program(self.program)
        self.gl.bind_vertex_array(self.vao)
        self._sampler_unit("u_atlas", 0)
        for k in range(_IMAGE_SLOTS):
            self._sampler_unit(
                "u_images[" + String(k) + "]", Int32(_FIRST_IMAGE_UNIT + k)
            )
        self._sampler_unit("u_ramp", 2)

        self.gl.enable(GL_BLEND)
        # Straight (non-premultiplied) alpha, matching `_raster.blend`, so a
        # translucent fill composites identically on both backends.
        self.gl.blend_func(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
        self.gl.enable(GL_MULTISAMPLE)
        self.gl.check("initialising the GL renderer")

    def __deinit__(deinit self):
        if self.frame:
            self.frame.value().delete(self.gl)
        if self.resolved:
            self.resolved.value().delete(self.gl)
        self.gl.delete_program(self.program)
        _delete_object(self.gl.delete_buffers, self.vbo)
        _delete_object(self.gl.delete_buffers, self.ebo)
        _delete_object(self.gl.delete_vertex_arrays, self.vao)
        _delete_object(self.gl.delete_textures, self.atlas)
        _delete_object(self.gl.delete_textures, self.ramps)
        for ref entry in self.large_glyphs.items():
            _delete_object(self.gl.delete_textures, entry.value)
        for ref entry in self.textures.items():
            _delete_object(self.gl.delete_textures, entry.value)
        for ref entry in self.shadow_textures.items():
            _delete_object(self.gl.delete_textures, entry.value)

    def _setup_vertex_array(mut self):
        """Bind the VAO once and record the interleaved attribute layout.

        Nothing rebinds these per frame: a VAO remembers the pointers and the
        enables, which is the whole reason to have one.
        """
        comptime stride = Int32(_VERTEX_FLOATS * 4)
        self.gl.bind_vertex_array(self.vao)
        self.gl.bind_buffer(GL_ARRAY_BUFFER, self.vbo)
        self.gl.vertex_attrib_pointer(0, 2, GL_FLOAT, GL_FALSE, stride, 0)
        self.gl.enable_vertex_attrib_array(0)
        self.gl.vertex_attrib_pointer(1, 2, GL_FLOAT, GL_FALSE, stride, 8)
        self.gl.enable_vertex_attrib_array(1)
        # The colour's four bytes, each normalised to 0-1 as it is read.
        self.gl.vertex_attrib_pointer(
            2, 4, GL_UNSIGNED_BYTE, GL_TRUE, stride, 16
        )
        self.gl.enable_vertex_attrib_array(2)
        self.gl.vertex_attrib_pointer(3, 1, GL_FLOAT, GL_FALSE, stride, 20)
        self.gl.enable_vertex_attrib_array(3)
        self.gl.vertex_attrib_pointer(4, 4, GL_FLOAT, GL_FALSE, stride, 24)
        self.gl.enable_vertex_attrib_array(4)
        # The element buffer's binding is the VAO's, so it is bound once here.
        self.gl.bind_buffer(GL_ELEMENT_ARRAY_BUFFER, self.ebo)

    def _setup_atlas(mut self) raises:
        """A single-channel coverage atlas, allocated blank.

        `_pack` fills it a glyph at a time with `glTexSubImage2D`; allocating
        it whole up front is what lets those uploads be sub-images and what
        makes a sampler safe to read before any text is rendered. Texel (0, 0) is
        left opaque and outside the allocator's reach, so a `MODE_MASK` quad
        can sample "full coverage" without a glyph.

        Unit 0 is the atlas's for the life of the renderer: it is bound here
        and never replaced, which is what lets glyphs batch with images.
        """
        self.gl.active_texture(GL_TEXTURE0)
        self.gl.bind_texture(GL_TEXTURE_2D, self.atlas)
        # One byte per texel: the default four-byte row alignment would
        # mis-stride every upload whose width is not a multiple of four.
        self.gl.pixel_storei(GL_UNPACK_ALIGNMENT, 1)
        var blank = List[UInt8](length=ATLAS_SIZE * ATLAS_SIZE, fill=0)
        blank[0] = 255
        self.gl.tex_image_2d(
            GL_TEXTURE_2D,
            0,
            GL_R8,
            Int32(ATLAS_SIZE),
            Int32(ATLAS_SIZE),
            0,
            GL_RED,
            GL_UNSIGNED_BYTE,
            Int(blank.unsafe_ptr()),
        )
        _ = blank^
        self.gl.tex_parameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR)
        self.gl.tex_parameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
        self.gl.tex_parameteri(
            GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE
        )
        self.gl.tex_parameteri(
            GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE
        )

    def _setup_ramps(mut self) raises:
        """The gradient ramp texture, allocated blank on unit 2 for good.

        Filtered linearly along a row, which is the CPU's read between two
        ramp entries; a row is sampled at its centre, so its neighbours never
        bleed in.
        """
        self.gl.active_texture(GL_TEXTURE2)
        self.gl.bind_texture(GL_TEXTURE_2D, self.ramps)
        var blank = List[UInt8](length=_RAMP_SIZE * _RAMP_ROWS * 4, fill=0)
        self.gl.tex_image_2d(
            GL_TEXTURE_2D,
            0,
            GL_RGBA8,
            Int32(_RAMP_SIZE),
            Int32(_RAMP_ROWS),
            0,
            GL_RGBA,
            GL_UNSIGNED_BYTE,
            Int(blank.unsafe_ptr()),
        )
        _ = blank^
        self.gl.tex_parameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR)
        self.gl.tex_parameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
        self.gl.tex_parameteri(
            GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE
        )
        self.gl.tex_parameteri(
            GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE
        )

    def _fill_slot(
        mut self, c: RenderCommand, images: Dict[Int, _InternedImage]
    ) raises -> Int:
        """Where `c`'s fill gradient or image is held for the shader: the
        ramp texture row of a gradient (`_ramp_row`), the image slot of an
        image (`_bind`); -1 when `c` fills with neither, or with nothing
        visible. Either can flush the batch."""
        var fill_image = c.paint._fill_image()
        if fill_image:
            var id = fill_image.value().id
            if not c.paint._fill_visible() or id not in images:
                return -1
            return self._bind(self._texture(id, images))
        return self._ramp_row(c)

    def _ramp_row(mut self, c: RenderCommand) raises -> Int:
        """The ramp texture row holding `c`'s fill gradient's ramp, uploading
        it on first sight; -1 when `c` fills with no gradient."""
        var fill_gradient = c.paint._fill_gradient()
        if not fill_gradient or not c.paint._fill_visible():
            return -1
        ref gradient = fill_gradient.value()
        var key = gradient._stops_key()
        if key in self.ramp_rows:
            for row in self.ramp_rows[key]:
                if self.ramp_gradients[row]._same_stops(gradient):
                    return row
        if len(self.ramp_gradients) == _RAMP_ROWS:
            # Full: what is batched still reads the old rows, so draw it
            # before any is overwritten.
            self._flush()
            self.ramp_rows.clear()
            self.ramp_gradients.clear()
        var row = len(self.ramp_gradients)
        self.ramp_gradients.append(gradient)
        if key not in self.ramp_rows:
            self.ramp_rows[key] = List[Int]()
        self.ramp_rows[key].append(row)
        var texels = List[UInt8](capacity=_RAMP_SIZE * 4)
        for ref color in gradient._ramp[]:
            texels.append(color.red)
            texels.append(color.green)
            texels.append(color.blue)
            texels.append(color.alpha)
        # An upload targets whatever is bound, so name the ramps' unit.
        self.gl.active_texture(GL_TEXTURE2)
        self.gl.tex_sub_image_2d(
            GL_TEXTURE_2D,
            0,
            0,
            Int32(row),
            Int32(_RAMP_SIZE),
            1,
            GL_RGBA,
            GL_UNSIGNED_BYTE,
            _Bytes(unsafe_from_address=Int(texels.unsafe_ptr())),
        )
        _ = texels^
        return row

    def _sampler_unit(mut self, name: String, unit: Int32) raises:
        """Point one sampler uniform at a texture unit, for good."""
        var location = _uniform_location(self.gl, self.program, name)
        self.gl.uniform_1i(location, unit)

    def render(
        mut self,
        cmds: List[RenderCommand],
        clips: List[_Clip],
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
        width: Int,
        height: Int,
        scale: Float64,
        antialiasing: Antialiasing = Antialiasing.OFF,
        drawable: Optional[Tuple[Int, Int]] = None,
    ) raises:
        """Replay `cmds` as a frame of `width` x `height` pixels onto the
        current drawable, multisampled as `antialiasing` says.

        `width`/`height` are the frame's, in pixels, not the design's: the
        letterbox bars have to reach the real edge of the frame. The frame
        fills the drawable, which is `drawable` when given: a frame drawn at
        a lower `pixel_density` is smaller, and is stretched over it,
        filtered. Afterwards the destination is bound for drawing and
        reading, and `read_frame(width, height)` reads the frame at its own
        size, whether stretched or not.

        The frame is drawn into the renderer's own `_FrameTarget` and copied
        into the drawable, never straight into it: the target keeps its
        pixels for the next frame, which a window's back buffer doesn't
        after a swap, so the autoclear can be off. Multisampling is the
        target's too, resolved by that copy, so the level can change from
        one frame to the next without recreating the window, and a
        headless run's framebuffer object gets it too. The count is capped
        at the driver's maximum; below 2 the target is single-sampled.

        A new size or sample count builds a new target, transparent: the
        last frame's pixels are lost then, as a resized window's are on the
        CPU.
        """
        # The masks built on the CPU are antialiased as the CPU would draw
        # them, since multisampling doesn't reach a texture's contents.
        self.grid = antialiasing._cpu_grid()
        var destination = UInt32(self.gl.read_int(GL_DRAW_FRAMEBUFFER_BINDING))
        self._fit_frame(width, height, antialiasing)
        var count = self.frame.value().samples
        var fbo = self.frame.value().fbo
        self.gl.bind_framebuffer(GL_FRAMEBUFFER, fbo)
        self._render(cmds, clips, images, text, width, height, scale)
        var size = drawable.or_else((width, height))
        var stretched = size[0] != width or size[1] != height
        if not stretched or count == 0:
            self._drop_resolved()
        var source = fbo
        if stretched and count > 0:
            if self.resolved:
                ref target = self.resolved.value()
                if target.width != width or target.height != height:
                    self._drop_resolved()
            if not self.resolved:
                self.resolved = _FrameTarget(self.gl, width, height, 0)
            source = self.resolved.value().fbo
            self._copy(fbo, source, width, height, width, height)
        self._copy(source, destination, width, height, size[0], size[1])
        self.drawn = source if stretched else destination
        self.gl.bind_framebuffer(GL_FRAMEBUFFER, destination)

    def prepare(
        mut self, width: Int, height: Int, antialiasing: Antialiasing
    ) raises:
        """Make the framebuffer a frame of `width` x `height` pixels is drawn
        into ahead of the first `render`, which then uses it. Raises when
        the graphics card has no room for it at `antialiasing`, where
        `render` would settle for fewer samples, so a caller can find out
        before the program is built."""
        var bound = UInt32(self.gl.read_int(GL_DRAW_FRAMEBUFFER_BINDING))
        self._fit_frame(width, height, antialiasing)
        self.gl.bind_framebuffer(GL_FRAMEBUFFER, bound)
        if self.frame.value().samples < self.asked_samples:
            raise Error("the graphics card has no room for the antialiasing")
        self.gl.check("making the frame's framebuffer")

    def _fit_frame(
        mut self, width: Int, height: Int, antialiasing: Antialiasing
    ) raises:
        """Make `frame` a target of `width` x `height` pixels multisampled as
        `antialiasing` says, keeping the one there is if it was made for the
        same. A new one is left bound.

        The window can grow, or the antialiasing be raised, past what the
        graphics card has memory for while the program runs. The target then
        gets half the samples, down to none, and this raises only when even
        that doesn't fit."""
        var count = min(antialiasing._gpu_samples(), self.max_samples)
        if count < 2:
            count = 0
        if self.frame:
            ref target = self.frame.value()
            if (
                target.width == width
                and target.height == height
                and self.asked_samples == count
            ):
                return
            target.delete(self.gl)
            self.frame = None
        self.asked_samples = count
        while count > 0:
            try:
                self.frame = _FrameTarget(self.gl, width, height, count)
                return
            except:
                count = count // 2 if count > 2 else 0
        self.frame = _FrameTarget(self.gl, width, height, 0)

    def _drop_resolved(mut self):
        """Free the resolve target, which only a stretched, multisampled
        frame needs."""
        if self.resolved:
            self.resolved.value().delete(self.gl)
            self.resolved = None

    def _copy(
        self,
        source: UInt32,
        destination: UInt32,
        width: Int,
        height: Int,
        to_width: Int,
        to_height: Int,
    ) raises:
        """Copy framebuffer `source`'s `width` x `height` pixels into
        `destination`'s `to_width` x `to_height`, resolving a multisampled
        source, and filtering when the sizes differ."""
        self.gl.bind_framebuffer(GL_READ_FRAMEBUFFER, source)
        self.gl.bind_framebuffer(GL_DRAW_FRAMEBUFFER, destination)
        var stretched = to_width != width or to_height != height
        self.gl.blit_framebuffer(
            0,
            0,
            Int32(width),
            Int32(height),
            0,
            0,
            Int32(to_width),
            Int32(to_height),
            GL_COLOR_BUFFER_BIT,
            UInt32(GL_LINEAR if stretched else GL_NEAREST),
        )

    def _render(
        mut self,
        cmds: List[RenderCommand],
        clips: List[_Clip],
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
        width: Int,
        height: Int,
        scale: Float64,
    ) raises:
        """`render`'s replay, onto whatever framebuffer is bound."""
        if width != self.viewport_w or height != self.viewport_h:
            # A resize, so once in a while: everything else the render needs is
            # already set from construction.
            self.gl.viewport(0, 0, Int32(width), Int32(height))
            self.gl.uniform_2f(self.u_viewport, Float32(width), Float32(height))
            self.viewport_w = width
            self.viewport_h = height

        self.vertices.clear()
        self.draw_calls = 0
        self.tag = 0
        # The last frame's marks may be anywhere.
        self.gl.clear(GL_STENCIL_BUFFER_BIT)
        self.stencil_box = _EMPTY_BOX
        for ref c in cmds:
            # A command that covers nothing under its transform is skipped
            # before anything is set or aligned for it, as `CpuReplay._one`
            # skips it.
            if not covers_pixels(c):
                continue
            if c.clip != self.clip:
                self._apply_clip(
                    c.clip, clips, images, text, width, height, scale
                )
            # A clear is always `NORMAL`, which `_clear` sets if it draws.
            if not c.payload.isa[ClearPayload]():
                self._blend_mode(c.paint.blend_mode)
            # Aligned once, before its shadows, so they see the same shape.
            var offset = stroke_offset(c, c.transform, scale)
            if offset > 0.0:
                self._command(
                    aligned_stroke(c, offset),
                    images,
                    text,
                    width,
                    height,
                    scale,
                )
            else:
                self._command(c, images, text, width, height, scale)
        self._apply_clip(0, clips, images, text, width, height, scale)
        self._flush()
        self._apply(DrawState(), 0)
        for name in self.frame_textures:
            self._delete_texture(name)
        self.frame_textures.clear()

    def _command(
        mut self,
        c: RenderCommand,
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
        width: Int,
        height: Int,
        scale: Float64,
    ) raises:
        """Emit one command with its shadows, its stroke already aligned. The
        blend state and clip are already set."""
        # The shadow shares the command's blend mode, so it joins the
        # same batch; an image's samples the image's own texture.
        if casts_outer_shadow(c):
            var sh = shadow_command(c, scale)
            var blur = shadow_blur_px(c, sh.transform, scale)
            if blur == 0:
                self._one(sh, images, text, width, height, scale)
            elif blurs_analytically(sh):
                emit_blurred_shadow(self.vertices, sh, scale)
            elif c.payload.isa[TextPayload]():
                self._text(sh, text, scale, blur)
            elif c.payload.isa[ImagePayload]():
                self._image_shadow(sh, images, scale, blur)
            elif is_lowered(sh):
                self._mask_shadow(
                    shape_shadow_mask(sh, sh.transform, scale, blur),
                    c.paint.shadow_color,
                )
        # Text and images are drawn with their inset shadow mixed in, as the
        # CPU builds them, in place of the command; see `_inset.mojo`.
        var inset = casts_inset_shadow(c)
        if inset and (
            c.payload.isa[TextPayload]() or c.payload.isa[ImagePayload]()
        ):
            self._layer(
                inset_layer(
                    c,
                    c.transform,
                    shadow_transform(c, scale),
                    scale,
                    self.grid,
                    text,
                    images,
                )
            )
            return
        self._one(c, images, text, width, height, scale)
        # Over the command, inside it, sample by sample: a rectangle's or a
        # circle's as solid-mode geometry, which batches with anything, and
        # every other kind's as its interior again, through the CPU's mask
        # of what the silhouette leaves uncovered.
        if inset:
            if insets_analytically(c):
                emit_inset_shadow(self.vertices, c, scale)
                return
            var uncovered = inset_uncovered(
                c, c.transform, shadow_transform(c, scale), scale, self.grid
            )
            if uncovered:
                ref placed = uncovered.value()
                var slot = self._frame_texture(placed.mask)
                emit_masked_pieces(
                    self.vertices,
                    interior_pieces(c, c.transform, scale),
                    c.paint.shadow_color,
                    Float64(placed.x),
                    Float64(placed.y),
                    Float64(placed.mask.width),
                    Float64(placed.mask.height),
                    slot,
                )

    def _one(
        mut self,
        c: RenderCommand,
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
        width: Int,
        height: Int,
        scale: Float64,
    ) raises:
        """Emit one command's geometry. The blend state is already set."""
        if c.payload.isa[FilterPayload]():
            self._filter(c, width, height)
            return
        # Text, images, and lines carry the style's shader but have no fill.
        if c.paint._fill_shader() and (
            c.is_region() or c.payload.isa[ClearPayload]()
        ):
            self._shader_fill(c, images, text, width, height, scale)
            return
        # A fill gradient's ramp row, or a fill image's slot, is looked up
        # before its command emits anything: claiming either can flush the
        # batch.
        if c.payload.isa[ClearPayload]():
            if c.paint.fill_source:
                # Before the slot is claimed: changing the mode can flush,
                # and the new batch wouldn't hold the slot.
                self._blend_mode(BlendMode.NORMAL)
                var row = self._fill_slot(c, images)
                self._clear_shaded(c, row, width, height)
            else:
                self._clear(c.paint.fill_color, width, height, c.clip != 0)
        elif c.payload.isa[RectPayload]() and not c.paint._stroke_dashed():
            var row = self._fill_slot(c, images)
            emit_rect(self.vertices, c, scale, row)
        elif c.payload.isa[CirclePayload]() and not c.paint._stroke_dashed():
            var row = self._fill_slot(c, images)
            emit_circle(self.vertices, c, scale, row)
        elif is_plain_triangle(c):
            var row = self._fill_slot(c, images)
            emit_plain_triangle(self.vertices, c, row)
        elif is_lowered(c):
            # Lowered before the fill's slot is claimed, which can flush, and
            # claimed only for a fill there is.
            var pieces = shape_pieces(c, c.transform, scale)
            var row = self._fill_slot(c, images) if pieces.has_fill() else -1
            if strokes_over_itself(c):
                self._once(c, pieces, row)
            else:
                emit_pieces(self.vertices, c, pieces, row)
        elif c.payload.isa[ImagePayload]():
            self._image(c, images, scale)
        elif c.payload.isa[TextPayload]():
            self._text(c, text, scale)
        elif c.payload.isa[LetterboxPayload]():
            # Bars are solid, but they must land over whatever texture is
            # bound, so no rebind here: `MODE_SOLID` never samples.
            emit_letterbox(self.vertices, c, width, height)

    def _shader_fill(
        mut self,
        c: RenderCommand,
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
        width: Int,
        height: Int,
        scale: Float64,
    ) raises:
        """A region or a clear whose fill is a program's shader, which only
        the CPU can run: its fill emitted as a white one, inset to its
        stroke's inner edge as any fill is, the CPU's colours for the
        fill's device box uploaded as a texture for this frame, and the
        fill's vertices turned to sample it (`MODE_TEXTURE`), one texel a
        device pixel. Its stroke follows, drawn as usual around the fill."""
        if c.paint._fill_visible():
            var fill = c.copy()
            fill.paint.fill_source = None
            fill.paint.fill_color = Color.WHITE
            # The texture goes on a slot the batch doesn't sample yet, and
            # binding it must not flush the fill's vertices before they are
            # turned: so a slot is freed now, if none is, before they exist.
            if self.batch_slots == (1 << _IMAGE_SLOTS) - 1:
                self._flush()
            var first = self.vertices.count()
            if c.payload.isa[ClearPayload]():
                self._blend_mode(BlendMode.NORMAL)
                var w = Float64(width)
                var h = Float64(height)
                self.vertices.quad(0.0, 0.0, w, 0.0, w, h, 0.0, h, Color.WHITE)
            else:
                emit_fill(self.vertices, fill, scale)
            self._shade_vertices(c, first, width, height)
        if c.payload.isa[ClearPayload]():
            return
        var rest = c.copy()
        rest.paint.fill_enabled = False
        rest.paint.fill_source = None
        self._one(rest, images, text, width, height, scale)

    def _filter(mut self, c: RenderCommand, width: Int, height: Int) raises:
        """A filter: everything batched so far drawn, the frame target read
        back (resolved first when multisampled) as the shader's source, the
        CPU's colours for the whole frame uploaded as a texture for this
        frame, and drawn over the frame as one quad with blending off, so
        each pixel the clip keeps is replaced rather than composited over.
        The read stalls the GPU until everything before it is drawn."""
        self._flush()
        var fbo = UInt32(self.gl.read_int(GL_DRAW_FRAMEBUFFER_BINDING))
        var read = UInt32(self.gl.read_int(GL_READ_FRAMEBUFFER_BINDING))
        var resolved = Optional[_FrameTarget]()
        var source_fbo = fbo
        if self.frame and self.frame.value().samples > 0:
            # A multisampled framebuffer can't be read, only resolved.
            resolved = _FrameTarget(self.gl, width, height, 0)
            source_fbo = resolved.value().fbo
            self._copy(fbo, source_fbo, width, height, width, height)
        self.gl.bind_framebuffer(GL_READ_FRAMEBUFFER, source_fbo)
        var pixels = self.read_bound(width, height)
        self.gl.bind_framebuffer(GL_READ_FRAMEBUFFER, read)
        self.gl.bind_framebuffer(GL_DRAW_FRAMEBUFFER, fbo)
        if resolved:
            resolved.value().delete(self.gl)
        var placed = placed_shader(c, c.transform)
        placed.source = _Source(
            pixels.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
            width,
            height,
            c.transform,
        )
        var rgba = shade_rect(placed, 0, 0, width, height)
        _ = pixels^
        var before = self.state
        self._draw_with(before.replacing(), self.reference)
        var slot = self._frame_texture(rgba, width, height)
        _ = rgba^
        emit_silhouette_mask(
            self.vertices,
            0.0,
            0.0,
            Float64(width),
            Float64(height),
            Color.WHITE,
            MODE_TEXTURE,
            slot,
        )
        self._draw_with(before, self.reference)

    def _shade_vertices(
        mut self, c: RenderCommand, first: Int, width: Int, height: Int
    ) raises:
        """Turn the white fill vertices from `first` on into ones sampling
        `c`'s shader, shaded by the CPU over the device box they cover,
        clamped to the `width` x `height` framebuffer."""
        var count = self.vertices.count()
        if count <= first:
            return
        var lo_x = Float64.MAX
        var lo_y = Float64.MAX
        var hi_x = -Float64.MAX
        var hi_y = -Float64.MAX
        for i in range(first, count):
            var at = i * _VERTEX_FLOATS
            var x = Float64(self.vertices.data[at])
            var y = Float64(self.vertices.data[at + 1])
            lo_x = min(lo_x, x)
            hi_x = max(hi_x, x)
            lo_y = min(lo_y, y)
            hi_y = max(hi_y, y)
        var x0 = max(Int(floor(lo_x)), 0)
        var y0 = max(Int(floor(lo_y)), 0)
        var x1 = min(Int(ceil(hi_x)), width)
        var y1 = min(Int(ceil(hi_y)), height)
        if x1 <= x0 or y1 <= y0:
            # Off the framebuffer: the white vertices draw nothing there.
            return
        var w = x1 - x0
        var h = y1 - y0
        var rgba = shade_rect(placed_shader(c, c.transform), x0, y0, w, h)
        var slot = self._frame_texture(rgba, w, h)
        _ = rgba^
        debug_assert(
            self.vertices.count() == count,
            "binding a shader fill's texture flushed its vertices",
        )
        for i in range(first, count):
            var at = i * _VERTEX_FLOATS
            var x = Float64(self.vertices.data[at])
            var y = Float64(self.vertices.data[at + 1])
            self.vertices.data[at + 2] = Float32((x - Float64(x0)) / Float64(w))
            self.vertices.data[at + 3] = Float32((y - Float64(y0)) / Float64(h))
            self.vertices.data[at + _MODE] = MODE_TEXTURE
            self.vertices.data[at + _SHAPE] = Float32(slot)

    def read_frame(mut self, width: Int, height: Int) raises -> List[UInt8]:
        """Read the last frame `render` drew back as `width` x `height` RGBA
        bytes, at the frame's own size even when it was stretched over the
        drawable; the bound read framebuffer before any `render`, which is
        left bound as it was.

        Rows come back top-down, matching every `Surface` in this library;
        `glReadPixels` hands them over bottom-up, so they are flipped here.

        A readback stalls the pipeline: the driver has to finish everything
        queued before it can answer. That is the whole reason this is not on
        the per-frame path: once, on a keypress, it costs one frame's
        latency, which is a different regime from reading every frame back.
        """
        var bound = UInt32(self.gl.read_int(GL_READ_FRAMEBUFFER_BINDING))
        if self.drawn:
            self.gl.bind_framebuffer(GL_READ_FRAMEBUFFER, self.drawn.value())
        var out = self.read_bound(width, height)
        self.gl.bind_framebuffer(GL_READ_FRAMEBUFFER, bound)
        return out^

    def read_kept_frame(
        mut self, width: Int, height: Int
    ) raises -> Optional[List[UInt8]]:
        """The pixels the next `width` x `height` frame starts from with the
        autoclear off, as top-down RGBA bytes: the frame target's, resolved
        when it is multisampled. `None` when the target has another size or
        there is none yet, since the next frame then starts transparent.

        Read between frames, while a program's `update` runs: the window's
        back buffer holds nothing defined after a swap, so `read_frame`'s
        framebuffer may not be the frame any more, but the target is.
        """
        if not self.frame:
            return None
        ref target = self.frame.value()
        if target.width != width or target.height != height:
            return None
        var read = UInt32(self.gl.read_int(GL_READ_FRAMEBUFFER_BINDING))
        var draw = UInt32(self.gl.read_int(GL_DRAW_FRAMEBUFFER_BINDING))
        var resolved = Optional[_FrameTarget]()
        var source = target.fbo
        if target.samples > 0:
            # A multisampled framebuffer can't be read, only resolved.
            resolved = _FrameTarget(self.gl, width, height, 0)
            source = resolved.value().fbo
            self._copy(target.fbo, source, width, height, width, height)
        self.gl.bind_framebuffer(GL_READ_FRAMEBUFFER, source)
        var out = self.read_bound(width, height)
        self.gl.bind_framebuffer(GL_READ_FRAMEBUFFER, read)
        self.gl.bind_framebuffer(GL_DRAW_FRAMEBUFFER, draw)
        if resolved:
            resolved.value().delete(self.gl)
        return out^

    def read_bound(self, width: Int, height: Int) raises -> List[UInt8]:
        """Read the bound read framebuffer back as `width` x `height` RGBA
        bytes, top-down, whatever `render` last drew into."""
        var flipped = List[UInt8](length=width * height * 4, fill=0)
        self.gl.pixel_storei(GL_PACK_ALIGNMENT, 1)
        self.gl.read_pixels(
            0,
            0,
            Int32(width),
            Int32(height),
            GL_RGBA,
            GL_UNSIGNED_BYTE,
            _Bytes(unsafe_from_address=Int(flipped.unsafe_ptr())),
        )
        self.gl.check("reading the frame back")

        var out = List[UInt8](length=width * height * 4, fill=0)
        var row = width * 4
        for y in range(height):
            var src = (height - 1 - y) * row
            var dst = y * row
            unsafe_memcpy(
                dest=out.unsafe_ptr().unsafe_offset(dst),
                src=flipped.unsafe_ptr().unsafe_offset(src),
                count=row,
            )
        _ = flipped^
        return out^

    def _text(
        mut self,
        c: RenderCommand,
        mut text: TextRenderer,
        scale: Float64,
        blur: Int = 0,
    ) raises:
        """A `TextPayload`, laid out by the same function the CPU replay uses.

        A blurred shadow's glyphs are just other keys to `layout`, packed into
        the same atlas beside the sharp ones, so they cost no draw call.
        """
        ref text_style = c.payload[TextPayload].style[]
        if text_style.text_color.alpha == 0:
            return
        if text.atlas_generation != self.atlas_generation:
            # The renderer handed its font slots out afresh, so the packed
            # masks may belong to a face a key no longer names: start over,
            # once what is batched has drawn from them.
            self._flush()
            self._reset_atlas()
            self._drop_large_glyphs()
            self.atlas_generation = text.atlas_generation
        var m = c.transform
        var sf = pixel_scale(m, scale)
        # Upright, only the anchor is mapped and the layout happens in pixel
        # space; otherwise the upright layout around the origin is mapped
        # corner by corner, as the CPU replay maps it.
        var upright = text_upright(m)
        ref anchor = c.payload[TextPayload].position
        var glyphs = glyph_transform(m, anchor.x, anchor.y, sf)
        var p = m._apply_xy(anchor.x, anchor.y)
        if not upright:
            p = (0.0, 0.0)
        var placed = text.layout(
            c.payload[TextPayload].text,
            p[0],
            p[1],
            text_style,
            sf,
            blur,
            c.payload[TextPayload].wrap_pixels(sf),
        )
        if len(placed) == 0:
            return
        comptime inv = 1.0 / Float64(ATLAS_SIZE)
        for ref g in placed:
            if not _fits_atlas(g):
                self._large_glyph(
                    g, text, glyphs, upright, text_style.text_color
                )
                continue
            var r = self._pack(g, text)
            var u0 = Float64(r.x) * inv
            var v0 = Float64(r.y) * inv
            var u1 = Float64(r.x + r.w) * inv
            var v1 = Float64(r.y + r.h) * inv
            if upright:
                emit_glyph(
                    self.vertices,
                    Float64(g.x),
                    Float64(g.y),
                    Float64(g.width),
                    Float64(g.height),
                    u0,
                    v0,
                    u1,
                    v1,
                    text_style.text_color,
                )
            else:
                # Half a texel into the gutter all round: the CPU's bilinear
                # read reaches as far, and the gutter's centre is blank.
                comptime half = 0.5 * inv
                emit_mapped_glyph(
                    self.vertices,
                    glyphs,
                    Float64(g.x) - 0.5,
                    Float64(g.y) - 0.5,
                    Float64(g.width) + 1.0,
                    Float64(g.height) + 1.0,
                    u0 - half,
                    v0 - half,
                    u1 + half,
                    v1 + half,
                    text_style.text_color,
                )

    def _fits(self, g: PlacedGlyph) -> Bool:
        """Whether `g` fits in the atlas's free space, on the current shelf
        or a new one below it."""
        var y = self.shelf_y
        if self.shelf_x + g.width + _ATLAS_PAD > ATLAS_SIZE:
            y += self.shelf_h + _ATLAS_PAD
        return y + g.height + _ATLAS_PAD <= ATLAS_SIZE

    def _reset_atlas(mut self) raises:
        """Empty the atlas: every texel blank again but the opaque one at
        `(0, 0)`, so a glyph packed where an old one was keeps the blank
        gutter its bilinear reads rely on, and no glyph packed."""
        self.glyphs.clear()
        self.shelf_x = _ATLAS_PAD
        self.shelf_y = _FIRST_SHELF_Y
        self.shelf_h = 1
        var blank = List[UInt8](length=ATLAS_SIZE * ATLAS_SIZE, fill=0)
        blank[0] = 255
        self.gl.active_texture(GL_TEXTURE0)
        self.gl.pixel_storei(GL_UNPACK_ALIGNMENT, 1)
        self.gl.tex_sub_image_2d(
            GL_TEXTURE_2D,
            0,
            0,
            0,
            Int32(ATLAS_SIZE),
            Int32(ATLAS_SIZE),
            GL_RED,
            GL_UNSIGNED_BYTE,
            _Bytes(unsafe_from_address=Int(blank.unsafe_ptr())),
        )
        _ = blank^

    def _pack(
        mut self, g: PlacedGlyph, mut text: TextRenderer
    ) raises -> _AtlasRect:
        """The rect in the atlas of a glyph that fits it (`_fits_atlas`),
        uploading its mask on first sight."""
        if g.key in self.glyphs:
            return self.glyphs[g.key]
        if not self._fits(g):
            # Full: the glyphs packed so far are drawn, and the atlas starts
            # over, keeping what is still in use by packing it again. A
            # blurred text shadow fills it fastest, since every blur gives
            # every glyph a mask of its own.
            self._flush()
            self._reset_atlas()
        if self.shelf_x + g.width + _ATLAS_PAD > ATLAS_SIZE:
            self.shelf_x = _ATLAS_PAD
            self.shelf_y += self.shelf_h + _ATLAS_PAD
            self.shelf_h = 1
        var rect = _AtlasRect(self.shelf_x, self.shelf_y, g.width, g.height)
        self.shelf_x += g.width + _ATLAS_PAD
        self.shelf_h = max(self.shelf_h, g.height)

        # An upload targets whatever is bound, so name the atlas's unit; a
        # texture may well be current on the upload unit.
        ref mask = text.glyph_mask(g.key)
        self.gl.active_texture(GL_TEXTURE0)
        self.gl.pixel_storei(GL_UNPACK_ALIGNMENT, 1)
        self.gl.tex_sub_image_2d(
            GL_TEXTURE_2D,
            0,
            Int32(rect.x),
            Int32(rect.y),
            Int32(rect.w),
            Int32(rect.h),
            GL_RED,
            GL_UNSIGNED_BYTE,
            _Bytes(unsafe_from_address=Int(mask.unsafe_ptr())),
        )
        self.glyphs[g.key] = rect
        return rect

    def _large_glyph(
        mut self,
        g: PlacedGlyph,
        mut text: TextRenderer,
        glyphs: Transform,
        upright: Bool,
        color: Color,
    ) raises:
        """Draw a glyph too large for the atlas from a texture of its own,
        uploaded on first sight. `glyphs` maps the glyph's rect onto the
        device unless the text is `upright`."""
        # A blank texel all round, as in the atlas, so a turned glyph's
        # bilinear reads fade out at its edges.
        var width = g.width + 2
        var height = g.height + 2
        if g.key not in self.large_glyphs:
            if len(self.large_glyphs) >= _LARGE_GLYPH_LIMIT:
                # The batch so far may sample a glyph about to be deleted.
                self._flush()
                self._drop_large_glyphs()
            ref mask = text.glyph_mask(g.key)
            var padded = List[UInt8](length=width * height, fill=0)
            for row in range(g.height):
                unsafe_memcpy(
                    dest=padded.unsafe_ptr().unsafe_offset(
                        (row + 1) * width + 1
                    ),
                    src=mask.unsafe_ptr().unsafe_offset(row * g.width),
                    count=g.width,
                )
            self.large_glyphs[g.key] = self._upload(
                width,
                height,
                Int(padded.unsafe_ptr()),
                GL_LINEAR,
                alpha_only=True,
            )
            _ = padded^
        var slot = self._bind(self.large_glyphs[g.key])
        if upright:
            emit_silhouette_mask(
                self.vertices,
                Float64(g.x - 1),
                Float64(g.y - 1),
                Float64(width),
                Float64(height),
                color,
                slot=slot,
                whole=True,
            )
            return
        # Half a texel into the blank all round, as `_text` draws one from
        # the atlas.
        var u = 0.5 / Float64(width)
        var v = 0.5 / Float64(height)
        emit_mapped_glyph(
            self.vertices,
            glyphs,
            Float64(g.x) - 0.5,
            Float64(g.y) - 0.5,
            Float64(g.width) + 1.0,
            Float64(g.height) + 1.0,
            u,
            v,
            1.0 - u,
            1.0 - v,
            color,
            MODE_SILHOUETTE,
            slot,
        )

    def _drop_large_glyphs(mut self):
        """Delete every large glyph's texture. The batch must not sample
        them: call it after a flush."""
        for ref entry in self.large_glyphs.items():
            _delete_object(self.gl.delete_textures, entry.value)
            for k in range(_IMAGE_SLOTS):
                if self.bound[k] == entry.value:
                    self.bound[k] = 0
        self.large_glyphs.clear()

    def _bind(mut self, name: UInt32) raises -> Int:
        """The image slot `name` is on, putting it on one the batch so far
        doesn't sample if it is on none, and flushing first only if the
        batch samples every slot."""
        for k in range(_IMAGE_SLOTS):
            if self.bound[k] == name:
                self.batch_slots |= 1 << k
                return k
        var slot = -1
        for k in range(_IMAGE_SLOTS):
            if not (self.batch_slots >> k) & 1:
                slot = k
                break
        if slot < 0:
            self._flush()
            slot = 0
        self.gl.active_texture(GL_TEXTURE0 + UInt32(_FIRST_IMAGE_UNIT + slot))
        self.gl.bind_texture(GL_TEXTURE_2D, name)
        self.bound[slot] = name
        self.batch_slots |= 1 << slot
        return slot

    def _delete_texture(mut self, name: UInt32):
        """Delete texture `name`, no longer on any slot. The batch must not
        sample it: delete it after a flush."""
        _delete_object(self.gl.delete_textures, name)
        for k in range(_IMAGE_SLOTS):
            if self.bound[k] == name:
                self.bound[k] = 0

    def _image(
        mut self,
        c: RenderCommand,
        images: Dict[Int, _InternedImage],
        scale: Float64,
    ) raises:
        var id = c.payload[ImagePayload].image
        if id not in images:
            return
        var slot = self._bind(self._texture(id, images))
        emit_image(self.vertices, c, scale, slot=slot)

    def _texture(
        mut self, id: Int, images: Dict[Int, _InternedImage]
    ) raises -> UInt32:
        """The GL texture for a backend image id, uploaded on first use."""
        if id in self.textures:
            return self.textures[id]
        ref img = images[id]
        var name = self._upload(
            img.width, img.height, Int(img.pixels[].unsafe_ptr()), GL_LINEAR
        )
        self.textures[id] = name
        return name

    def forget_images(mut self, ids: List[Int]) raises:
        """Delete the textures of backend images the cache has dropped."""
        for id in ids:
            if id in self.textures:
                self._delete_texture(self.textures[id])
                _ = self.textures.pop(id)

    def _image_shadow(
        mut self,
        c: RenderCommand,
        images: Dict[Int, _InternedImage],
        scale: Float64,
        blur: Int,
    ) raises:
        """The silhouette command `c` blurred by `blur` device pixels: the
        CPU replay's mask, uploaded once and drawn over `_image`'s rect
        grown by the blur's reach, or, under a transform that turns the
        image, built for it this frame, as a Bézier's is."""
        ref image = c.payload[ImagePayload]
        if image.image not in images:
            return
        if not upright(c.transform):
            self._mask_shadow(
                image_shadow_mask(
                    c,
                    c.transform,
                    images[image.image].pixels[].unsafe_ptr(),
                    blur,
                ),
                c.paint.fill_color,
            )
            return
        var r = upright_rect(
            c.transform, image.center.x, image.center.y, image.w, image.h
        )
        var dw = r.width
        var dh = r.height
        var sigma = Float64(blur) / 2.0
        var key = shadow_mask_key(image.image, dw, dh, blur)
        if key not in self.shadow_textures:
            if len(self.shadow_textures) >= SHADOW_MASK_LIMIT:
                # The batch so far may sample a mask about to be deleted.
                self._flush()
                for ref entry in self.shadow_textures.items():
                    self._delete_texture(entry.value)
                self.shadow_textures.clear()
            ref img = images[image.image]
            var mask = blur_image_alpha(
                img.pixels[].unsafe_ptr(), img.width, img.height, dw, dh, sigma
            )
            # White with the mask in alpha: `MODE_SILHOUETTE` reads only
            # alpha, and RGBA keeps every texture on the image slots alike.
            var rgba = List[UInt8](
                length=mask.width * mask.height * 4, fill=255
            )
            for i in range(mask.width * mask.height):
                rgba[i * 4 + 3] = mask.pixels[i]
            # Texels land one-to-one on device pixels, so nearest sampling
            # reads each exactly, as `blit_alpha` does.
            var name = self._upload(
                mask.width, mask.height, Int(rgba.unsafe_ptr()), GL_NEAREST
            )
            _ = rgba^
            self.shadow_textures[key] = name
        var slot = self._bind(self.shadow_textures[key])
        emit_image(self.vertices, c, scale, blur_reach(sigma), slot)

    def _mask_shadow(mut self, placed: PlacedMask, color: Color) raises:
        """A shadow built as a mask: a blurred curve's, sector's, or
        polygon's. The CPU replay's mask, uploaded for this frame only and
        drawn as one quad where the CPU blits it."""
        ref mask = placed.mask
        if mask.width == 0 or mask.height == 0:
            return
        var slot = self._frame_texture(mask)
        emit_silhouette_mask(
            self.vertices,
            Float64(placed.x),
            Float64(placed.y),
            Float64(mask.width),
            Float64(mask.height),
            color,
            slot=slot,
        )

    def _layer(mut self, layer: PlacedSurface) raises:
        """A command drawn on the CPU with its inset shadow mixed in,
        uploaded for this frame only and drawn one texel a pixel where the
        CPU blits it."""
        ref pixels = layer.pixels
        if pixels.width == 0 or pixels.height == 0:
            return
        var slot = self._frame_texture(pixels.data, pixels.width, pixels.height)
        emit_silhouette_mask(
            self.vertices,
            Float64(layer.x),
            Float64(layer.y),
            Float64(pixels.width),
            Float64(pixels.height),
            Color.WHITE,
            MODE_TEXTURE,
            slot,
        )

    def _frame_texture(mut self, mask: BlurredMask) raises -> Int:
        """`mask` as a texture on an image slot for this frame only, and
        that slot. It is uploaded one byte a texel and read as white with
        the mask in alpha, so `MODE_SILHOUETTE` reads it."""
        var name = self._upload(
            mask.width,
            mask.height,
            Int(mask.pixels.unsafe_ptr()),
            GL_NEAREST,
            alpha_only=True,
        )
        self.frame_textures.append(name)
        return self._bind(name)

    def _frame_texture(
        mut self, rgba: List[UInt8], width: Int, height: Int
    ) raises -> Int:
        """The `width` x `height` RGBA pixels `rgba` as a texture on an
        image slot, and that slot; the texture is deleted after the frame's
        final flush. Texels land one-to-one on device pixels, so nearest
        sampling reads each exactly."""
        var name = self._upload(
            width, height, Int(rgba.unsafe_ptr()), GL_NEAREST
        )
        self.frame_textures.append(name)
        return self._bind(name)

    def _upload(
        mut self,
        width: Int,
        height: Int,
        pixels: Int,
        filter: Int32,
        alpha_only: Bool = False,
    ) raises -> UInt32:
        """A new RGBA texture of the `width` x `height` pixels at address
        `pixels`, uploaded on `_UPLOAD_UNIT`, which no batch samples, so
        nothing need be flushed first; `_bind` puts it on an image slot.
        With `alpha_only`, `pixels` holds one byte a texel, read as white
        with that byte in alpha: a quarter of the upload.

        Pixels wider or taller than the graphics card's largest texture are
        shrunk to it (`_texture_size.mojo`)."""
        var limit = self.vertices.max_texture_size
        var held_width = texture_size(width, limit)
        var held_height = texture_size(height, limit)
        if held_width < width or held_height < height:
            var smaller = shrunk(
                _Bytes(unsafe_from_address=pixels),
                width,
                height,
                1 if alpha_only else 4,
                held_width,
                held_height,
            )
            var held = self._upload(
                held_width,
                held_height,
                Int(smaller.unsafe_ptr()),
                filter,
                alpha_only,
            )
            _ = smaller^
            return held
        var name = _gen_object(self.gl.gen_textures)
        self.gl.active_texture(GL_TEXTURE0 + UInt32(_UPLOAD_UNIT))
        self.gl.bind_texture(GL_TEXTURE_2D, name)
        self.gl.pixel_storei(GL_UNPACK_ALIGNMENT, 1)
        self.gl.tex_image_2d(
            GL_TEXTURE_2D,
            0,
            GL_R8 if alpha_only else GL_RGBA8,
            Int32(width),
            Int32(height),
            0,
            GL_RED if alpha_only else GL_RGBA,
            GL_UNSIGNED_BYTE,
            pixels,
        )
        if alpha_only:
            var one = Int32(GL_ONE)
            self.gl.tex_parameteri(GL_TEXTURE_2D, GL_TEXTURE_SWIZZLE_R, one)
            self.gl.tex_parameteri(GL_TEXTURE_2D, GL_TEXTURE_SWIZZLE_G, one)
            self.gl.tex_parameteri(GL_TEXTURE_2D, GL_TEXTURE_SWIZZLE_B, one)
            self.gl.tex_parameteri(
                GL_TEXTURE_2D, GL_TEXTURE_SWIZZLE_A, Int32(GL_RED)
            )
        self.gl.tex_parameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, filter)
        self.gl.tex_parameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, filter)
        self.gl.tex_parameteri(
            GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE
        )
        self.gl.tex_parameteri(
            GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE
        )
        return name

    def _clear(
        mut self, color: Color, width: Int, height: Int, clipped: Bool
    ) raises:
        """A `ClearPayload`, composited the way the CPU replay composites it.

        Only the frame's first clear can be a `glClear`, which wipes what is
        there and ignores the stencil test. After anything is drawn, or under
        a clip, an opaque clear is a quad like a translucent one."""
        if color.alpha == 0:
            return
        if (
            color.alpha == 255
            and not clipped
            and self.draw_calls == 0
            and self.vertices.index_count() == 0
        ):
            self.gl.clear_color(
                Float32(Int(color.red)) / 255.0,
                Float32(Int(color.green)) / 255.0,
                Float32(Int(color.blue)) / 255.0,
                1.0,
            )
            self.gl.clear(GL_COLOR_BUFFER_BIT)
            return
        self._blend_mode(BlendMode.NORMAL)
        var w = Float64(width)
        var h = Float64(height)
        self.vertices.quad(0.0, 0.0, w, 0.0, w, h, 0.0, h, color)

    def _clear_shaded(
        mut self, c: RenderCommand, row: Int, width: Int, height: Int
    ) raises:
        """A gradient or image `ClearPayload`: one framebuffer-sized quad,
        shaded like a gradient or image fill, `row` the fill's slot
        (`_fill_slot`), claimed with the blend mode already `NORMAL`. Never a
        `glClear`, which takes one colour, but an
        opaque gradient composited over the frame replaces it all the same,
        and it batches with what is around it."""
        var w = Float64(width)
        var h = Float64(height)
        var first = self.vertices.count()
        self.vertices.quad(0.0, 0.0, w, 0.0, w, h, 0.0, h, Color.TRANSPARENT)
        _shade_fill(self.vertices, first, c, row)

    def _apply_clip(
        mut self,
        id: Int,
        clips: List[_Clip],
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
        width: Int,
        height: Int,
        scale: Float64,
    ) raises:
        """Make the stencil hold clip `id` and test every later draw
        against it.

        The stencil counts levels: the chain is drawn outermost first, level
        `d` raising exactly the pixels at `d - 1` its region covers, so a
        pixel ends at the chain's depth only if every level kept it. An
        inverted level raises everything at `d - 1`, then lowers its region
        again. Nothing is painted throughout; each region is drawn by `_one`,
        so its pixels are the ones the shape would paint.
        """
        self.clip = id
        self.clip_depth = 0
        self.tag = 0
        if id == 0:
            self._draw_with(self.state.using(StencilUse.NONE), 0)
            return
        var chain = List[Int]()
        var at = id
        while at != 0:
            chain.append(at)
            at = clips[at - 1].parent
        self._clear_stencil()
        for depth in range(1, len(chain) + 1):
            ref level = clips[chain[len(chain) - depth] - 1]
            self._draw_with(self.state.using(StencilUse.RAISE), depth - 1)
            if level.invert:
                var w = Float64(width)
                var h = Float64(height)
                self.vertices.quad(0.0, 0.0, w, 0.0, w, h, 0.0, h, Color.WHITE)
                self._draw_with(self.state.using(StencilUse.LOWER), depth)
            # A region whose transform can't be undone covers nothing, as
            # `CpuReplay._one` skips it for the CPU's clip rows.
            if covers_pixels(level.region):
                self._one(level.region, images, text, width, height, scale)
        self.clip_depth = len(chain)
        self._draw_with(self.state.using(StencilUse.INSIDE), self.clip_depth)

    def _once(mut self, c: RenderCommand, pieces: Pieces, row: Int) raises:
        """Emit `c`'s pieces so that each sample is painted once, however
        they overlap: a stroke that overlaps itself (`strokes_over_itself`).

        The stencil's top bit marks what the command has painted: drawn in
        a batch of its own, a piece paints only samples inside the clip and
        not yet marked, and marks them. The marks are cleared after, leaving
        the clip's levels in the low bits as they were.

        Without a clip, the stencil holds nothing else, so each such stroke
        marks its samples with a value of its own instead (`tag`), and
        paints only samples that don't hold it yet. The marks then need no
        clearing after each stroke, which cost a clear of the whole
        stencil: only once every 255 strokes, when the values run out.
        """
        var before = self.state
        if self.clip == 0:
            if self.tag == 0 or self.tag == 255:
                self._clear_stencil()
                self.tag = 0
            self.tag += 1
            self._draw_with(before.using(StencilUse.TAG), self.tag)
            emit_pieces(self.vertices, c, pieces, row)
            self._draw_with(before, 0)
            return
        debug_assert(
            self.clip_depth < PAINTED,
            "the clip is nested too deeply to leave the stencil's top bit",
            " free",
        )
        self._draw_with(before.using(StencilUse.PAINT_ONCE), self.clip_depth)
        emit_pieces(self.vertices, c, pieces, row)
        # The batch holds this command's vertices alone: the state is new.
        self._clear_stencil_in(self.vertices.bounds(), StencilUse.CLEAR_MARKS)
        self._draw_with(before, self.clip_depth)

    def _clear_stencil(mut self) raises:
        """Clear the stencil wherever it may hold anything (`stencil_box`),
        and note that it holds nothing."""
        # What is batched may write into it, and grows the box once drawn.
        self._flush()
        self._clear_stencil_in(self.stencil_box, StencilUse.CLEAR)
        self.stencil_box = _EMPTY_BOX

    def _clear_stencil_in(
        mut self, box: SIMD[DType.float32, 4], use: StencilUse
    ) raises:
        """Clear what `use` clears of the stencil over the device pixels
        `(x0, y0, x1, y1)` `box` touches, and a pixel round them, leaving
        `state` with that use. A clear of the whole stencil, at a clip change
        or a stroke that overlaps itself, measured as a fifth of a frame of
        many small clips."""
        if box[0] > box[2] or box[1] > box[3]:
            return
        var x0 = max(floor(box[0]) - 1, 0)
        var y0 = max(floor(box[1]) - 1, 0)
        var x1 = min(ceil(box[2]) + 1, Float32(self.viewport_w))
        var y1 = min(ceil(box[3]) + 1, Float32(self.viewport_h))
        if x0 >= x1 or y0 >= y1:
            return
        self._draw_with(self.state.using(use), 0)
        var left = Float64(x0)
        var top = Float64(y0)
        var right = Float64(x1)
        var bottom = Float64(y1)
        self.vertices.quad(
            left, top, right, top, right, bottom, left, bottom, Color.WHITE
        )

    def _blend_mode(mut self, mode: BlendMode) raises:
        """Blend the vertices that follow by `mode`."""
        self._draw_with(self.state.blended(mode), self.reference)

    def _draw_with(mut self, state: DrawState, reference: Int) raises:
        """Draw the vertices that follow with `state` and `reference`,
        flushing first if either changes: they apply to a whole draw call."""
        if state == self.state and reference == self.reference:
            return
        self._flush()
        self.state = state
        self.reference = reference

    def _apply(mut self, state: DrawState, reference: Int):
        """Set OpenGL to draw with `state` and `reference`, touching only
        what differs from what it is set for."""
        if (
            state.blend_mode != self.applied.blend_mode
            or state.replaces != self.applied.replaces
        ):
            self._apply_blending(state)
        if (
            state.stencil != self.applied.stencil
            or reference != self.applied_reference
        ):
            self._apply_stencil(state.stencil, reference)
        self.applied = state
        self.applied_reference = reference

    def _apply_blending(mut self, state: DrawState):
        """Set the GL blend state for `state`.

        `NORMAL` is the straight-alpha `glBlendFunc` set at construction.
        The other modes cannot be written against straight alpha (`MULTIPLY`
        needs `s * a * d`, `SCREEN` needs `s * a * (1 - d)`), so the shader
        premultiplies for them, and each becomes one fixed-function equation
        matching `blend_mode._blend_lanes`:

        | Mode | Colour |
        |---|---|
        | `ADD` | `s*a + d` |
        | `SUBTRACT` | `d - s*a` |
        | `MULTIPLY` | `s*a * d + d * (1 - a)` |
        | `SCREEN` | `s*a * (1 - d) + d` |

        Alpha is `a + d.a * (1 - a)` for all four, source-over as on the CPU.
        """
        if state.replaces:
            self.gl.disable(GL_BLEND)
            self.gl.uniform_1i(self.u_premultiply, 0)
            return
        self.gl.enable(GL_BLEND)
        var mode = state.blend_mode
        if mode == BlendMode.NORMAL:
            self.gl.blend_equation_separate(GL_FUNC_ADD, GL_FUNC_ADD)
            self.gl.blend_func(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
            self.gl.uniform_1i(self.u_premultiply, 0)
            return
        var src = GL_ONE
        var dst = GL_ONE
        var equation = GL_FUNC_ADD
        if mode == BlendMode.SUBTRACT:
            equation = GL_FUNC_REVERSE_SUBTRACT
        elif mode == BlendMode.MULTIPLY:
            src = GL_DST_COLOR
            dst = GL_ONE_MINUS_SRC_ALPHA
        elif mode == BlendMode.SCREEN:
            src = GL_ONE_MINUS_DST_COLOR
        self.gl.blend_equation_separate(equation, GL_FUNC_ADD)
        self.gl.blend_func_separate(src, dst, GL_ONE, GL_ONE_MINUS_SRC_ALPHA)
        self.gl.uniform_1i(self.u_premultiply, 1)

    def _apply_stencil(mut self, use: StencilUse, reference: Int):
        """Set the GL stencil test, its writes, and the colour writes for
        `use`."""
        var color = GL_TRUE if use.paints() else GL_FALSE
        self.gl.color_mask(color, color, color, color)
        var marks = (
            use == StencilUse.PAINT_ONCE or use == StencilUse.CLEAR_MARKS
        )
        self.gl.stencil_mask(UInt32(PAINTED if marks else 0xFF))
        if use == StencilUse.NONE:
            self.gl.disable(GL_STENCIL_TEST)
            return
        self.gl.enable(GL_STENCIL_TEST)
        var test = GL_EQUAL
        var passed = GL_KEEP
        if use == StencilUse.RAISE:
            passed = GL_INCR
        elif use == StencilUse.LOWER:
            passed = GL_DECR
        elif use == StencilUse.TAG:
            test = GL_NOTEQUAL
            passed = GL_REPLACE
        elif use == StencilUse.PAINT_ONCE:
            passed = GL_INVERT
        elif use == StencilUse.CLEAR or use == StencilUse.CLEAR_MARKS:
            test = GL_ALWAYS
            passed = GL_ZERO
        self.gl.stencil_func(test, Int32(reference), 0xFF)
        self.gl.stencil_op(GL_KEEP, GL_KEEP, passed)

    def _flush(mut self) raises:
        """Upload what has accumulated and render it as one batch.

        One `glBufferData` for the vertices and one for the indices per
        batch, rather than an orphan followed by a `glBufferSubData`:
        respecifying the whole store *is* the orphan, so the two-call
        version was doing the same thing twice, and dropping it measured
        identical (1.03-1.13 ms either way on the bench sketch).
        """
        var count = self.vertices.index_count()
        if count == 0:
            return
        if self.state.stencil.leaves_values():
            var box = self.vertices.bounds()
            self.stencil_box = SIMD[DType.float32, 4](
                min(self.stencil_box[0], box[0]),
                min(self.stencil_box[1], box[1]),
                max(self.stencil_box[2], box[2]),
                max(self.stencil_box[3], box[3]),
            )
        var state = self.state
        self._apply(state, self.reference)
        var size = len(self.vertices.data) * 4
        var src = Int(self.vertices.data.unsafe_ptr())
        self.gl.bind_buffer(GL_ARRAY_BUFFER, self.vbo)
        self.gl.buffer_data(GL_ARRAY_BUFFER, Int64(size), src, GL_STREAM_DRAW)
        self.gl.buffer_data(
            GL_ELEMENT_ARRAY_BUFFER,
            Int64(count * 4),
            Int(self.vertices.indices.unsafe_ptr()),
            GL_STREAM_DRAW,
        )
        self.gl.draw_elements(GL_TRIANGLES, Int32(count), GL_UNSIGNED_INT, 0)
        self.batch_slots = 0
        self.vertices.clear()
        self.draw_calls += 1
