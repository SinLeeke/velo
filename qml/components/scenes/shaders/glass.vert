#version 440
#extension GL_GOOGLE_include_directive : require

// Where each mass of glass is, worked out once per frame (the same at the four corners).
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 at;
layout(location = 1) out vec4 drop0;
layout(location = 2) out vec4 drop1;
layout(location = 3) out vec4 drop2;
layout(location = 4) out vec4 drop3;
layout(location = 5) out vec4 headR;
layout(location = 6) out vec4 tailR;
layout(location = 7) out vec4 sparks;
layout(location = 8) out vec4 strikeAB;
layout(location = 9) out vec4 strikeC;

#include "glass.glsl"

// `out0` 0: under the cover, just inside its rim; 1: out in the room, near the window's edge.
vec2 path(float angle, float out0, float r)
{
    vec2 c = centre(), dir = vec2(cos(angle), sin(angle));
    vec2 side = smoothstep(-0.5, 0.5, dir);
    vec2 room = mix(c, area - c, side);
    vec2 far = dir * (room - 0.35 * r);
    return c + mix(dir * max(0.0, halfSide() - r), far, out0);
}

// One life: the head leaves the cover, the tail lets go, they roam, and melt back in.
void drop(float i, float size, float rate, out vec4 seg, out float ra, out float rb)
{
    float life = roam * rate + i * 0.25;
    float s = fract(life), turnNo = floor(life);
    float voice = music.y * wake, jelly = music.x * wake;
    // Births are a golden angle apart, so those in the room are never together; and where the
    // window has more room (the lyrics' side) they stay longer.
    float angle = TAU * (0.05 + (4.0 * turnNo - i) * 0.381966 + 0.24 * s);
    vec2 c = centre();
    float lean = clamp((area.x - 2.0 * c.x) / area.x, -0.6, 0.6);
    angle -= lean * 1.1 * sin(angle);
    float headOut = smoothstep(0.0, 0.42, s) * (1.0 - smoothstep(0.66, 1.0, s));
    float tailOut = smoothstep(0.22, 0.54, s) * (1.0 - smoothstep(0.56, 0.90, s));
    float r = halfSide() * size * (0.80 + 0.20 * headOut);
    ra = r * (1.0 + 0.22 * jelly);
    rb = r * mix(0.36, 0.66, tailOut) * (1.0 + 0.30 * jelly) * (1.0 - 0.18 * voice);
    seg.xy = path(angle + 0.50 * headOut, headOut * (0.86 + 0.14 * voice), ra);
    seg.zw = path(angle + 0.50 * tailOut - 0.25 * voice * headOut, tailOut * (0.80 - 0.10 * voice), rb);
}

void main()
{
    float h = halfSide();
    at = qt_MultiTexCoord0 * area;
    drop(0.0, 0.70, 1.0, drop0, headR.x, tailR.x);
    drop(1.0, 0.50, 1.0, drop1, headR.y, tailR.y);
    drop(2.0, 0.84, 1.0, drop2, headR.z, tailR.z);
    drop(3.0, 0.44, 1.0, drop3, headR.w, tailR.w);

    strikeAB = vec4(rimAt(spots.x), rimAt(spots.y));
    strikeC.xy = rimAt(spots.z);
    strikeC.z = h * (0.09 + 0.19 * music.x * wake + 0.05 * music.w * wake);
    strikeC.w = h * 0.19;

    sparks.xy = centre() + (rimAt(beat.w) - centre()) * 1.25;
    sparks.zw = centre() + (rimAt(0.5 - beat.w * 0.7) - centre()) * 1.6;
    gl_Position = qt_Matrix * qt_Vertex;
}
