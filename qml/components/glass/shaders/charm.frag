#version 440
#extension GL_GOOGLE_include_directive : enable
// One of Inicio's shortcuts: a piece of glass with its own small mechanism inside (`kind`):
// 0 a heart that beats, 1 two drops that melt into one, 2 two strands that cross, 3 a core that
// calls outwards. `on` = it is switched on, `hot` = pointed at, `phase` 0..2pi moves it (whole
// turns). `ink` draws it, `pop` when it is on. Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float kind;
    float phase;
    float on;
    float hot;
    float down;
    float dark;
    float radius;     // px
    float glyph;      // px: half its size
    float pad;        // px round the glass, for its light and shadow
    vec2 itemSize;
    vec2 look;        // where the light is, -1..1
    vec4 lightA;
    vec4 lightB;
    vec4 pop;
    vec4 ink;
    vec4 line;        // the outline that makes it a button
};
float roundBox(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
float smin(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * h * k / 6.0; }
#include "heart.glsl"
float seg(vec2 p, vec2 a, vec2 b) { vec2 pa = p - a, ba = b - a; return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)); }
// One strand of the shuffle, from left to right; `w` = +1 comes from above.
float strand(vec2 g, float w) {
    float x = clamp(g.x, -0.95, 0.62), k = smoothstep(-0.48, 0.34, x), y = w * mix(-0.46, 0.46, k);
    float slope = w * 0.92 * 6.0 * clamp((x + 0.48) / 0.82, 0.0, 1.0) * (1.0 - clamp((x + 0.48) / 0.82, 0.0, 1.0)) / 0.82;
    float d = length(vec2(g.x - x, (g.y - y) / sqrt(1.0 + slope * slope)));
    vec2 tip = vec2(0.92, w * 0.46);
    return min(d, min(seg(g, tip, tip + vec2(-0.27, -0.27)), seg(g, tip, tip + vec2(-0.27, 0.27))));
}
// x = distance to the mechanism, y = how lit this part is, z = first or second colour.
vec3 works(vec2 g) {
    float t = phase;
    if (kind < 0.5) {
        float beat = pow(0.5 + 0.5 * sin(2.0 * t), 6.0) + 0.6 * pow(0.5 + 0.5 * sin(2.0 * t - 1.3), 8.0);
        float s = 0.80 * (1.0 + 0.12 * hot * beat + 0.04 * hot);
        return vec3(heartEdge(vec2(g.x, 0.08 - g.y) / s) * s, 1.0, 0.5 + 0.5 * g.y);
    }
    if (kind < 1.5) {
        float apart = mix(0.50 - 0.09 * hot, 0.0, on), big = mix(0.45, 0.80, on);
        float d = smin(length(g + vec2(apart, 0.0)) - big, length(g - vec2(apart, 0.0)) - big, 0.02 + 0.55 * (hot + 0.35) * (1.0 - on));
        // Melted, the two go on turning round each other inside.
        float c = cos(t), s = sin(t);
        vec2 k = mix(g, vec2(c * g.x + s * g.y, -s * g.x + c * g.y), on);
        return vec3(d, 1.0, smoothstep(-0.10, 0.10, k.x + on * 0.38 * sin(k.y * 3.9)));
    }
    if (kind < 2.5) {
        float a = strand(g, 1.0), b = strand(g, -1.0);
        // The first passes over the second.
        float cut = smoothstep(0.20, 0.27, a), d = min(a, mix(1.0, b, cut)) - 0.092;
        float run = 0.5 + 0.5 * sin(4.0 * g.x - 2.0 * t);
        return vec3(d, 1.0 - 0.38 * max(hot, on) * run, step(b, a));
    }
    float r = length(g), a = atan(abs(g.y), abs(g.x));
    float d = r - 0.17, lit = 1.0;
    for (int i = 0; i < 2; ++i) {
        float R = 0.50 + 0.38 * float(i), open_ = 0.86;
        float c = a < open_ ? abs(r - R) : length(vec2(abs(g.x), abs(g.y)) - R * vec2(cos(open_), sin(open_)));
        c -= 0.082;
        if (c < d) { d = c; lit = 1.0 - (0.30 + 0.45 * hot) * (0.5 + 0.5 * sin(2.0 * t - 2.1 * float(i + 1))) * hot; }
    }
    return vec3(d, lit, smoothstep(-0.6, 0.6, g.y));
}
void main() {
    vec2 at = qt_TexCoord0 * itemSize, mid = itemSize * 0.5, p = at - mid, h = mid - pad;
    float r = min(radius, min(h.x, h.y)), d = roundBox(p, h, r);
    float in_ = clamp(0.5 - d, 0.0, 1.0);
    vec3 song = mix(lightA.rgb, lightB.rgb, smoothstep(-0.8, 0.8, p.x / h.x * 0.7 + p.y / h.y * 0.5));
    // What is round it: its shadow on the floor and, on or pointed at, its light.
    float ds = roundBox(p - vec2(0.0, pad * 0.34), h - 1.0, r);
    vec4 col = vec4(0.0, 0.0, 0.0, (1.0 - smoothstep(-pad * 0.3, pad * 0.85, ds)) * mix(0.16, 0.55, dark));
    float leak = exp(-max(d, 0.0) / (pad * 0.34)) * smoothstep(pad, pad * 0.35, d) * (0.42 * hot + 0.55 * on);
    col = vec4(song * leak, leak * mix(0.8, 0.0, dark)) + col * (1.0 - leak * mix(0.8, 0.0, dark));
    if (in_ > 0.0) {
        float deep = clamp(-d / (r * 0.75), 0.0, 1.0), rim = pow(1.0 - deep, 2.4);
        vec2 e = vec2(1.0, 0.0);
        vec2 n = vec2(roundBox(p + e.xy, h, r) - d, roundBox(p + e.yx, h, r) - d);
        n /= max(length(n), 1e-3);
        vec2 lamp = normalize(vec2(-0.35 + 0.6 * look.x, -1.0));
        float faces = max(dot(n, lamp), 0.0), back = max(dot(n, -lamp), 0.0);
        // The glass: thin over the dark, colour pooled at its foot where the light comes out.
        float pool = smoothstep(-0.7, 1.15, p.y / h.y);
        vec3 glass = mix(vec3(0.075), vec3(0.93), 1.0 - dark);
        glass = mix(glass, song, (0.13 + 0.30 * pool * pool + 0.18 * hot + 0.34 * on) * mix(0.55, 1.0, dark));
        glass *= 1.0 - 0.10 * down;
        glass += mix(song, vec3(1.0), 0.35) * rim * (0.10 + 0.36 * back) * mix(0.35, 1.0, dark);
        vec2 q = p / h - look * vec2(0.55, 0.45);
        glass += (0.05 + 0.11 * hot) * exp(-dot(q, q) * 1.6);
        glass += vec3(1.0) * smoothstep(0.62, 0.40, length((p / h - vec2(0.0, -1.18)) * vec2(0.62, 1.0))) * 0.10 * dark;   // the lamp on its shoulder
        float edge = smoothstep(1.7, 0.6, abs(d + 1.0));
        glass = mix(glass, line.rgb, edge * line.a);
        glass += edge * (0.75 * faces * faces + 0.12) * mix(0.25, 1.0, dark);
        float a = mix(0.86, 0.80, dark) + 0.2 * rim;
        // Its mechanism, blown in glass too: lit from above, a shadow under it.
        vec2 g = p / glyph;
        float soft = 1.0 / glyph;
        vec3 w = works(g);
        float below = works(g - vec2(0.0, 0.13)).x;
        glass *= 1.0 - (1.0 - smoothstep(-0.10, 0.22, below)) * mix(0.10, 0.45, dark);
        float vol = clamp(-w.x / 0.16, 0.0, 1.0);
        float up = works(g - vec2(0.05, 0.10)).x - w.x;               // > 0 where it faces the lamp
        vec3 tint = mix(ink.rgb, mix(lightA.rgb, lightB.rgb, w.z), kind > 0.5 && kind < 1.5 ? 0.62 : 0.16);
        tint = mix(tint, mix(pop.rgb, ink.rgb, kind > 0.5 && kind < 1.5 ? 0.85 * w.z : 0.0), on);
        tint *= (0.80 + 0.20 * vol) * mix(0.55, 1.0, w.y);
        if (kind < 0.5) {
            vec3 n = heartNormal(vec2(g.x, 0.08 - g.y) / 0.84);
            up = 0.30 * dot(n, normalize(vec3(-0.4, 0.75, 0.55))) - 0.17 + 0.10 * pow(max(n.y * 0.7 - n.x * 0.35 + n.z * 0.5, 0.0), 12.0);
        }
        tint += clamp(up * 3.4, -0.28, 0.34) * mix(0.4, 1.0, dark);
        glass = mix(glass, clamp(tint, 0.0, 1.0), clamp(0.5 - w.x / soft, 0.0, 1.0));
        col = vec4(glass, 1.0) * a * in_ + col * (1.0 - a * in_);
    }
    fragColor = col * qt_Opacity;
}
