#version 440
// The scene's three inks in OKLab, once per frame instead of once per pixel.
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 uv;
layout(location = 1) out vec3 labA;
layout(location = 2) out vec3 labB;
layout(location = 3) out vec3 labPop;
layout(location = 4) out vec3 oldA;
layout(location = 5) out vec3 oldB;

#include "fluid_face.glsl"
#include "room.glsl"
#include "fluid.glsl"

const float LOAD = 0.165;      // chroma of a loaded ink (OKLab)

vec2 turned(vec2 v, float a) { return vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a)); }

void inks(vec3 first, vec3 second, out vec3 a, out vec3 b) {
    a = toLab(toLinear(first));
    b = toLab(toLinear(second));
    float ca = length(a.yz), cb = length(b.yz);
    // Covers whose two blends are nearly the same hue: opened a little, each to its own side,
    // so that mixing them shows. Greys (no hue of their own) stay grey.
    float hue = smoothstep(0.012, 0.030, min(ca, cb));
    float apart = atan(a.y * b.z - a.z * b.y, dot(a.yz, b.yz));
    float open = 0.5 * max(0.0, 0.40 - abs(apart)) * (apart < 0.0 ? -1.0 : 1.0) * hue;
    a.yz = turned(a.yz, -open);
    b.yz = turned(b.yz, open);
    // Loaded as ink is: the same hue with more chroma.
    a.yz *= mix(1.0, clamp(LOAD / max(ca, 1e-3), 1.0, 3.7), smoothstep(0.012, 0.035, ca));
    b.yz *= mix(1.0, clamp(LOAD / max(cb, 1e-3), 1.0, 3.7), smoothstep(0.012, 0.035, cb));
}

void main() {
    uv = qt_MultiTexCoord0;
    inks(tintA.rgb, tintB.rgb, labA, labB);
    inks(lastA.rgb, lastB.rgb, oldA, oldB);
    labPop = toLab(toLinear(mix(lastPop.rgb, tintPop.rgb, sweep)));
    gl_Position = qt_Matrix * qt_Vertex;
}
