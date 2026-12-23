#version 440
#extension GL_GOOGLE_include_directive : require
// «Líquido»: the island is a tank half full. The music pushes its surface, real waves run along it
// and come back from the walls; a hit makes it leap at the thumb. What has been played is dyed with
// the song, the rest is still clear water, and the dye curls where they meet.
// Compile with scripts/build_shaders.ps1.
#include "bar.glsl"

float swell(float x, float back) {
    vec4 w = water(clamp(x, 1.0, pane.x - 1.0)), l = level(clamp(x, 1.0, pane.x - 1.0));
    float t = flow.x, rest = 3.0 + back * 3.6 + 4.0 * tones.w + 5.0 * pulse.x;
    float chop = 1.1 * sin(x * 0.043 + t * 1.5 + back * 2.0) + 0.8 * sin(x * 0.071 - t * 1.9 + back) + 1.8 * sin(x * 0.014 - t * 0.7 - back * 1.3);
    float fizz = 1.3 * tones.z * sin(x * 0.24 + flow.w * 8.0) * sin(x * 0.11 - flow.w * 5.0);
    float y = rest + chop * mix(1.0, 0.45, still) + fizz * l.x + 26.0 * (w.x + w.y) * (1.0 - 0.3 * back) + 20.0 * l.y * (1.0 - 0.35 * back);
    // It climbs the glass a little at both walls.
    y += 4.5 * (exp(-x / 7.0) + exp(-(pane.x - x) / 7.0));
    return y > 40.0 ? 40.0 + 14.0 * (1.0 - exp(-(y - 40.0) / 14.0)) : max(y, -11.0);
}
float smin(float a, float b, float k) { float q = max(k - abs(a - b), 0.0) / k; return min(a, b) - q * q * k * 0.25; }

void main() {
    Spot s = spot();
    float x = s.seen.x, h = s.h, t = flow.x;
    float y = swell(x, 0.0), slope = (swell(x + 1.5, 0.0) - swell(x - 1.5, 0.0)) / 3.0;
    float d = (h - y) / sqrt(1.0 + slope * slope);
    // Drops thrown at the thumb by each beat. They leave the water and fall back into it.
    float glint = 0.0;
    for (int b = 0; b < 3; ++b) {
        float age = waves[b];
        if (age >= 1.0) continue;
        for (int j = 0; j < 4; ++j) {
            float r1 = hash(float(j) * 7.3 + float(b) * 31.0), r2 = hash(float(j) * 3.1 + float(b) * 17.0 + 5.0);
            float sec = age * 0.95, vx = (r1 - 0.5) * 120.0, vy = 95.0 + 70.0 * r2;
            vec2 at = vec2(rail.w + (r2 - 0.5) * 18.0 + vx * sec, y * 0.0 + 4.0 + vy * sec - 190.0 * sec * sec);
            float size = (1.4 + 2.0 * r1) * (1.0 - smoothstep(0.75, 1.0, age));
            float dd = length((vec2(x, h) - at) * vec2(1.0, 0.92)) - size;
            glint = max(glint, 1.0 - smoothstep(0.2, 1.1, length(vec2(x, h) - at - vec2(-0.35, 0.4) * size)));
            d = smin(d, dd, 5.0);
        }
    }
    float wet = clamp(0.5 - d / fine, 0.0, 1.0), deep = max(-d, 0.0);
    // Where the dye ends.
    float curl = noise(vec2(x * 0.045 - t * 0.10, h * 0.09 + t * 0.35)) - 0.5;
    float dye = smoothstep(9.0, -9.0, x - rail.w + curl * 46.0 * smoothstep(0.0, 14.0, deep + 4.0));
    float body = mix(pulse.w * 0.42, 1.0, dye);
    // The two colours turn slowly round each other.
    vec2 q = vec2(x * 0.012, h * 0.030);
    q += 0.9 * vec2(noise(q * 1.7 + vec2(t * 0.09, -flow.y * 0.10)), noise(q * 1.9 + vec2(5.2 - flow.y * 0.12, t * 0.07)));
    float mixd = smoothstep(0.36, 0.64, noise(q * 2.1 + vec2(flow.y * 0.12, 3.0)));
    // Light nets under the surface.
    vec2 c = vec2(x * 0.058 + 0.8 * q.y - 250.0, h * 0.080 - 250.0), e = c;
    float net = 1.0, tc = t * 0.45 + flow.z * 0.45;
    for (int i = 0; i < 4; ++i) {
        float ti = tc * (1.0 - 3.5 / float(i + 1));
        e = c + vec2(cos(ti - e.x) + sin(ti + e.y), sin(ti - e.y) + cos(ti + e.x));
        net += 1.0 / length(vec2(c.x * 0.005 / sin(e.x + ti), c.y * 0.005 / cos(e.y + ti)));
    }
    net = clamp(pow(abs(1.17 - pow(net / 5.0, 1.4)), 8.0), 0.0, 1.4);

    vec4 m = vec4(0.0);
    float fill = 0.20 + 0.85 * exp(-deep / 7.5) + 0.25 * tones.x * exp(-deep / 26.0);
    m.xy += wet * fill * body * 1.15 * vec2(1.0 - mixd, mixd);
    m.xy += wet * net * (0.75 + 0.8 * tones.y) * exp(-deep / 30.0) * body * vec2(mixd, 1.0 - mixd);
    m.w += 0.10 * wet * net * exp(-deep / 12.0) * body;
    // The far side of the surface: a paler sheet between the two lines gives it a depth.
    float yb = swell(x + 9.0, 1.0);
    float sheet = smoothstep(yb + 0.8, yb - 0.8, h) * (1.0 - wet);
    m.xy += sheet * (0.30 + 0.12 * smoothstep(y, yb, h)) * body * vec2(0.65 - 0.5 * mixd, 0.15 + 0.5 * mixd) * 1.2;
    m.xy += (1.0 - smoothstep(0.3, 1.3, abs(h - yb))) * (1.0 - wet) * 0.40 * body * vec2(0.4, 0.6);
    // The near line, and the light that breaks on a slope facing it.
    float skin = 1.0 - smoothstep(0.35, 1.5, abs(d + 0.8));
    float face = pow(clamp((0.55 * slope + 1.0) / sqrt(1.0 + slope * slope), 0.0, 1.4), 6.0) * 0.6;
    m.xy += skin * 0.75 * mix(0.55, 1.0, dye) * vec2(0.5, 0.6);
    m.w += skin * (0.24 + 0.40 * face) * mix(0.6, 1.0, dye);
    // Foam where a hit lifts it.
    float heat = clamp(water(x).z * 1.1 + 0.9 * pulse.y * exp(-sq((x - rail.w) / 34.0)), 0.0, 1.0) * (1.0 - still);
    m.z += heat * (0.95 * skin + 0.42 * wet * exp(-deep / 4.5));
    m.z += 0.9 * glint * wet * step(y + 1.0, h);
    m.w += 0.5 * glint * step(y, h);
    // Bubbles: the highs, rising through the dye.
    for (int k = 0; k < 2; ++k) {
        float K = float(k), col = floor(x / 17.0 + 0.5 * K), r0 = hash(col + 61.0 * K);
        vec2 cell = vec2(17.0, 46.0), g = vec2(x + 8.5 * K, h - flow.w * (6.0 + 6.0 * r0) - t * (3.0 + 5.0 * r0) + 46.0 * r0), id = floor(g / cell);
        float r = hash2(id + 23.0 * K), size = 0.6 + 1.5 * r * r;
        vec2 o = (fract(g / cell) - 0.5) * cell - vec2((hash2(id + 3.0) - 0.5) * 11.0 + sin(t * 1.7 + r * 20.0) * 1.6, (hash2(id + 7.0) - 0.5) * 34.0);
        float bub = length(o) - size, seen = smoothstep(0.10, 0.45, level(x).x * (0.6 + 0.8 * r) + 0.25 * tones.z) * smoothstep(1.0, 5.0, deep) * wet * (1.0 - still) * (1.0 - smoothstep(0.25, 0.7, s.edge));
        m.w += seen * body * (0.26 * (1.0 - smoothstep(0.2, 0.9, abs(bub))) + 0.55 * (1.0 - smoothstep(0.2, 0.8, length(o - vec2(-0.35, 0.35) * size))));
    }
    pour(m * (1.0 - 0.30 * still), s);
}
