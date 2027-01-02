#version 450
// The frame's fragment shader. After changing it, run `pixi run embed-shaders`.

layout (location = 0) in vec2 v_uv;
layout (location = 1) in vec4 v_color;
layout (location = 2) in float v_mode;
layout (location = 3) in vec4 v_shape;

// SDL's GPU API takes a fragment shader's textures from set 2 and its uniform
// blocks from set 3. It gives each texture a binding of its own, so the image
// slots aren't an array, which would take one binding for all twelve.
layout (set = 2, binding = 0) uniform sampler2D u_atlas;
layout (set = 2, binding = 1) uniform sampler2D u_ramp;
layout (set = 2, binding = 2) uniform sampler2D u_image_0;
layout (set = 2, binding = 3) uniform sampler2D u_image_1;
layout (set = 2, binding = 4) uniform sampler2D u_image_2;
layout (set = 2, binding = 5) uniform sampler2D u_image_3;
layout (set = 2, binding = 6) uniform sampler2D u_image_4;
layout (set = 2, binding = 7) uniform sampler2D u_image_5;
layout (set = 2, binding = 8) uniform sampler2D u_image_6;
layout (set = 2, binding = 9) uniform sampler2D u_image_7;
layout (set = 2, binding = 10) uniform sampler2D u_image_8;
layout (set = 2, binding = 11) uniform sampler2D u_image_9;
layout (set = 2, binding = 12) uniform sampler2D u_image_10;
layout (set = 2, binding = 13) uniform sampler2D u_image_11;

layout (set = 3, binding = 0) uniform Draw {
    int u_premultiply;
};

// `gradient.mojo`'s `_BAYER`, entry for entry.
const float BAYER[16] = float[16](
    0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
    3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0
);

layout (location = 0) out vec4 frag_color;

// The texel of the image on slot `slot`, a vertex's `s0`: each is
// a texture of its own, so each slot is a branch.
vec4 image_texel(float slot, vec2 uv) {
    int k = int(slot + 0.5);
    if (k < 6) {
        if (k == 0) return texture(u_image_0, uv);
        if (k == 1) return texture(u_image_1, uv);
        if (k == 2) return texture(u_image_2, uv);
        if (k == 3) return texture(u_image_3, uv);
        if (k == 4) return texture(u_image_4, uv);
        return texture(u_image_5, uv);
    }
    if (k == 6) return texture(u_image_6, uv);
    if (k == 7) return texture(u_image_7, uv);
    if (k == 8) return texture(u_image_8, uv);
    if (k == 9) return texture(u_image_9, uv);
    if (k == 10) return texture(u_image_10, uv);
    return texture(u_image_11, uv);
}

// The size in texels of the image on slot `slot`, as `image_texel` picks
// the slot.
vec2 image_size(float slot) {
    int k = int(slot + 0.5);
    if (k < 6) {
        if (k == 0) return vec2(textureSize(u_image_0, 0));
        if (k == 1) return vec2(textureSize(u_image_1, 0));
        if (k == 2) return vec2(textureSize(u_image_2, 0));
        if (k == 3) return vec2(textureSize(u_image_3, 0));
        if (k == 4) return vec2(textureSize(u_image_4, 0));
        return vec2(textureSize(u_image_5, 0));
    }
    if (k == 6) return vec2(textureSize(u_image_6, 0));
    if (k == 7) return vec2(textureSize(u_image_7, 0));
    if (k == 8) return vec2(textureSize(u_image_8, 0));
    if (k == 9) return vec2(textureSize(u_image_9, 0));
    if (k == 10) return vec2(textureSize(u_image_10, 0));
    return vec2(textureSize(u_image_11, 0));
}

// Texel `p` of the image on slot `slot`, read whole, as `image_texel`
// picks the slot.
vec4 image_fetch(float slot, ivec2 p) {
    int k = int(slot + 0.5);
    if (k < 6) {
        if (k == 0) return texelFetch(u_image_0, p, 0);
        if (k == 1) return texelFetch(u_image_1, p, 0);
        if (k == 2) return texelFetch(u_image_2, p, 0);
        if (k == 3) return texelFetch(u_image_3, p, 0);
        if (k == 4) return texelFetch(u_image_4, p, 0);
        return texelFetch(u_image_5, p, 0);
    }
    if (k == 6) return texelFetch(u_image_6, p, 0);
    if (k == 7) return texelFetch(u_image_7, p, 0);
    if (k == 8) return texelFetch(u_image_8, p, 0);
    if (k == 9) return texelFetch(u_image_9, p, 0);
    if (k == 10) return texelFetch(u_image_10, p, 0);
    return texelFetch(u_image_11, p, 0);
}

vec4 premultiplied(vec4 c) {
    return vec4(c.rgb * c.a, c.a);
}

// Texel index `i` wrapped into an image `n` texels across. In integers,
// since a driver may round a float division, and so `mod(n, n)`, either
// way; and never `%` of a negative number, which GLSL leaves undefined.
int wrapped(int i, int n) {
    return i >= 0 ? i % n : n - 1 - (-1 - i) % n;
}

// Texel coordinates `p` moved to the centre of the texel they are in, along
// each axis `flags` has read whole texels: a vertex's `s1`, 2 for across and 4
// for down (`_tessellate.mojo`'s `_snap_bits`). There, mixing texels gives that
// one alone. Nudged, since interpolation may leave a pixel that lands between
// two texels just short of the later one, which the CPU takes.
vec2 snapped(vec2 p, int flags) {
    vec2 whole = floor(p + 1.0 / 512.0) + 0.5;
    return vec2(
        (flags & 2) != 0 ? whole.x : p.x, (flags & 4) != 0 ? whole.y : p.y
    );
}

// An image fill: `_image_fill.mojo`'s `_ImageFill._sample`, term for term;
// and, as `cover`, an image drawn by `canvas.image`.
// Bilinear by hand between the four nearest texels rather than through
// a repeating sampler: a slot has one sampler for the whole draw, and the same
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

// `RoundedRectBlur`, `r` above 0 and no more than either half extent.
float rounded_box_coverage(vec2 p, vec2 half_size, float r) {
    float most = min(half_size.x, half_size.y);
    float near = min(sqrt(r * r + 1.15 * 1.15), most);
    float outline = min(sqrt(r * r + 2.0 * 2.0), most);
    float power = 2.0 * outline / near;
    float shorter = 0.625 * (exp(-0.5 * half_size.x * half_size.x)
        - exp(-0.5 * half_size.y * half_size.y));
    vec2 size = half_size + vec2(min(shorter, 0.0), -max(shorter, 0.0));
    float strength = 2.0 * gaussian_cdf(max(size.x, size.y) - 0.25 * r) - 1.0;
    vec2 q = abs(p) - (size - outline);
    vec2 o = max(q, 0.0);
    float d = max(o.x, o.y);
    if (o.x > 0.0 && o.y > 0.0) {
        d = power == 2.0
            ? length(o)
            : pow(pow(o.x, power) + pow(o.y, power), 1.0 / power);
    }
    d += min(max(q.x, q.y), 0.0) - outline;
    return strength * (gaussian_cdf(2.0 * most + d) - gaussian_cdf(d));
}

float box_coverage(vec2 p, vec2 half_size, float radius) {
    float r = min(radius, min(half_size.x, half_size.y));
    if (r <= 0.0) {
        float x = gaussian_cdf(half_size.x + p.x)
            + gaussian_cdf(half_size.x - p.x) - 1.0;
        float y = gaussian_cdf(half_size.y + p.y)
            + gaussian_cdf(half_size.y - p.y) - 1.0;
        return max(x, 0.0) * max(y, 0.0);
    }
    return rounded_box_coverage(p, half_size, r);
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
    int flags = int(v_shape.y + 0.5);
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
        // An image (`flags` 1) is mixed premultiplied, as an image fill
        // is: the sampler would mix in the colour of transparent texels,
        // often black, and darken its edges. Pixels made for this frame lie
        // texel on pixel, so the sampler reads each one whole.
        vec2 size = image_size(v_shape.x);
        frag_color = v_color * ((flags & 1) != 0
            ? image_fill(
                snapped(v_uv * size, flags), v_shape.x, true, size
            )
            : image_texel(v_shape.x, v_uv));
    } else if (v_mode < 3.5) {
        // An upright glyph too large for the atlas (`flags` 1) reads its
        // texel whole, as one in the atlas does.
        vec2 size = image_size(v_shape.x);
        float coverage = (flags & 1) != 0
            ? image_fetch(v_shape.x, ivec2(v_uv * size)).a
            : image_texel(v_shape.x, snapped(v_uv * size, flags) / size).a;
        frag_color = vec4(v_color.rgb, v_color.a * coverage);
    } else if (v_mode > 9.5) {
        frag_color = v_color * image_fill(
            snapped(v_uv, flags), v_shape.x, (flags & 1) != 0, v_shape.zw
        );
    } else if (v_mode > 8.5) {
        float c = capsule_coverage(v_uv, v_shape.x, v_shape.y);
        frag_color = vec4(v_color.rgb, v_color.a * max(c, 0.0));
    } else if (v_mode > 7.5) {
        // Gradient: `Gradient._sample`, with texture filtering reading
        // between ramp entries and the dither indexed by device pixel, whose
        // rows `gl_FragCoord` counts from the top, as the CPU does.
        float t = clamp(v_shape.x > 0.5 ? length(v_uv) : v_uv.x, 0.0, 1.0);
        vec4 c = texture(u_ramp, vec2(
            (t * 255.0 + 0.5) / 256.0, (v_shape.y + 0.5) / 256.0
        ));
        ivec2 p = ivec2(gl_FragCoord.xy);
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
    // Every blend mode but NORMAL is written against premultiplied colour.
    if (u_premultiply != 0) {
        frag_color.rgb *= frag_color.a;
    }
}
