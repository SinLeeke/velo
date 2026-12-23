#version 440
#extension GL_GOOGLE_include_directive : require

// The sea of light behind the glass, and what the glass does to it: its shadow and the light it
// gathers (caustics). Drawn small (GlassScene.seaScale) and in linear light.
layout(location = 0) out vec4 fragColor;
#include "glass.glsl"
#include "room.glsl"
#include "glass_tone.glsl"
#include "glass_field.glsl"
layout(binding = 1) uniform sampler2D artNow;
layout(binding = 2) uniform sampler2D artBefore;
#include "glass_light.glsl"

void main()
{
    float h = halfSide(), bass = beat.y * wake;
    vec2 p = at;
    vec3 light;
    vec3 sea = roomLight(p, light);

    // The glass stands off the wall: its shadow falls down and to the right, and in it the light
    // it has gathered, brightest where the far edge focuses it.
    vec2 fall = h * vec2(0.13, 0.24);
    Glass g = glassAt(p - fall);
    float body = 1.0 - smoothstep(-0.16 * h, 0.10 * h, g.d);
    float inner = g.d / h;
    float focus = max(dot(normalize(g.g + 1e-5), normalize(fall)), 0.0);
    vec2 band = (vec2(inner) + vec2(0.10, 0.30)) / vec2(0.055, 0.12);
    band = exp(-band * band);
    float gather = band.x * focus * focus + 0.45 * band.y * focus;
    sea *= 1.0 - (dark > 0.5 ? 0.70 : 0.20) * body;
    float threads = body * web((p - centre()) / h * 3.4 + g.g * 1.5, TAU * flow * 1.5) * (0.25 + 0.75 * focus);
    sea += (gather + 0.35 * threads) * (dark > 0.5 ? 0.80 : 0.35) * (0.6 + 0.6 * bass) * mix(light, vec3(lumOf(light)), 0.15);
    fragColor = vec4(sea, 1.0);
}
