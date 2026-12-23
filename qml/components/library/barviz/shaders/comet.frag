#version 440
#extension GL_GOOGLE_include_directive : require
// «Cometa»: the thumb is a comet crossing the song. Behind it, over what has been played, a straight
// tail of light and a wide curved one of dust; each beat leaves the head and runs down both. The
// highs light the grains. Ahead, a dark sky whose stars answer to the note that sounds over them.
// Compile with scripts/build_shaders.ps1.
#include "bar.glsl"

// Grains: one per cell, drifting; `seed` tells one field from another.
float grains(vec2 p, vec2 cell, float seed, out float who) {
    vec2 id = floor(p / cell), o = (fract(p / cell) - 0.5) * cell;
    who = hash2(id + seed);
    o -= (vec2(hash2(id + seed + 3.7), hash2(id + seed + 8.1)) - 0.5) * (cell - 2.6);
    return length(o);
}

void main() {
    Spot s = spot();
    float x = s.seen.x, h = s.h, t = flow.x, calm = 1.0 - still;
    float back = rail.w - x, r = length(vec2(back, h * 1.08)), tail = max(back, 0.0);
    float len = 150.0 + 420.0 * (0.35 + 0.65 * tones.w), age = tail / len;
    vec4 l = level(x), w = water(x);
    float hit = w.z * calm;
    vec4 m = vec4(0.0);

    // The dust: opens like a parabola and bends upwards, out of the way of the straight tail.
    float bend = 30.0 * (1.0 - exp(-tail / 230.0)), wide = 3.0 + 1.7 * sqrt(tail) * (0.62 + 0.55 * tones.x + 0.5 * hit);
    float across = (h - bend) / wide, fade = exp(-age * 2.0) * smoothstep(-2.0, 10.0, back);
    float silk = noise(vec2(tail * 0.020 - t * 0.9 - flow.y * 0.9, across * 2.3 + 0.35 * sin(tail * 0.02 - t)));
    float fil = noise(vec2(tail * 0.011 - t * 0.7 - flow.y * 0.7, across * 7.0));
    float dust = exp(-across * across * 1.25) * fade * (0.22 + 0.85 * silk * silk + 0.75 * sq(fil) * fil) * (0.75 + 0.9 * l.y);
    float hue = clamp(0.5 + 0.55 * across + 0.4 * (silk - 0.5), 0.0, 1.0);
    m.xy += dust * 1.25 * vec2(1.0 - 0.8 * hue, 0.25 + 0.75 * hue) * (1.0 + 1.1 * hit);
    // The straight one: thin rays of light just over the rail.
    float ion = abs(h - 1.0) / (1.6 + 0.020 * tail);
    float rays = 0.6 + 0.6 * noise(vec2(tail * 0.030 - t * 2.6 - flow.z * 1.6, h * 0.8));
    m.y += (0.95 * exp(-ion * ion) + 0.30 * exp(-ion * 0.8)) * exp(-age * 1.25) * rays * smoothstep(-1.0, 6.0, back);
    m.w += 0.16 * exp(-ion * ion * 2.0) * exp(-age * 3.2) * smoothstep(-1.0, 6.0, back);
    // Beats on their way.
    m.z += hit * (0.85 * exp(-ion * ion * 0.6) + 0.34 * exp(-across * across * 2.0)) * smoothstep(0.0, 14.0, back);

    float clear = 1.0 - smoothstep(0.25, 0.7, s.edge);         // the rim would stretch a point into a dash
    // Dust you can count: it streams away from the head and glitters with the highs.
    for (int k = 0; k < 2; ++k) {
        float K = float(k), who, speed = 46.0 + 34.0 * K;
        float d = grains(vec2(tail - t * speed - flow.w * 26.0, h - bend * (0.9 + 0.2 * K) + 0.21 * tail * (K - 0.4)), vec2(12.0 - 3.0 * K, 9.0 - 2.0 * K), 17.0 * K, who);
        float twinkle = 0.25 + 0.75 * sq(0.5 + 0.5 * sin(t * (3.0 + 5.0 * who) + who * 40.0));
        float grain = (1.0 - smoothstep(0.35, 1.15 + 0.35 * who, d)) * step(0.30, who) * twinkle;
        float where = exp(-across * across * 0.7) * exp(-age * 1.7) * smoothstep(2.0, 16.0, back);
        float bright = grain * where * (0.55 + 2.2 * tones.z + 0.8 * hit) * clear;
        m.xy += bright * vec2(0.5, 0.7);
        m.w += 0.45 * bright;
        m.z += bright * step(0.90, who) * 1.6;
    }
    // The sky ahead (and faintly all round): each star listens to its own note.
    float who, sd = grains(vec2(x + 0.37 * h, h - 0.23 * x), vec2(13.0, 11.0), 41.0, who);
    float star = (1.0 - smoothstep(0.30, 1.10, sd)) * step(0.42, who) * clear;
    float sky = smoothstep(2.0, 40.0, -back) * smoothstep(-16.0, 0.0, pane.x - 14.0 - x);
    float note = l.x * smoothstep(0.0, 0.5, l.x);
    float blink = 0.5 + 0.5 * sin(t * (1.2 + 2.5 * who) + who * 60.0);
    m.xy += star * sky * (0.16 + 0.12 * blink + 1.9 * note * who) * vec2(who, 1.2 - who);
    m.w += star * sky * (0.05 + 0.55 * note * who);
    m.xy += sky * 0.34 * l.y * exp(-max(h, 0.0) / (8.0 + 40.0 * l.y)) * vec2(0.4, 0.6);
    // The bow wave: the head parts the dark, and each kick swells it.
    float bow = sqrt(max(r - back, 0.0)), front = 3.4 + 1.5 * pulse.y + 0.5 * pulse.z;
    float shock = exp(-sq((bow - front) / 0.55)) + 0.35 * smoothstep(front, front - 2.6, bow) * smoothstep(-34.0, 0.0, back);
    float reachb = exp(-max(back, 0.0) / 46.0) * exp(-abs(h) / 30.0) * calm;
    m.y += 0.30 * shock * reachb;
    m.z += 0.95 * pulse.y * exp(-sq((bow - front) / 0.55)) * reachb;
    // The head.
    float beat = 1.0 + 0.9 * pulse.y + 0.35 * pulse.z;
    float coma = exp(-r / (6.5 * beat)) * 1.8 + 0.70 / (1.0 + sq(r / (8.0 * beat)));
    float ray = exp(-abs(h) / 1.1) * exp(-abs(back) / (30.0 * beat)) + exp(-abs(back) / 0.9) * exp(-abs(h) / (7.0 * beat));
    m.xy += coma * vec2(0.50, 0.70) * mix(1.0, 0.7, still);
    m.w += 0.85 * exp(-sq(r / 5.0)) + 0.40 * ray * calm;
    m.z += 0.65 * pulse.y * exp(-r / 8.0);
    pour(m * (1.0 - 0.25 * still), s);
}
