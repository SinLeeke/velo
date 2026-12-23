#version 440
// Finds once per step where the last three hits leave the cover: place xy, way out zw, strength.
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 uv;
layout(location = 1) out vec4 hitA;
layout(location = 2) out vec4 hitB;
layout(location = 3) out vec4 hitC;
layout(location = 4) out vec3 power;

#include "fluid_step.glsl"
#include "fluid.glsl"

vec4 strike(float turns) {
    vec2 dir = vec2(sin(TURN * turns), -cos(TURN * turns));
    vec2 p = cover.xy + dir * 2.0 * length(cover.zw);
    for (int i = 0; i < 6; ++i)
        p -= dir * rim(p, cover, corner);
    // Not straight out: each hit leaves at its own slant, so its plume curls to one side.
    float a = 0.9 * (fract(turns * 7.31) - 0.5);
    vec2 n = normalize(rimNormal(p, cover, corner) + dir);
    return vec4(p, n.x * cos(a) - n.y * sin(a), n.x * sin(a) + n.y * cos(a));
}

void main() {
    uv = qt_MultiTexCoord0;
    hitA = strike(spots.x);
    hitB = strike(spots.y);
    hitC = strike(spots.z);
    power = exp(-9.0 * waves.xyz) * (1.0 - smoothstep(0.35, 0.6, waves.xyz));
    gl_Position = qt_Matrix * qt_Vertex;
}
