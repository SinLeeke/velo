#version 440
#extension GL_GOOGLE_include_directive : require
// The light one or two covers throw into the room: a haze on the wall behind them and its pool on the
// polished floor. `turn` crosses from the first cover's tones to the second's.
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float turn;
    float hasA;
    float hasB;
    float lodA;
    float lodB;
    float dark;
    float pulse;
    float floorAt;    // 0..1 of the quad
    float level;
    vec2 itemSize;
    vec2 center;      // of the lamp, 0..1
    vec2 reach;       // px
    vec4 lightA;
    vec4 lightB;
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D other;
#include "tones.glsl"
void main() {
    vec2 px = qt_TexCoord0 * itemSize;
    vec3 a0 = toneOf(lightA.rgb), b0 = toneOf(lightB.rgb), a1 = a0, b1 = b0;
    float lum;
    if (hasA > 0.5 && turn < 0.999) tonesOf(source, lodA, a0, b0, lum);
    if (hasB > 0.5 && turn > 0.001) tonesOf(other, lodB, a1, b1, lum);
    vec3 a = mix(a0, a1, turn), b = mix(b0, b1, turn);
    vec2 p = (px - center * itemSize) / reach;
    float air = 0.74 + 0.52 * smoke(p * 1.3 + 3.0);
    vec3 tone = mix(a, b, smoothstep(-0.9, 0.9, p.x + 0.3 * p.y));
    float wall = exp(-dot(p, p) * 1.5) * air;
    float ground = floorAt * itemSize.y;
    float above = smoothstep(2.0, -14.0, px.y - ground);
    // The floor: the same light, flattened, with a bright line where it meets the wall.
    vec2 f = vec2(p.x * 0.80, (px.y - ground) / (reach.y * 0.34));
    float pool = exp(-f.x * f.x * 1.6) * exp(-max(f.y, 0.0) * 2.1) * (1.0 - above);
    float line = exp(-f.x * f.x * 2.2) * exp(-abs(px.y - ground) / 1.6);
    vec2 m = min(px, itemSize - px) / 70.0;
    float ends = smoothstep(0.0, 1.0, min(m.x, 1.0)) * smoothstep(0.0, 1.0, min(m.y, 1.0));
    float k = (wall * mix(0.10, 0.42, above) + pool * 0.34 + line * 0.20) * level * (1.0 + 0.35 * pulse) * ends;
    vec3 c = tone * k;
    float top = max(c.r, max(c.g, c.b));
    vec4 col = mix(vec4(c * 0.55, top * 0.55), vec4(c, 0.0), dark);
    col.rgb += grainAt(gl_FragCoord.xy) / 255.0 * smoothstep(0.0, 0.01, top);
    fragColor = max(col, vec4(0.0)) * qt_Opacity;
}
