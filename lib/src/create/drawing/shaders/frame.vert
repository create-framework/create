#version 450
// The frame's vertex shader. After changing it, run `pixi run embed-shaders`.

layout (location = 0) in vec2 a_pos;
layout (location = 1) in vec2 a_uv;
layout (location = 2) in vec4 a_color;
layout (location = 3) in float a_mode;
layout (location = 4) in vec4 a_shape;

// SDL's GPU API takes a vertex shader's uniform blocks from set 1.
layout (set = 1, binding = 0) uniform Frame {
    vec2 u_viewport;
};

layout (location = 0) out vec2 v_uv;
layout (location = 1) out vec4 v_color;
layout (location = 2) out float v_mode;
layout (location = 3) out vec4 v_shape;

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
