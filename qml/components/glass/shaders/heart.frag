#version 440
#extension GL_GOOGLE_include_directive : enable
// A heart of liquid glass: blown volume, the two colours folding inside it, a lamp on its shoulder.
// `phase` runs 0..2pi, whole turns only: seamless. `beat` swells it. Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
    float beat;       // 0-1
    float side;       // px
    float shade;      // 0-1: how far from the light it stands
    float lean;       // -1..1: the lamp moves over it
    vec4 lightA;
    vec4 lightB;
    vec4 ink;
};
#include "heart.glsl"
void main() {
    float t = phase, size = 0.70 * (1.0 + 0.085 * beat);
    vec2 p = (qt_TexCoord0 - 0.5) * 2.0 / size, h = vec2(p.x, 0.10 - p.y);
    float px = 2.0 / (side * size), d = heartEdge(h);
    // The shadow it throws on the sleeve.
    float s = 1.0 - smoothstep(-0.12, 0.26, heartEdge(h + vec2(0.0, 0.13)));
    vec4 col = vec4(0.0, 0.0, 0.0, s * s * 0.46);
    float in_ = clamp(0.5 - d / px, 0.0, 1.0);
    if (in_ > 0.0) {
        vec3 n = heartNormal(h * (1.0 - 0.02 * step(-0.02, d)));
        n.y = -n.y;                                                   // y down
        float z = n.z;
        vec2 w = p * 1.5 + 0.25 * n.xy;
        w += 0.42 * vec2(sin(w.y * 2.6 + 2.0 * t), cos(w.x * 2.3 - 3.0 * t));
        w += 0.20 * vec2(sin(w.y * 5.1 - 4.0 * t + 1.0), cos(w.x * 4.7 + 3.0 * t));
        float f = 0.5 + 0.5 * sin(w.x * 2.2 + 1.4 * sin(w.y * 1.8 + t));
        vec3 body = mix(lightA.rgb, lightB.rgb, smoothstep(0.15, 0.85, f));
        // Milk in it, so it stays the light thing on the sleeve.
        body = mix(body, ink.rgb, 0.20 + 0.30 * smoothstep(0.3, 1.0, z));
        vec3 l = normalize(vec3(-0.45 + 0.5 * lean, -0.70, 0.62));
        float day = 0.5 + 0.5 * dot(n, l);
        body *= 0.46 + 0.66 * day * day;
        float rim = pow(1.0 - clamp(n.z, 0.0, 1.0), 2.4);
        body += rim * mix(lightB.rgb, vec3(1.0), 0.35) * (0.20 + 0.45 * smoothstep(-0.2, 0.9, n.y));
        vec3 r = reflect(vec3(0.0, 0.0, -1.0), n);
        body += pow(max(dot(r, l), 0.0), 42.0) * 0.85 + pow(max(dot(r, l), 0.0), 7.0) * 0.16;
        body *= 1.0 - 0.72 * shade;
        col = vec4(body, 1.0) * in_ + col * (1.0 - in_);
    }
    fragColor = col * qt_Opacity;
}
