#version 440
#extension GL_GOOGLE_include_directive : require
// An artist stepping out of the dark: the photo has no frame, its edges sink into the room and only
// what the light touches survives. Behind it, a backlight and three beams in the photo's own two tones.
// `lit` 0 = waiting further back, a silhouette in its own colour; 1 = under the light, in full colour.
// Without a photo, the outline of a singer against the light. One quad, larger than the portrait.
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float lit;
    float pulse;      // the music's bass
    float hasArt;
    float dark;
    float lod;        // mip where the picture is about 8 texels wide
    float beams;      // 0..1
    float seed;
    vec2 itemSize;
    vec4 art;         // x, y, w, h of the portrait inside the quad
    vec4 lightA;      // without a photo
    vec4 lightB;
};
layout(binding = 1) uniform sampler2D source;
#include "tones.glsl"

float melt(float a, float b, float k) { float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0); return mix(b, a, h) - k * h * (1.0 - h); }

void main() {
    vec2 px = qt_TexCoord0 * itemSize;
    vec2 p = (px - art.xy - art.zw * 0.5) / (art.w * 0.5);      // -1..1 over the portrait
    vec2 uv = p * 0.5 + 0.5;
    vec3 ta, tb;
    float lum = 0.3;
    if (hasArt > 0.5) tonesOf(source, lod, ta, tb, lum);
    else { ta = toneOf(lightA.rgb); tb = toneOf(lightB.rgb); }
    float across = smoothstep(-1.1, 1.1, p.x);
    vec3 tone = mix(ta, tb, across);

    // Everything dies before the quad ends, slowly towards the lamps.
    vec2 m = vec2(min(px.x, itemSize.x - px.x) / (art.w * 0.30), (itemSize.y - px.y) / (art.w * 0.16));
    float ends = smoothstep(0.0, 1.0, min(m.x, 1.0)) * smoothstep(0.0, 1.0, min(m.y, 1.0));
    float roof = smoothstep(0.0, 0.80, px.y / art.w);
    ends *= roof;

    // The light behind.
    float haze = exp(-dot(p * vec2(0.80, 0.92), p * vec2(0.80, 0.92)) * 1.05);
    float air = 0.72 + 0.56 * smoke(p * 1.6 + seed * 7.0);
    // One spotlight from the ceiling, opening on its way down.
    float open = 0.34 + 0.27 * (p.y + 1.9), off = abs(p.x - 0.05 * p.y);
    float rays = smoothstep(open + 0.30, open - 0.16, off) * (0.75 + 0.5 * smoothstep(open - 0.30, open, off)) * smoothstep(1.0, -0.9, p.y) * dark;
    vec3 back = tone * (haze * 0.50 * air + rays * beams * 0.20 * air) * lit * (1.0 + 0.45 * pulse) * ends
        * mix(0.42, 1.0, smoothstep(0.03, 0.22, lum)) * mix(1.0, 0.55, smoothstep(0.45, 0.85, lum) * dark);      // a dark photo keeps its night

    // The figure.
    vec4 fig = vec4(0.0);
    vec2 in_ = abs(p);
    if (hasArt > 0.5) {
        if (max(in_.x, in_.y) < 1.0) {
            vec3 face = texture(source, uv).rgb;
            float l = dot(face, vec3(0.299, 0.587, 0.114));
            float wob = (smoke(p * 2.3 + seed * 3.0) - 0.45) * 0.34;
            float r = length((p - vec2(0.0, -0.06)) / vec2(0.98, 1.05)) + wob;
            float body = 1.0 - smoothstep(0.42, 0.97, r);
            body *= 1.0 - smoothstep(0.28, 0.98, p.y + wob * 0.6);
            // Towards the edge only what is bright holds on (what is dark, on paper).
            float holds = mix(1.0 - l, l, dark);
            body *= mix(smoothstep(0.05, 0.55, holds + body * 0.75), 1.0, smoothstep(0.45, 0.95, body));
            body *= smoothstep(1.0, 0.70, max(in_.x, in_.y)) * smoothstep(-0.98, -0.48, p.y + wob * 0.5);
            // Lit: a deep curve and the two lights raking the sides. Waiting: its own colour, dim.
            vec3 deep = mix(face, face * face * (3.0 - 2.0 * face), 0.55);
            float rim = smoothstep(0.15, 0.95, length(p * vec2(1.0, 0.7)));
            vec3 shown = deep * mix(vec3(1.0), 0.35 + tone * 1.05, rim * 0.80) + tone * l * rim * 0.28;
            shown *= mix(1.0, 0.74, smoothstep(0.45, 0.85, lum) * dark);       // and a white one does not blind
            vec3 shade = mix(mix(vec3(0.86), tone, 0.35) * (0.55 + 0.45 * l), tone * pow(l, 1.35) * 0.62 + tone * 0.018, dark);
            fig = vec4(mix(shade, shown, lit), 1.0) * body * mix(mix(0.55, 0.78, dark), 1.0, lit);
        }
    } else {
        float head = (length((p - vec2(0.0, -0.36)) / vec2(0.25, 0.32)) - 1.0) * 0.27;
        float neck = max(abs(p.x) - 0.10, abs(p.y + 0.02) - 0.16);
        vec2 q = abs(p - vec2(0.0, 0.82)) - vec2(0.62, 0.62) + 0.44;
        float bust = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.44;
        float d = melt(melt(head, neck, 0.10), bust, 0.22);
        float in2 = 1.0 - smoothstep(-0.012, 0.012, d);
        float edge = exp(-abs(d) * 16.0) * (0.35 + 0.65 * abs(p.x) * 1.4);
        float foot = 1.0 - smoothstep(0.30, 1.0, p.y);
        vec3 c = mix(mix(vec3(0.80), tone, 0.4), vec3(0.015) + tone * 0.05, dark) + tone * edge * mix(0.22, 0.85, lit);
        fig = vec4(c, 1.0) * in2 * foot * mix(0.7, 0.96, lit);
    }
    // In the dark the light adds; on paper it is a tint.
    float ba = max(back.r, max(back.g, back.b));
    vec4 under = mix(vec4(back * 0.62, ba * 0.62), vec4(back, 0.0), dark);
    vec4 col = fig + under * (1.0 - fig.a * 0.92);
    col.rgb += grainAt(gl_FragCoord.xy) / 255.0 * step(0.002, col.a + ba);
    fragColor = max(col, vec4(0.0)) * qt_Opacity;
}
