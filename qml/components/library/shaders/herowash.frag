#version 440
// Wash behind a page header: the song's two colours melting into each other across it, fading to
// nothing towards the songs and the sides.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float strength;
    float radius;
    float hold;         // share of the height at full strength
    float sides;        // share of the width that fades in at each side (0 = a panel with edges)
    vec2 size;
    vec4 colorA;
    vec4 colorB;
};

void main() {
    vec2 uv = qt_TexCoord0;
    float t = smoothstep(0.0, 1.0, uv.x + (uv.y - 0.5) * 0.25);
    vec3 c = mix(colorA.rgb, colorB.rgb, t);
    vec2 q = abs((uv - 0.5) * size) - size * 0.5 + radius;
    float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float a = strength * clamp(0.5 - edge, 0.0, 1.0) * (1.0 - smoothstep(hold, 1.0, uv.y));
    if (sides > 0.0) a *= smoothstep(0.0, sides, uv.x) * smoothstep(0.0, sides, 1.0 - uv.x);
    // Dither: a wide, faint gradient bands on 8-bit screens.
    a += (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0 * step(0.004, a);
    fragColor = vec4(c, 1.0) * a * qt_Opacity;
}
