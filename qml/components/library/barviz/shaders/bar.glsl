// Shared by the bar's reactives. Lengths are design px (Theme.px undone); `h` is the height over
// the rail. Each mode answers with four amounts: how much of the song's two blending colours, of
// the one that stands out, and of white glint there is at a point. pour() turns them into light
// inside the glass (dark) or stained glass (light) and keeps the ink over it readable.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float dark;
    float still;       // 0 playing .. 1 at rest
    float fine;        // one device pixel, in design px
    vec4 pane;         // the island: width, height, top of this quad in it, radius
    vec4 rail;         // x0, x1, y, thumb
    vec4 tones;        // bass, voice, treble, how loud
    vec4 pulse;        // swell, kick, bass pulse, light of what is not played yet
    vec4 flow;         // seconds, and turns pushed by bass, voice and treble
    vec4 waves;        // age of the last three beats (1 = gone); w: speed of the thumb
    vec4 ink;          // texts end at x, tools begin at x, luminance allowed there, and over the buttons
    vec4 colorA;
    vec4 colorB;
    vec4 colorPop;
};
layout(binding = 1) uniform sampler2D memory;

float sq(float x) { return x * x; }
float hash(float n) { return fract(sin(n * 127.1 + 11.7) * 43758.5453); }
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y);
}
float noise1(float x) {
    float i = floor(x), f = fract(x);
    return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f));
}
vec4 level(float x) { return texture(memory, vec2(x / pane.x, 0.25)); }
vec4 water(float x) { return texture(memory, vec2(x / pane.x, 0.75)); }
// 1 on what has been played, dim on what is left.
float lit(float x) { return mix(1.0, pulse.w, smoothstep(-5.0, 5.0, x - rail.w)); }
float ends(float x, float soft) { return smoothstep(0.0, soft, x - rail.x) * smoothstep(0.0, soft, rail.y - x); }

float roundBox(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
struct Spot { vec2 at; float h; float edge; float cover; vec2 n; vec2 seen; };
// Where this fragment is, and where the thick rim of the glass makes it look (LiquidGlass bends
// what is behind it the same way).
Spot spot() {
    Spot s;
    s.at = vec2(qt_TexCoord0.x * pane.x, pane.z + qt_TexCoord0.y * (pane.y - pane.z));
    vec2 half_ = pane.xy * 0.5, p = s.at - half_;
    float r = min(pane.w, min(half_.x, half_.y)), d = roundBox(p, half_, r);
    s.cover = clamp(0.5 - d / fine, 0.0, 1.0);
    vec2 e = vec2(1.0, 0.0);
    s.n = normalize(vec2(roundBox(p + e.xy, half_, r) - roundBox(p - e.xy, half_, r), roundBox(p + e.yx, half_, r) - roundBox(p - e.yx, half_, r)) + 1e-5);
    s.edge = 1.0 - smoothstep(0.0, 11.0, -d);
    s.seen = s.at - s.n * 7.0 * s.edge * s.edge;
    s.h = rail.z - s.seen.y;
    return s;
}
float luma(vec3 c) { return dot(c * c, vec3(0.2126, 0.7152, 0.0722)); }

vec4 pour(vec4 m, Spot s) {
    // The rim gathers what burns next to it.
    vec4 near = level(clamp(s.at.x, rail.x + 8.0, rail.y - 8.0));
    float rim = (1.0 - smoothstep(0.3, 1.5, abs(roundBox(s.at - pane.xy * 0.5, pane.xy * 0.5, pane.w) + 0.9)));
    m.xy += rim * (0.10 + 1.1 * near.y) * lit(s.at.x) * vec2(0.55, 0.65) * (0.35 + 0.65 * abs(s.n.y));
    m = max(m, 0.0);
    // The light ends softly before the roof of a tall island.
    float h = rail.z - s.at.y;
    m *= 1.0 - smoothstep(28.0, 73.0, h) * smoothstep(88.0, 150.0, pane.y);
    // Over the line of the rail there is ink: texts to the left, tools to the right, buttons between.
    float over = smoothstep(3.0, 20.0, h);
    float side = max(smoothstep(12.0, -12.0, s.at.x - ink.x), smoothstep(-12.0, 12.0, s.at.x - ink.y));
    float times = max(smoothstep(34.0, -3.0, s.at.x - rail.x), smoothstep(-34.0, 3.0, s.at.x - rail.y));
    float open_ = mix(0.10, 1.0, dark);        // nothing to read there: by day as deep as it likes
    float bound = exp(mix(mix(log(open_), log(mix(ink.w, ink.z, side)), over), log(ink.z), times));
    vec3 c;
    float a;
    if (dark > 0.5) {
        c = colorA.rgb * m.x + colorB.rgb * m.y + colorPop.rgb * m.z + m.w;
        // Where it must stay low it is turned down before it burns towards white: deep, never grey.
        float Y = max(luma(1.0 - exp(-1.7 * c)), 1e-5), held = bound * (1.0 - exp(-Y / bound));
        c = 1.0 - exp(-1.7 * c * sqrt(held / Y));
        Y = max(luma(c), 1e-5);
        c *= min(1.0, sqrt(held / Y));
        a = 0.92 * (1.0 - exp(-1.2 * held / bound));
        fragColor = vec4(c, a) * (s.cover * qt_Opacity);
    } else {
        // Pigment: more of it is deeper, never lighter; glints stay white.
        float t = m.x + m.y + m.z;
        c = (colorA.rgb * m.x + colorB.rgb * m.y + colorPop.rgb * m.z) / max(t, 1e-4);
        c = clamp(mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, 1.35), 0.0, 1.0);
        float Y = luma(c);
        c = mix(c, vec3(1.0), clamp((bound - Y) / max(1.0 - Y, 1e-3), 0.0, 1.0));
        a = 1.0 - exp(-1.5 * t);
        float g = clamp(m.w * 0.9, 0.0, 1.0);
        fragColor = vec4(mix(c * a, vec3(1.0), g), mix(a, 1.0, g)) * (s.cover * qt_Opacity);
    }
    return fragColor;
}
