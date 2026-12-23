#version 440
// Dust in the light: specks at three depths that drift up through the lamp and only show where it
// falls. Added over the stage (alpha 0). `phase` 0..2pi, whole turns: seamless.
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
    float level;
    float scale;      // px of one design pixel
    float look;       // the pointer, -1..1: near specks slide more
    vec2 itemSize;
    vec2 origin;      // the quad in the page: the specks stay in the air when it follows the lamp
    vec4 light;
};
vec3 hash3(vec2 p) { vec3 q = vec3(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)), dot(p, vec2(419.2, 371.9))); return fract(sin(q) * 43758.5453); }
void main() {
    vec2 px = qt_TexCoord0 * itemSize;
    vec2 d = (qt_TexCoord0 * 2.0 - 1.0) * 1.5;      // the quad is the lamp, and nothing else
    float lit = max(0.0, exp(-1.1 * dot(d, d)) - 0.085) * 1.09;
    px += origin;
    float sum = 0.0;
    if (lit > 0.0) for (int i = 0; i < 3; ++i) {
        float k = float(i), cell = (58.0 + 30.0 * k) * scale, rows = 24.0;
        // One whole wrap of `rows` cells per loop: the grid repeats itself, so nothing jumps.
        vec2 p = px / cell + vec2(0.30 * sin(phase * (2.0 + k) + k), phase / 6.2831853 * rows * (0.5 + 0.5 * k)) + vec2(-look * (0.10 + 0.12 * k), 0.0);
        vec2 id = floor(p), f = fract(p) - 0.5;
        vec3 h = hash3(vec2(id.x + 31.0 * k, mod(id.y, rows * 0.5)));
        float r = (0.65 + 0.75 * h.z + 0.35 * k) * scale / cell;
        float seen = step(0.52, h.x) * (0.45 + 0.55 * sin(phase * (5.0 + floor(h.y * 6.0)) + h.x * 40.0));
        sum += smoothstep(r * 1.8, r * 0.4, length(f - (h.xy - 0.5) * 0.7)) * max(seen, 0.0) * (0.9 - 0.2 * k);
    }
    fragColor = vec4(mix(light.rgb, vec3(1.0), 0.45) * sum * lit * level, 0.0) * qt_Opacity;
}
