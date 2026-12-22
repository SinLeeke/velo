#version 440
#extension GL_GOOGLE_include_directive : require
// Everything that depends only on the clock is worked out here, four times per frame, and
// reaches every pixel as a constant.
#include "reveal.glsl"

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 uv;
layout(location = 1) out vec4 front;   // radius, lobe height, drip length, rim width
layout(location = 2) out vec4 drop0;   // centre x, y (from the origin), radius, 1 = the pop drop
layout(location = 3) out vec4 drop1;
layout(location = 4) out vec4 drop2;
layout(location = 5) out vec4 light;   // open 0..1, tail 0..1, seam travel, life of the edge

// The way the ink measures distance: down is nearer (it falls).
float metric(vec2 q)
{
    float r = length(q);
    float down = max(q.y, 0.0) / max(r, 1.0);
    return r * (1.0 - 0.20 * (1.0 - dawn) * down * down);
}

// Starts at full speed, brakes softly.
const float BRAKE = 2.1;
float travel(float x) { return 1.0 - pow(1.0 - clamp(x, 0.0, 1.0), BRAKE); }
float arrival(float e) { return 1.0 - pow(1.0 - clamp(e, 0.0, 1.0), 1.0 / BRAKE); }

// A drop leaves the front when it is `gap` short of `land`, glides there, and waits to be caught.
vec4 loose(vec2 dir, float land, float gap, float rad, float far, float pop)
{
    float from = max(land - gap, 0.0);
    float t0 = arrival(from / far);
    float t1 = arrival((land + rad) / far);
    float s = clamp((t - t0) / max(t1 - t0, 1e-3), 0.0, 1.0);
    float out1 = 1.0 - pow(1.0 - s, 2.6);
    float at = mix(from - rad * 1.4, land, out1);
    vec2 c = dir * at;
    // Ink drops fall while they fly, sparks of light rise.
    c.y += (dawn > 0.5 ? -0.35 : 0.55) * gap * s * s;
    float r = rad * smoothstep(0.0, 0.12, s) * step(1e-4, s);
    return vec4(c, r, pop);
}

void main()
{
    uv = qt_MultiTexCoord0;
    vec2 c0 = -origin, c1 = vec2(size.x, 0.0) - origin, c2 = vec2(0.0, size.y) - origin, c3 = size - origin;
    float reach = max(max(metric(c0), metric(c1)), max(metric(c2), metric(c3)));
    // Past the far corner by its own depth, so nothing is left to pop away at the end.
    float far = reach + rim * 1.6 + push;
    float e = travel(t);
    float bead = bud * 1.12 * (1.0 - pow(1.0 - gather, 3.0));
    float R = mix(bead, far, e);
    float grown = smoothstep(bud, bud + 260.0 * rim / 34.0, R);
    float ending = 1.0 - smoothstep(0.80, 1.0, e);
    float lobes = mix(0.15, 0.07, dawn) * min(R, 620.0 * rim / 34.0) * grown * mix(0.45, 1.0, ending);
    float drips = (1.0 - dawn) * 4.6 * rim * grown * ending;
    front = vec4(R, lobes, drips, min(rim, R * 0.92));

    // Towards the middle of the window, fanned out.
    vec2 aim = size * vec2(0.5, 0.58) - origin;
    aim = length(aim) < 1.0 ? vec2(0.0, 1.0) : normalize(aim);
    float turn = (fract(seed * 7.13) - 0.5) * 0.3;
    float w0 = 0.10 + turn, w1 = -0.52 + turn, w2 = 0.55 + turn;
    vec2 d0 = mat2(cos(w0), sin(w0), -sin(w0), cos(w0)) * aim;
    vec2 d1 = mat2(cos(w1), sin(w1), -sin(w1), cos(w1)) * aim;
    vec2 d2 = mat2(cos(w2), sin(w2), -sin(w2), cos(w2)) * aim;
    drop0 = loose(d0, reach * 0.40, drop * 7.0, drop, far, 1.0);
    drop1 = loose(d1, reach * 0.30, drop * 5.5, drop * 0.68, far, 0.0);
    drop2 = loose(d2, reach * 0.58, drop * 7.5, drop * 0.82, far, 0.0);

    light = vec4(smoothstep(0.0, 0.07, t), ending, t, grown);
    gl_Position = qt_Matrix * qt_Vertex;
}
