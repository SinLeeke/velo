#version 440
// «Fluido»: the ink. The water carries it; the cover stains what lies under it with the colour the
// art has at that point of the outline, and it leaves from there; slowly it fades towards the
// room's own masses, so after minutes the room is neither empty nor one flat colour.
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 uv;
layout(location = 1) in vec4 hitA;
layout(location = 2) in vec4 hitB;
layout(location = 3) in vec4 hitC;
layout(location = 4) in vec3 power;
layout(location = 0) out vec4 fragColor;

#include "fluid_step.glsl"
#include "room.glsl"
#include "fluid.glsl"

layout(binding = 1) uniform sampler2D flowMap;
layout(binding = 2) uniform sampler2D inkMap;
layout(binding = 3) uniform sampler2D roomMap;
layout(binding = 4) uniform sampler2D blur;

const float FADE = 12.0;         // seconds the room takes to forget a stain
const float HEAT = 0.85;         // seconds a hit stays hot (it freezes glowing when the music stops)
const float SPARK = 0.0175;      // age (of a hit's life) while its thread is laid: one or two steps

vec4 pigment(float t, float d, float w) { return vec4(d * (1.0 - t), d * t, 0.0, w); }

// What the cover pours at the outline's point c: the blend the art leans to right there and how
// bright it is, in fine threads and in waves with the music (that is what draws the ribbons).
vec4 stain(vec2 c, vec2 n, float wave, float turn) {
    vec2 at = (c - 0.10 * cover.z * n - cover.xy) / (2.0 * cover.zw) + 0.5;
    vec3 k = toLab(toLinear(texture(blur, clamp(at, 0.02, 0.98)).rgb));
    vec3 a = toLab(toLinear(tintA.rgb)), b = toLab(toLinear(tintB.rgb));
    // Only a colour with a hue of its own leans; black and white split evenly.
    vec2 axis = b.yz - a.yz, off = k.yz - 0.5 * (a.yz + b.yz);
    float own = hasArt * smoothstep(0.015, 0.06, length(k.yz));
    float lean = own * clamp(dot(off, axis) / max(dot(axis, axis), 0.002), -0.45, 0.45);
    float threads = boil(c * 24.0, 2.0 * turn) + 0.6 * boil(c * 57.0, -3.0 * turn);
    // Whole stretches of the outline take turns: this blend or the other, loaded or dark.
    float t = smoothstep(0.12, 0.88, 0.5 + 0.6 * lean + 1.1 * boil(c * 3.1 + 3.0, 4.0 * turn) + 0.18 * threads);
    float bright = mix(0.5, smoothstep(0.05, 0.85, k.x), hasArt);
    float w = 0.10 + 0.32 * bright + 0.46 * boil(c * 3.7 + 11.0, 3.0 * turn) + 0.12 * threads + wave;
    return pigment(t, 0.85 + 0.25 * bright + 0.15 * threads, clamp(w, 0.02, 1.2));
}
float arc(vec2 c, vec4 hit) {
    vec2 d = c - hit.xy;
    return exp(-dot(d, d) / 0.020);
}

void main() {
    vec2 wide = vec2(aspect, 1.0);
    vec2 p = uv * wide;
    vec4 own = texture(roomMap, uv);
    if (seed > 0.5) {
        // As if it had been flowing for a while: folded three times, ribbons away from the cover.
        vec2 q = p;
        q += 0.110 * swirl(1.9 * q + 5.0, 0.37);
        q += 0.045 * swirl(4.3 * q, 0.11);
        q += 0.014 * swirl(9.7 * q, 0.73);
        float away = max(rim(q, cover, corner), 0.0);
        vec2 n = rimNormal(q, cover, corner);
        float ribbon = 0.5 + 0.5 * sin(34.0 * sqrt(away + 0.02) + 3.0 * boil(2.0 * q, 0.0));
        vec4 out_ = stain(q - n * away, n, 0.55 * ribbon * ribbon, 0.21 + 0.6 * away);
        fragColor = mix(out_, pigment(own.z, 0.9, own.w), smoothstep(0.05, 0.75, away));
        return;
    }

    // A new cover spills in tongues, not as a frame that grows.
    float spill = drag.w > 0.0 ? 1.0 + 1.5 * boil(1.4 * normalize(p - cover.xy + 1e-4) + 2.2 * p, spin) : 1.0;
    vec2 v = smoothRead(flowMap, uv, flowCell).xy + spring(p, cover, breath() * max(spill, 0.1));
    float calm = calmAt(p);
    // Finer wisps than the water's grid can hold, where it already moves; the treble shakes them.
    v += (0.035 * length(v) + 0.004 * tones.z * (1.0 - still)) * (1.0 - 0.85 * calm) * own.xy;
    vec2 back = uv - dt * v / wide;
    vec4 ink = sharpRead(inkMap, back, inkCell);
    // Under the text the finest folds dissolve: wide, soft masses.
    if (calm > 0.0)
        ink = mix(ink, 0.5 * (texture(inkMap, back - 0.75 * inkCell) + texture(inkMap, back + 0.75 * inkCell)), (1.0 - exp(-dt * 5.0 * calm)) * (1.0 - still));

    ink += (pigment(own.z, 0.9, own.w) - ink) * vec4(1, 1, 0, 1) * (1.0 - exp(-dt * (1.0 - still) * (1.0 + 3.0 * drag.w) / FADE));
    ink.z *= exp(-dt * (1.0 - still) / HEAT);

    float edge = rim(p, cover, corner);
    if (edge < 0.03) {
        vec2 n = rimNormal(p, cover, corner);
        vec2 c = p - n * edge;
        float under = smoothstep(0.004, -0.010, edge) * (1.0 - still);
        ink = mix(ink, stain(c, n, 0.75 * pulse.y + 0.12 * pulse.z + 0.35 * drag.w, spin), 1.0 - exp(-dt * (16.0 + 40.0 * drag.w) * under));
        vec3 fresh = step(waves.xyz, vec3(SPARK));
        float strike = max(step(0.975, drag.w) * smoothstep(0.05, 0.30, boil(c * 5.0 + 2.0, spin)), max(fresh.x * arc(c, hitA), max(fresh.y * arc(c, hitB), fresh.z * arc(c, hitC))));
        ink.z = max(ink.z, 1.5 * strike * exp(-pow((edge - 0.006) / 0.0050, 2.0)));
    }
    fragColor = clamp(ink, 0.0, 2.0);
}
