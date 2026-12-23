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
layout(location = 3) out vec4 drop1;   // …w here: size of folds and lobes (they grow with the window)
layout(location = 4) out vec4 drop2;
layout(location = 5) out vec4 light;   // open 0..1, ending 1..0, length of the wave, life of the edge

// The way the ink measures distance: down is nearer (it falls).
float metric(vec2 q)
{
    float r = length(q);
    float down = max(q.y, 0.0) / max(r, 1.0);
    return r * (1.0 - 0.20 * (1.0 - dawn) * down * down);
}

// The front starts at full speed and brakes softly. The end of the wave leaves later and goes
// almost steadily, so it catches up with the front: the colour is spent, not cut.
const float BRAKE = 1.75;
const float SPENT = 1.45;
float travel(float x) { return 1.0 - pow(1.0 - clamp(x, 0.0, 1.0), BRAKE); }
float arrival(float e) { return 1.0 - pow(1.0 - clamp(e, 0.0, 1.0), 1.0 / BRAKE); }

// A drop leaves the front when it is `gap` short of `land`, glides there, and waits to be caught.
// w: 1 until the front swallows it, then it dissolves (the colour of the pop drop goes with it).
vec4 loose(vec2 dir, float land, float gap, float rad, float far, float R)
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
    return vec4(c, r, 1.0 - smoothstep(0.0, rad * 3.5, R - metric(c)));
}

void main()
{
    uv = qt_MultiTexCoord0;
    float unit = rim / 34.0;
    vec2 c0 = -origin, c1 = vec2(size.x, 0.0) - origin, c2 = vec2(0.0, size.y) - origin, c3 = size - origin;
    float reach = max(max(metric(c0), metric(c1)), max(metric(c2), metric(c3)));
    float fold = max(unit, reach / 1250.0);
    // Past the far corner, so nothing is left to pop away at the end.
    float far = reach * 1.10 + push;
    float e = travel(t);
    float bead = bud * 1.12 * (1.0 - pow(1.0 - gather, 3.0));
    float R = mix(bead, far, e);
    float grown = smoothstep(bud, bud + 260.0 * unit, R);
    float ending = 1.0 - smoothstep(0.62, 0.92, e);
    float lobes = mix(0.17, 0.07, dawn) * min(R, 620.0 * fold) * grown;
    float drips = (1.0 - dawn) * 3.2 * rim * grown;
    front = vec4(R, lobes, drips, min(rim, R * 0.50));

    // Towards the middle of the window, fanned out.
    vec2 aim = size * vec2(0.5, 0.58) - origin;
    aim = length(aim) < 1.0 ? vec2(0.0, 1.0) : normalize(aim);
    float turn = (fract(seed * 7.13) - 0.5) * 0.3;
    float w0 = 0.10 + turn, w1 = -0.52 + turn, w2 = 0.55 + turn;
    vec2 d0 = mat2(cos(w0), sin(w0), -sin(w0), cos(w0)) * aim;
    vec2 d1 = mat2(cos(w1), sin(w1), -sin(w1), cos(w1)) * aim;
    vec2 d2 = mat2(cos(w2), sin(w2), -sin(w2), cos(w2)) * aim;
    drop0 = loose(d0, reach * 0.42, drop * 8.0, drop, far, R);
    drop1 = loose(d1, reach * 0.30, drop * 6.5, drop * 0.68, far, R);
    drop2 = loose(d2, reach * 0.60, drop * 8.5, drop * 0.82, far, R);

    drop1.w = fold;

    // Where the wave ends. Shorter than its own radius while it is small: the button shows again
    // soon, with its new face.
    float last = far * 1.04 * pow(t, SPENT);
    light = vec4(smoothstep(0.0, 0.07, t), ending, clamp(min(R - last, reach * wave), 1.0, max(R * 0.80, 1.0)), grown);
    gl_Position = qt_Matrix * qt_Vertex;
}
