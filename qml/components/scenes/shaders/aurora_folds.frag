#version 440
#extension GL_GOOGLE_include_directive : require
// «Aurora», the cloth: where every column of the room meets each curtain. A curtain is a line drawn on
// the ground far away that turns back on itself; seen from here it is crossed once, or three or five
// times where it folds. One row per crossing: x = height of its foot, y = how tall it burns, z = its light,
// w = the crest of a beat running along it. Compile with scripts/build_shaders.ps1.
#include "aurora.glsl"

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

float hash1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float noise1(float x) {
    float i = floor(x), f = fract(x);
    return mix(hash1(i), hash1(i + 1.0), f * f * (3.0 - 2.0 * f));
}
float bandAt(int i) { return i < 4 ? low[i] : i < 8 ? middle[i - 4] : high[i - 8]; }
float level(float s, float K) {        // the bass in the middle of the sky, the treble toward its ends
    float q = clamp(abs(s + 0.35 * sin(K * 2.1)) * 7.5, 0.0, 10.99), f = fract(q);
    int i = int(q);
    return mix(bandAt(i), bandAt(i + 1), f * f * (3.0 - 2.0 * f));
}

// The line of curtain K at `s`: x = where it is seen, y = how far it is.
vec2 cloth(float s, float K) {
    float a = 2.7 * s + TAU * flow * (0.9 - 0.1 * K) + 2.3 * K;
    float b = 6.4 * s - TAU * flow * 1.3 + 1.1 * K;
    float c = 1.1 * s + TAU * flow * 0.4 + 4.0 * K;
    float x = s + 0.30 * sin(a) + (0.105 + 0.03 * pulse.x * wake) * sin(b);
    float z = 1.0 + 0.20 * sin(a + 1.2) + 0.07 * sin(b + 0.7) + 0.16 * sin(c);
    return vec2(x / z, z);
}

void main() {
    int row = int(qt_TexCoord0.y * float(SHEETS * TURNS));
    int turn = row % TURNS;
    float K = float(row / TURNS);
    float half0 = 0.5 * room.x / room.y;
    float x = (qt_TexCoord0.x - 0.5) * 2.0 * half0 * cam.z;

    // Walk the cloth and stop at the crossing this row is for.
    const float STEP = 0.075;
    float s0 = -2.4, g0 = cloth(s0, K).x - x, s = 0.0;
    int seen = -1;
    for (int i = 0; i < 64; ++i) {
        float s1 = s0 + STEP, g1 = cloth(s1, K).x - x;
        if (g0 * g1 <= 0.0 && g0 != g1 && ++seen == turn) {
            float lo = s0, hi = s1;
            for (int j = 0; j < 9; ++j) {
                float m = 0.5 * (lo + hi), g = cloth(m, K).x - x;
                if (g * g0 > 0.0) lo = m; else hi = m;
            }
            s = 0.5 * (lo + hi);
            break;
        }
        s0 = s1;
        g0 = g1;
    }
    if (seen != turn) {
        fragColor = vec4(0.0, 1.0, 0.0, 0.0);
        return;
    }

    // Edge on it is seen through more light; right at the turn it closes softly.
    float slope = abs(cloth(s + 0.004, K).x - cloth(s - 0.004, K).x) / 0.008;
    float crowd = 1.5 * slope * slope / (slope * slope * slope + 0.16);
    float z = cloth(s, K).y * (1.35 + 0.62 * K + 0.12 * K * K), near = 1.0 - 0.17 * K;

    // The rays belong to the cloth: they crowd where it folds.
    float t = 1.6 * sin(TAU * flow * 0.3 + K), quick = 1.1 * sin(TAU * flow * 0.7 + 2.0 * K);
    crowd *= mix(crowd, 1.0, 0.35);
    float ray = noise1(s * 9.0 + t + K * 19.0), thin = noise1(s * 31.0 - 1.7 * t + K * 7.0), hair = noise1(s * 88.0 + 2.0 * quick + K * 31.0);
    float loud = mix(0.42, level(s, K), wake);
    ray = smoothstep(0.16, 0.92, ray);
    float rays = 0.07 + 1.05 * ray * ray + (0.75 + 1.1 * tones.z * wake) * thin * thin * thin * (0.35 + ray) + 0.55 * hair * hair * thin * (0.2 + ray);

    float beat = 0.0;
    for (int i = 0; i < 3; ++i) {
        float w = waves[i], d = (abs(s) - 2.0 * w) / (0.05 + 0.16 * w);
        beat += exp(-d * d) * (1.0 - w) * (1.0 - w);
    }
    beat *= wake;

    float foot = (0.37 + 0.10 * sin(s * 3.1 + TAU * flow * 0.6 + K) + 0.018 * sin(s * 13.0 - TAU * flow) + 0.03 * loud) / z;
    float tall = (0.07 + 0.33 * loud + 0.10 * pulse.x * wake + 0.10 * beat) * (0.34 + 1.05 * ray + 0.40 * thin) / z;
    float power = (0.20 + 0.85 * loud + 0.16 * pulse.y * wake + 0.55 * beat) * rays * crowd * near;
    fragColor = vec4(foot, tall, power, beat * near * crowd * (0.5 + ray));
}
