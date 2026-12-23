#version 440
// A cover as an object that stands on the stage: rounded sleeve, its shadow in the air, the song's
// light escaping behind it, its reflection in the polished floor, and light sliding over it as it
// turns to the pointer. One quad, larger than the cover (`art` = the cover inside it, item pixels).
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float shade;      // 0-1: how far from the light it stands
    float mirror;     // strength of the reflection (0 = none)
    float glow;       // light behind it (0-1)
    float gloss;      // light on it under the pointer (0-1)
    float hasArt;     // 0 = a sleeve in the song's two colours
    float dark;
    float lift;       // px off the floor
    float edge;       // px of its side that is seen (< 0: at the left)
    float sweep;      // where the light that runs over it is, across (0-1; outside = gone)
    vec2 itemSize;
    vec2 glossAt;     // in the cover, 0..1
    vec4 art;         // x, y, w, h
    vec4 colorA;
    vec4 colorB;
    vec4 light;
};
layout(binding = 1) uniform sampler2D source;

float roundBox(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
vec3 sleeve(vec2 uv) {
    vec3 plain = mix(colorA.rgb, colorB.rgb, smoothstep(0.0, 1.0, uv.x * 0.35 + uv.y * 0.65));
    return mix(plain, texture(source, clamp(uv, vec2(0.002), vec2(0.998))).rgb, hasArt);
}
vec4 over(vec4 top, vec4 under) { return top + under * (1.0 - top.a); }

void main() {
    vec2 px = qt_TexCoord0 * itemSize, h = art.zw * 0.5, c = art.xy + h, p = px - c;
    float r = min(radius, min(h.x, h.y)), d = roundBox(p, h, r);
    float cover = clamp(0.5 - d, 0.0, 1.0);
    vec4 col = vec4(0.0);
    if (cover < 1.0) {
        // The light behind it leaks round the edges, and the sleeve throws its shadow forward and down.
        // Both die before the quad ends, so it never shows as a box.
        vec2 margin = min(px, itemSize - px) / (art.w * 0.30);
        float ends = smoothstep(0.0, 1.0, min(margin.x, 1.0)) * smoothstep(0.0, 1.0, min(margin.y, 1.0));
        float leak = exp(-max(d, 0.0) / (art.w * 0.13)) * glow * ends;
        col = vec4(light.rgb, mix(1.0, 0.0, dark)) * leak * mix(0.4, 0.42, dark) * mix(0.55, 1.0, smoothstep(0.9, -0.6, p.y / h.y));
        float ds = roundBox(p - vec2(0.0, art.w * 0.055), h - art.w * 0.02, r);
        float s = 1.0 - smoothstep(-art.w * 0.04, art.w * 0.15, ds);
        col = over(vec4(0.0, 0.0, 0.0, s * s * ends * mix(0.26, 0.66, dark)), col);
        // The floor. It gives back less the further down it looks, and softer.
        float below = px.y - (art.y + art.w + 2.0 * lift);
        float deep = below / (art.w * 0.46);
        if (mirror > 0.0 && below > 0.0 && deep < 1.0) {
            vec2 m = vec2(p.x, h.y - below);
            float md = roundBox(m, h, r), soft = 0.7 + 5.0 * deep;
            float in_ = 1.0 - smoothstep(-soft, soft, md);
            vec2 uv = m / art.zw + 0.5, s1 = vec2(0.004 + 0.030 * deep, 0.0), s2 = vec2(0.0, 0.004 + 0.022 * deep);
            vec3 back = 0.28 * sleeve(uv) + 0.18 * (sleeve(uv + s1) + sleeve(uv - s1) + sleeve(uv + s2) + sleeve(uv - s2));
            float a = mirror * in_ * (1.0 - deep) * (1.0 - deep);
            col = over(vec4(back * (1.0 - 0.75 * shade) * a, a), col);
        }
    }
    // The side of the sleeve, when it is turned: two sheets of card and the dark between them.
    if (edge != 0.0 && cover < 1.0) {
        float wide = abs(edge), ds = roundBox(p - vec2(edge * 0.5, 0.0), h + vec2(wide * 0.5, 0.0), r);
        float side = clamp(0.5 - ds, 0.0, 1.0);
        if (side > 0.0) {
            float t = clamp((sign(edge) * p.x - h.x) / wide, 0.0, 1.0);
            vec3 card = sleeve(vec2(edge > 0.0 ? 0.985 : 0.015, p.y / art.w + 0.5)) * 0.55 + 0.10;
            card *= mix(1.0, 0.34, smoothstep(0.18, 0.5, t) * smoothstep(0.95, 0.6, t)) * (1.0 - 0.6 * shade);
            col = over(vec4(card * side, side), col);
        }
    }
    if (cover > 0.0) {
        vec2 uv = p / art.zw + 0.5;
        vec3 face = sleeve(uv);
        // Away from the lamp it darkens towards the room's black, more at its foot.
        face *= 1.0 - shade * mix(0.72, 0.92, uv.y);
        vec2 g = (uv - glossAt) * vec2(1.0, 0.8);
        face += gloss * 0.20 * exp(-dot(g, g) * 5.0);
        // Coming to the front it passes under the lamp: a band of light runs over it.
        float band = uv.x * 0.86 + uv.y * 0.30 - sweep;
        face += (0.30 * exp(-band * band * 70.0) + 0.16 * exp(-band * band * 9.0)) * smoothstep(-0.30, 0.10, sweep) * smoothstep(1.50, 1.12, sweep);
        // The edge of the card: lit where it looks up, never all round.
        float line = 1.0 - smoothstep(0.4, 1.3, abs(d + 0.8));
        float upper = clamp((-p.y / h.y - 0.55) * 2.2, 0.0, 1.0);
        face = mix(face, vec3(1.0), line * (0.05 + 0.30 * upper) * (1.0 - 0.8 * shade));
        col = vec4(face, 1.0) * cover + col * (1.0 - cover);
    }
    fragColor = col * qt_Opacity;
}
