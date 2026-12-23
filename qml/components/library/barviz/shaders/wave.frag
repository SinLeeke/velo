#version 440
#extension GL_GOOGLE_include_directive : require
// «Onda»: two ribbons of silk tied to the ends of the rail. Each is a sheaf of threads that share a
// swing but not its phase, so the cloth twists: it opens, turns edge on and shines there. Bass
// swells it, the voice bends it, the highs make the threads shiver. A hit runs through a third,
// thin sheaf in the colour that stands out. Compile with scripts/build_shaders.ps1.
#include "bar.glsl"

// Height of a thread over the rail; k: which ribbon, i: which thread (0..1 across it).
float thread(float x, float k, float i, vec4 l) {
    float u = (x - rail.x) / (rail.y - rail.x), tied = pow(max(sin(3.14159 * clamp(u, 0.0, 1.0)), 0.0), 0.55);
    float calm = 1.0 - still, twist = i * (2.0 + 0.9 * k);
    float big = 4.0 + 15.0 * tones.x * calm + 26.0 * l.y;
    float a = sin(u * (8.2 + 2.9 * k) - flow.y * (1.0 + 0.35 * k) - flow.x * 0.35 + twist + k * 2.4);
    float b = sin(u * (15.5 - 3.0 * k) + flow.z * 1.2 + twist * 1.35 + k * 4.0);
    float c = sin(u * 74.0 - flow.w * 3.0 + i * 5.0 + k) * (0.4 + 5.0 * tones.z * l.x) * calm;
    float lift = 13.0 + 10.0 * pulse.x + 12.0 * l.y;
    float y = lift + big * (0.62 * a + 0.40 * b * (0.35 + tones.y)) + c;
    y = y > 38.0 ? 38.0 + 17.0 * (1.0 - exp((38.0 - y) / 17.0)) : y;         // never through the roof
    return tied * y * mix(1.0, 0.72, still);
}

void main() {
    Spot s = spot();
    float under = step(s.h, 0.0), h = abs(s.h) * mix(1.0, 1.5, under), x = s.seen.x;
    float mirror = mix(1.0, 0.28 * exp(-h / 9.0), under);
    vec4 l = level(x), l2 = level(x + 1.5), w = water(x);
    vec4 m = vec4(0.0);
    float on = lit(x), u = (x - rail.x) / (rail.y - rail.x), held = ends(x, 10.0);

    for (int k = 0; k < 2; ++k) {
        float K = float(k), lo = 1e3, hi = -1e3;
        for (int j = 0; j < 13; ++j) {
            float i = float(j) / 12.0;
            float y = thread(x, K, i, l), y2 = thread(x + 1.5, K, i, l2);
            float slope = (y2 - y) / 1.5, d = abs(h - y) / sqrt(1.0 + slope * slope);
            lo = min(lo, y);
            hi = max(hi, y);
            // Light slides along the cloth, thread by thread.
            float run = 0.30 + 0.70 * sq(0.5 + 0.5 * sin(u * 7.0 - flow.x * 0.9 - flow.z + i * 3.3 + K * 1.9));
            float line = (1.0 - smoothstep(0.25, 1.05, d)) * run, halo = run * exp(-d / 3.2);
            float hue = clamp(0.5 + 0.5 * sin(i * 2.6 + u * 5.0 + K * 2.6 - flow.x * 0.2), 0.0, 1.0);
            float edge = 1.0 + 0.8 * step(abs(i - 0.5), 0.5) * sq(2.0 * i - 1.0);
            m.xy += (0.44 * line * edge + 0.060 * halo) * vec2(1.0 - hue, hue);
            m.w += 0.035 * line * run * edge;
        }
        // The cloth between the threads: denser where it is seen edge on.
        float wide = max(hi - lo, 2.0), cloth = smoothstep(lo - 1.0, lo + 1.0, h) * smoothstep(hi + 1.0, hi - 1.0, h);
        float dense = cloth * clamp(5.0 / wide, 0.10, 0.9);
        m.xy += dense * mix(vec2(0.55, 0.25), vec2(0.25, 0.55), K);
        m.w += 0.30 * dense * smoothstep(9.0, 3.0, wide);
    }
    // The hit: three bright threads the water of the bar carries both ways.
    float ring = clamp(abs(w.x) + abs(w.y), 0.0, 1.0) * (1.0 - still);
    for (int j = 0; j < 3; ++j) {
        float i = float(j) / 2.0, y = thread(x, 0.5, i * 0.5, l) + (w.x + w.y) * 13.0 * ends(x, 60.0), y2 = thread(x + 1.5, 0.5, i * 0.5, l2) + (w.x + w.y) * 13.0 * ends(x, 60.0);
        float slope = (y2 - y) / 1.5, d = abs(h - y) / sqrt(1.0 + slope * slope);
        m.z += (0.95 * (1.0 - smoothstep(0.3, 1.2, d)) + 0.22 * exp(-d / 3.0)) * smoothstep(0.06, 0.5, ring);
    }
    // They rest on a line of light.
    m.xy += 0.16 * exp(-h / 4.0) * vec2(1.0 - u, u);
    pour(m * on * held * mirror * (1.0 - 0.35 * still), s);
}
