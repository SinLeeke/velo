#version 440
// «Fluido» 1/5: the water carries its own speed and takes the music's pushes.
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 uv;
layout(location = 1) in vec4 hitA;
layout(location = 2) in vec4 hitB;
layout(location = 3) in vec4 hitC;
layout(location = 4) in vec3 power;
layout(location = 0) out vec4 fragColor;

#include "fluid_step.glsl"
#include "fluid.glsl"

layout(binding = 1) uniform sampler2D flowMap;

const float JET = 10.5;         // push of a hit, heights/s2 ...
const float JET_SIZE = 0.050;   // ... and how wide its mouth is
const float CURL = 7.0;         // keeps the eddies alive (vorticity confinement)
const float DRIFT = 0.055;      // the slow currents of the whole room, heights/s

vec2 jet(vec2 p, vec4 hit, float strength) {
    vec2 d = p - hit.xy;
    return hit.zw * strength * exp(-dot(d, d) / (JET_SIZE * JET_SIZE));
}

void main() {
    vec2 wide = vec2(aspect, 1.0);
    vec2 p = uv * wide;
    vec4 here = texture(flowMap, uv);
    if (seed > 0.5)
        here = vec4(0.0);
    vec2 v = seed > 0.5 ? DRIFT * swirl(1.3 * p, spin) : texture(flowMap, uv - dt * (here.xy + spring(p, cover, breath())) / wide).xy;

    float l = abs(texture(flowMap, uv - vec2(flowCell.x, 0)).z), r = abs(texture(flowMap, uv + vec2(flowCell.x, 0)).z);
    float u = abs(texture(flowMap, uv - vec2(0, flowCell.y)).z), d = abs(texture(flowMap, uv + vec2(0, flowCell.y)).z);
    vec2 g = vec2(r - l, d - u);
    g /= length(g) + 0.002;
    v += dt * CURL * here.z * vec2(g.y, -g.x);

    // The hits, from the outline outwards.
    float loud = 0.45 + 0.55 * pulse.z;
    v += dt * JET * loud * (jet(p, hitA, power.x) + jet(p, hitB, power.y) + jet(p, hitC, power.z));

    // Between hits the outline keeps breathing: voice and bass push uneven tongues.
    float edge = rim(p, cover, corner);
    vec2 n = rimNormal(p, cover, corner);
    float tongue = boil(p * 5.0, 4.0 * spin) + 0.6 * boil(p * 11.0 + 7.0, 9.0 * spin) * tones.z;
    v += dt * n * tongue * exp(-edge * edge / 0.0016) * (0.25 + 2.2 * tones.y + 1.6 * pulse.z);

    // The room's own currents, stronger in a chorus.
    vec2 current = swirl(1.25 * p + 3.0, spin) + 0.45 * swirl(2.9 * p, -2.0 * spin);
    v += (DRIFT * (0.7 + 1.6 * pulse.x + 0.8 * tones.y) * current - v) * (1.0 - exp(-dt * 0.55));

    // The cover drags the water when it slides; the pointer stirs it.
    v = mix(v, drag.xy, (1.0 - exp(-dt * 9.0)) * smoothstep(0.02, -0.02, edge) * min(1.0, 8.0 * length(drag.xy)));
    vec2 s = p - stir.xy;
    v = mix(v, stir.zw, drag.z * (1.0 - exp(-dt * 14.0)) * exp(-dot(s, s) / 0.0030));

    // Deep, calm water under the text; honey while it settles.
    float calm = calmAt(p);
    v *= exp(-dt * (0.12 + 1.1 * calm + 6.0 * still * still));

    // Walls.
    vec2 wall = smoothstep(vec2(0.0), 3.0 * flowCell, uv) * smoothstep(vec2(0.0), 3.0 * flowCell, 1.0 - uv);
    v = clamp(v, -1.6, 1.6) * wall;
    fragColor = vec4(v, 0.0, 0.92 * here.w);
}
