#version 440
// «Fluido»: what the room does by itself, slow and wide, so a small grid is enough. Fine wisps of
// current xy and the two masses the ink fades towards: which blend z, how much light w.
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 uv;
layout(location = 0) out vec4 fragColor;

#include "fluid_step.glsl"
#include "fluid.glsl"

void main() {
    vec2 p = uv * vec2(aspect, 1.0);
    vec2 q = vec2(boil(0.95 * p + 1.7, spin), boil(0.95 * p + 9.2, -spin));
    vec2 r = 0.9 * p + 0.85 * q;
    float t = smoothstep(0.24, 0.76, 0.5 + 0.9 * boil(1.15 * r + 4.0, spin));
    float w = 0.52 + 0.46 * boil(1.9 * r + 21.0, spin) + 0.12 * boil(5.0 * r, 2.0 * spin);
    fragColor = vec4(swirl(9.0 * p, 6.0 * spin), t, clamp(w, 0.10, 1.0));
}
