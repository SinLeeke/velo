#version 440
#extension GL_GOOGLE_include_directive : require
// «Aurora»: curtains of light that hang in the glass over the whole island. Each is a folded sheet:
// it burns along its foot, where a hit runs in the third colour, and fades upwards in rays; where
// it folds it is seen twice and shines more. The spectrum, slowed down, says how high it burns.
// Compile with scripts/build_shaders.ps1.
#include "bar.glsl"

void main() {
    Spot s = spot();
    float x = s.seen.x, h = s.h, t = flow.x, calm = 1.0 - still;
    vec4 m = vec4(0.0);
    float day = mix(1.0, 0.45 + 0.55 * pulse.w, smoothstep(-26.0, 26.0, x - rail.w));
    for (int k = 0; k < 3; ++k) {
        float K = float(k), near = 1.0 - 0.24 * K;
        // The folds: the sheet is dragged along x by slow waves; crowded there, it is brighter.
        float p1 = x * (0.0105 + 0.0022 * K) + t * 0.16 + flow.y * 0.22 + K * 2.3, p2 = x * 0.027 - t * 0.21 - flow.z * 0.25 + K * 1.1;
        float along = x + 34.0 * sin(p1) + 11.0 * sin(p2);
        float crowd = 1.0 / (0.34 + abs(1.0 + 34.0 * 0.0125 * 1.9 * cos(p1) + 11.0 * 0.027 * 1.5 * cos(p2)));
        vec4 l = level(clamp(x, rail.x + 6.0, rail.y - 6.0));
        float loud = mix(l.y, l.x, 0.30);
        float foot = -17.0 + 10.0 * K + 5.5 * sin(p1 * 1.7 + 1.0) + 2.5 * sin(p2 * 1.3) + 4.0 * loud;
        // Rays: long and soft, with finer ones that the highs light.
        float ray = noise1(along * 0.075 + t * 0.22 + K * 19.0);
        float thin = noise1(along * 0.31 - t * 0.5 + K * 7.0);
        float rays = 0.30 + 0.95 * ray * ray + (0.25 + 1.1 * tones.z) * sq(thin) * ray;
        float tall = (9.0 + 58.0 * loud + 9.0 * pulse.x) * (0.55 + 0.9 * ray) * near;
        float above = h - foot, burn = smoothstep(-1.6, 1.8, above) * exp(-max(above, 0.0) / max(tall, 3.0));
        float power = (0.10 + 0.95 * loud + 0.12 * pulse.x) * rays * crowd * near;
        float high = clamp(max(above, 0.0) / (tall * 1.15), 0.0, 1.0);
        float hue = clamp(high * 1.25 + 0.30 * sin(along * 0.011 + K * 2.0 + t * 0.12), 0.0, 1.0);
        m.xy += burn * power * vec2(hue, 1.0 - hue) * day;
        // The foot: a sharp thread of light; the beat travels on it.
        float hem = smoothstep(-1.6, 0.4, above) * exp(-max(above, 0.0) / 2.4);
        float beat = clamp(abs(water(x).x) + abs(water(x).y), 0.0, 1.0) * calm;
        m.y += 0.70 * hem * power * day;
        m.w += 0.14 * hem * power * day;
        m.z += hem * beat * (0.6 + ray) * near * 1.5 * day;
    }
    // What it leaves on the floor of the glass.
    vec4 l = level(clamp(x, rail.x + 6.0, rail.y - 6.0));
    m.xy += (0.06 + 0.42 * l.y) * exp(-max(h + 18.0, 0.0) / 12.0) * vec2(0.45, 0.55) * day;
    pour(m * (1.0 - 0.25 * still), s);
}
