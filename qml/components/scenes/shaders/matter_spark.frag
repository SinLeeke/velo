#version 440
#extension GL_GOOGLE_include_directive : require

// What the crystals of «Materia» throw (matter.vert, `stage` 2), as light added to the picture: a
// star of four hair-thin arms at a tip, or a splinter of glass that flashes as it spins.
layout(location = 0) in vec2 at;
layout(location = 1) in vec2 body;       // -1..1 on its quad
// Direct3D pairs these by order: they have to be the first ones matter.vert writes, with none skipped.
layout(location = 2) in vec4 inner;      // splinter 1, star 0; how struck; how bright; its seed
layout(location = 3) in vec4 span;       // x: half its size, px
layout(location = 0) out vec4 fragColor;
#define MATTER
#include "glass.glsl"
#include "room.glsl"

void main()
{
    vec3 accent = toLinear(pop.rgb), silver = mix(vec3(1.0), toLinear(colorA.rgb) / max(lumOf(toLinear(colorA.rgb)), 0.1), 0.25);
    float bright = inner.z * step(-1e5, at.x), px = 1.0 / max(span.x * unit, 0.5);
    vec3 light;
    if (inner.x > 0.5) {
        vec2 q = abs(body);
        float edge = 1.0 - q.x - q.y;                    // a rhomb with one lit half
        float flash = 0.18 + 0.30 * step(0.0, body.x) + 2.0 * inner.y;
        light = mix(silver, accent * 1.6, step(0.72, inner.w)) * smoothstep(0.0, 2.0 * px, edge) * flash * bright;
    } else {
        // A little tilted: a lens never sits quite straight.
        vec2 p = vec2(0.966 * body.x + 0.259 * body.y, 0.966 * body.y - 0.259 * body.x) , q = abs(p);
        float r = length(p), thin = max(1.1 * px, 0.010), room0 = max(1.0 - r, 0.0);
        float arms = thin / (thin + q.y) * exp(-4.2 * q.x) + 0.75 * thin / (thin + q.x) * exp(-5.2 * q.y);
        vec2 d = vec2(p.x + p.y, p.x - p.y) * 0.7071;
        arms += 0.35 * thin / (thin + abs(d.y)) * exp(-11.0 * abs(d.x)) + 0.35 * thin / (thin + abs(d.x)) * exp(-11.0 * abs(d.y));
        float heart = exp(-r * r * 1100.0) * 1.8 + 0.05 * exp(-r * r * 30.0);
        light = (mix(silver, accent * 1.8, 0.75 * min(inner.y, 1.0)) * (1.35 * arms + 0.05 * exp(-r * r * 26.0)) + silver * heart) * bright * room0 * room0;
    }
    light = 1.0 - exp(-light);
    fragColor = vec4(toSrgb(light) * mix(0.75, 1.0, dark), 0.0) * qt_Opacity;
}
