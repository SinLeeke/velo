#version 440
#extension GL_GOOGLE_include_directive : require
// «Espectro»: a row of crystal rods standing on the rail. The song lights each one from below, it
// splits the two colours at its sides, and a hit throws its tip up: it burns in the third colour
// and falls back under its own weight. A second row stands behind, slower and out of focus.
// Compile with scripts/build_shaders.ps1.
#include "bar.glsl"

const float ROOM = 52.0;

void main() {
    Spot s = spot();
    float under = step(s.h, 0.0), h = abs(s.h) * mix(1.0, 1.7, under), x = s.seen.x;
    float mirror = mix(1.0, 0.34 * exp(-h / 13.0), under);
    float x0 = rail.x + 2.0, span = rail.y - rail.x - 4.0, n = floor(span / 7.6), pitch = span / n;
    float inside = step(x0, x) * step(x, x0 + span);
    vec4 m = vec4(0.0);

    // The air over the rail glows with the register that sounds there.
    vec4 air = level(x);
    float blend = clamp(0.5 + 0.55 * sin(x * 0.0125 - flow.x * 0.22 + 1.6 * air.y) , 0.0, 1.0);
    float haze = air.y * exp(-h / (7.0 + 30.0 * air.y)) + 0.10 * exp(-h / 5.0) * ends(x, 30.0);
    m.xy += 0.62 * haze * vec2(1.0 - blend, blend) * lit(x);

    // The row behind.
    float back = floor((x - x0) / pitch + 0.5), bx = x0 + back * pitch, far = level(bx).y * (0.7 + 0.6 * hash(back + 91.0));
    float bd = length(vec2(x - bx, h - clamp(h, 0.0, ROOM * 1.12 * far))) - 0.6;
    m.xy += 0.30 * smoothstep(1.7, -0.6, bd) * smoothstep(0.0, 0.04, far) * vec2(blend, 1.0 - blend) * lit(bx) * inside;

    // The rods.
    float id = clamp(floor((x - x0) / pitch), 0.0, n - 1.0), cx = (floor((x0 + (id + 0.5) * pitch) / fine) + 0.5) * fine;
    vec4 l = level(cx);
    float own = 0.70 + 0.46 * hash(id), tall = 1.5 + ROOM * min(l.x * own, 1.08), side = (x - cx) / 2.0;
    float d = length(vec2(x - cx, h - clamp(h, 0.0, tall))) - 2.0;
    float cover = clamp(0.5 - d / fine, 0.0, 1.0) * inside, up = clamp(h / max(tall, 1.0), 0.0, 1.0);
    float shine = lit(cx), tip = exp(-max(tall - h, 0.0) / 7.0) * smoothstep(0.02, 0.12, l.x);
    float body = 0.30 + 0.62 * up * up + 0.42 * exp(-h / 6.0) + 0.75 * tip;
    float hue = clamp(blend * 0.7 + 0.42 * side + 0.35 * up - 0.12, 0.0, 1.0);
    float facet = 0.62 + 0.5 * side * side;                     // hollow: its walls carry the light
    m.xy += cover * body * facet * shine * vec2(1.0 - hue, hue) * 1.35;
    m.w += cover * (0.20 * smoothstep(-0.2, -0.9, side) * (0.35 + up) + 0.22 * tip) * shine;

    // The thrown tip and the thread of light it leaves.
    float heat = water(cx).w, crest = 6.0 + ROOM * min(l.z * own, 1.12);
    float cd = roundBox(vec2(x - cx, h - crest), vec2(2.0, 1.15), 1.0);
    float cap = clamp(0.5 - cd / fine, 0.0, 1.0) * inside * smoothstep(0.015, 0.06, l.z);
    m += cap * shine * vec4((1.0 - hue) * 0.7 * (1.0 - heat), hue * 0.7 * (1.0 - heat), 1.7 * heat, 0.22 + 0.25 * heat);
    m.z += 0.55 * heat * exp(-max(cd, 0.0) / 2.6) * inside * shine;
    m.z += 0.5 * heat * step(tall, h) * step(h, crest) * (1.0 - smoothstep(0.4, 1.3, abs(x - cx))) * inside * shine;

    pour(m * mirror * (1.0 - 0.45 * still), s);
}
