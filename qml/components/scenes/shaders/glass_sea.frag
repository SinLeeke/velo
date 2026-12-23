#version 440
#extension GL_GOOGLE_include_directive : require

// The light behind the glass, and what the glass does to it: its shadow, and inside it the light it has
// gathered, dyed with its colour (caustics). Drawn small (GlassScene.seaScale) and in linear light.
// Alpha: how far the glass is, seen from the shadow, for the sharp pass to know where it has work.
layout(location = 0) out vec4 fragColor;
#include "bubble.glsl"
#include "room.glsl"
#include "glass_tone.glsl"
layout(binding = 1) uniform sampler2D artNow;
layout(binding = 2) uniform sampler2D artBefore;
#include "glass_light.glsl"
#include "glass_field.glsl"

void main()
{
    float h = halfSide(), bass = beat.y * wake;
    vec2 p = at;
    vec3 light;
    vec3 sea = roomLight(p, light);
    // A cover without colour leaves an even fog: the lamp is narrower, and the dark is dark.
    if (dark > 0.5) {
        float L = lumOf(sea);
        sea *= mix(1.0, 0.45 + 1.5 * smoothstep(0.02, 0.40, L), plain);
    }

    vec2 fall = h * FALL;
    Glass g = glassAt(p - fall);
    float body = 1.0 - smoothstep(-0.16 * h, 0.10 * h, g.d);
    float inner = g.d / h;
    float focus = clamp(1.12 * dot(g.g, normalize(fall)), 0.0, 1.0);     // not normalized: at its heart the slope is 0, and flips
    vec2 band = (vec2(inner) + vec2(0.10, 0.28)) / vec2(0.050, 0.13);
    band = exp(-band * band);
    float gather = 1.25 * band.x * focus * focus + 0.50 * band.y * focus;
    sea *= 1.0 - (dark > 0.5 ? 0.72 : 0.20) * body;
    float threads = body * web((p - centre()) / h * 3.4 + g.g * 1.5, TAU * flow * 1.5) * (0.25 + 0.75 * focus);
    vec3 dye = dyeOf(g.dye, calm(p, 0.5));
    vec3 cast0 = mix(light, dye * (lumOf(light) / max(lumOf(dye), 0.02)), 0.75);
    sea += (gather + 0.40 * threads) * (dark > 0.5 ? 0.85 : 0.35) * (0.7 + 0.5 * bass) * cast0;

    // The hand carries a lamp: on the wall it is only a breath of light.
    vec2 m = (p - hand.xy) / (0.85 * h);
    sea += hand.z * (dark > 0.5 ? 0.085 + 0.05 * hand.w : 0.03) * exp(-dot(m, m)) * light / max(lumOf(light), 0.1);
    fragColor = vec4(sea, clamp(inner, -8.0, 8.0));
}
