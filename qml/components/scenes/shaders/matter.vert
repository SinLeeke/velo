#version 440
#extension GL_GOOGLE_include_directive : require

// The crystals of «Materia»: a crown of long quartz that grows out from under the cover, and a few
// that came loose and cross the room. One quad each. The mesh is a ribbon two vertices wide
// (GridMesh 1 x n) with four rows a crystal: a corner twice, the foot, the tip and a corner twice,
// so what joins two of them has no area. Drawn in order: far ones, the crown (long ones behind),
// and last the few that pass near the eye.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 at;        // px of the scene
layout(location = 1) out vec2 body;      // px on the crystal: across, and along from its foot
layout(location = 2) out vec4 ridges;    // the four edges in sight, radians round its axis
layout(location = 3) out vec4 shoulders; // where each one bends to the tip, px along
layout(location = 4) out vec4 build;     // half width, length, tip across, width at the tip (1 = same)
layout(location = 5) out vec4 axis;      // where it points; how much it leans to the eye; its seed
layout(location = 6) out vec4 state;     // loose; blur, px; alpha; the part of the music it hears
layout(location = 7) out vec4 struck;    // how much each of the last three beats hit it; its depth 0..1
layout(location = 8) out vec4 sparks;

#include "glass.glsl"
#include "room.glsl"

const float LOOSE_FAR = 7.0;
const float LOOSE_NEAR = 4.0;
const float ROOT = 0.36;                 // of half the cover: the part hidden under it

vec4 hash4(float n)
{
    vec4 p = fract(vec4(n) * vec4(0.1031, 0.1030, 0.0973, 0.1099) + vec4(0.13, 0.57, 0.31, 0.79));
    p += dot(p, p.wzxy + 33.33);
    return fract((p.xxyz + p.yzzw) * p.zywx);
}
vec2 spun(vec2 v, float a) { return vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a)); }
// A blow (age 0..1): out in an instant, back slowly.
float blow(float age) { return (1.0 - exp(-16.0 * age)) * exp(-3.4 * age) * (1.0 - age); }

void main()
{
    float row = floor(qt_MultiTexCoord0.y * (4.0 * shards - 1.0) + 0.5);
    float j = floor(row / 4.0), part = row - 4.0 * j;
    vec2 g = vec2(part < 0.5 ? -1.0 : part > 2.5 ? 1.0 : qt_MultiTexCoord0.x * 2.0 - 1.0, part < 1.5 ? 0.0 : 1.0);

    vec4 a = hash4(j + 1.0), b = hash4(j + 101.0), c = hash4(j + 211.0);
    float h = halfSide(), voice = music.y * wake, jelly = music.x * wake, swell = music.w * wake;
    float crown = shards - LOOSE_FAR - LOOSE_NEAR, k = j - LOOSE_FAR;
    bool loose = k < 0.0 || k >= crown;
    vec2 cc = centre(), foot, dir;
    float len, wide, lean, fade = 1.0, blur = 1.0, depth, heard;
    vec3 hits;

    if (!loose) {
        // Three sizes, the long ones behind. Each size hears its own part of the music: the long ones
        // the bass, the middle ones the voice, the small ones the treble.
        float t = (k + 0.5) / crown;
        float turn0 = fract(0.07 + k * 0.6180340);
        turn0 += 0.022 * sin(TAU * 5.0 * turn0) + 0.012 * sin(TAU * 13.0 * turn0 + 1.0);   // they grow in clusters
        vec2 rim = rimAt(turn0) - cc;
        dir = normalize(rim);
        if (t < 0.24)      { len = 0.86 + 0.50 * a.x; wide = len * (0.105 + 0.055 * a.y); heard = beat.y * wake; }
        else if (t < 0.60) { len = 0.46 + 0.32 * a.x; wide = len * (0.140 + 0.070 * a.y); heard = voice; }
        else               { len = 0.20 + 0.22 * a.x; wide = len * (0.200 + 0.100 * a.y); heard = music.z * wake; }
        depth = t;

        // The beat: what was struck shoots out and opens away from the blow.
        vec3 gap = fract(turn0 - spots.xyz + 0.5) - 0.5;
        hits = vec3(blow(waves.x), blow(waves.y), blow(waves.z)) * (0.22 + 0.78 * exp(-gap * gap * 34.0)) * wake;
        float hit = hits.x + hits.y + hits.z;
        float fan = dot(hits, sign(gap) * exp(-gap * gap * 60.0)) * 0.30;
        // The voice combs them, in a wave that runs round the crown.
        float comb = (0.035 + 0.15 * voice) * sin(TAU * (2.0 * turn0 - 3.0 * flow) + 2.0 * a.w);
        dir = spun(dir, 0.42 * (a.z - 0.5) + fan + comb);

        len *= h * (1.0 + 0.22 * heard + 0.10 * swell);
        wide *= h;
        foot = cc + rim * (1.0 - ROOT) + dir * h * (0.03 * jelly + 0.34 * hit * (0.6 + 0.4 * b.x));
        len += ROOT * h;
        // They keep short where there is text to read.
        vec2 tip = foot + dir * len;
        len *= 1.0 - 0.34 * quiet(tip, quietA, 90.0) - 0.16 * quiet(tip, quietB, 120.0);
        lean = 0.55 * b.y + 0.30 * hit;
    } else {
        // Loose: they breathe out into the room and back, slower the farther they are.
        bool near = k >= crown;
        depth = near ? 1.0 : 0.0;
        heard = voice;
        float breath = 0.5 - 0.5 * cos(TAU * (roam * (20.0 + floor(20.0 * a.z)) / 64.0 + a.w));
        float angle = TAU * (fract(0.31 + j * 0.6180340) + roam * (near ? 5.0 : 3.0) / 64.0);
        angle -= clamp((area.x - 2.0 * cc.x) / area.x, -0.6, 0.6) * 0.9 * sin(angle);
        vec2 way = vec2(cos(angle), sin(angle)), side = smoothstep(-0.5, 0.5, way);
        vec3 gap = abs(fract(atan(way.x, -way.y) / TAU - spots.xyz + 0.5) - 0.5);
        hits = vec3(blow(waves.x), blow(waves.y), blow(waves.z)) * exp(-gap * gap * 30.0) * wake;
        float hit = hits.x + hits.y + hits.z;
        vec2 mid = cc + way * max(mix(cc, area - cc, side), vec2(1.5 * h)) * (mix(near ? 0.86 : 0.62, near ? 1.04 : 0.98, breath) + 0.10 * hit);
        len = h * (near ? 0.75 + 0.45 * a.x : 0.34 + 0.30 * a.x);
        wide = len * (0.13 + 0.05 * a.y);
        dir = spun(vec2(1.0, 0.0), TAU * (c.w + roam * (4.0 + floor(9.0 * b.x)) / 64.0) + 0.5 * hit);
        foot = mid - 0.5 * len * dir;
        lean = 0.25 * sin(TAU * (flow + a.w));
        blur = near ? 9.0 : 1.6;
        float text = 1.0 - (1.0 - quiet(mid, quietA, 160.0)) * (1.0 - quiet(mid, quietB, 200.0)) * (1.0 - quiet(mid, quietC, 80.0));
        fade = (near ? 0.75 : 0.9) * (1.0 - (near ? 1.0 : 0.35) * text);
    }

    // A six-sided prism, seen from the side: three faces and the four edges between them, which
    // move as it rocks. Its faces are not equal: no crystal is.
    float roll = TAU * c.x + 0.62 * sin(TAU * (roam * (30.0 + floor(40.0 * b.z)) / 64.0 + b.w)) + 0.35 * heard * (c.y - 0.5);
    float sixth = TAU / 6.0, first = floor(roll / sixth);
    vec4 which = vec4(0.0, 1.0, 2.0, 3.0) - first;
    vec4 uneven = fract(sin(mod(which, 6.0) * 12.9898 + j * 78.233) * 43758.5453) - 0.5;
    ridges = roll - first * sixth + (vec4(0.0, 1.0, 2.0, 3.0) - 2.0) * sixth + 0.62 * uneven;
    float cone = wide * (1.5 + 2.2 * c.z);
    shoulders = len - cone * (1.0 + 0.8 * uneven.wxyz);

    float taper = loose ? 1.0 : 0.60 + 0.42 * b.w;
    vec2 size = vec2(1.32 * wide + 2.0 + blur, len + 4.0 + 2.0 * blur);
    body = vec2(g.x * size.x, g.y * size.y - 2.0 - blur);
    at = foot + vec2(-dir.y, dir.x) * body.x + dir * body.y;
    build = vec4(wide, len, 0.5 * wide * (c.y - 0.5), taper);
    axis = vec4(dir, lean, j);
    state = vec4(loose ? 1.0 : 0.0, blur, fade, heard);
    struck = vec4(hits, depth);
    sparks = vec4(cc + (rimAt(beat.w) - cc) * 1.35, cc + (rimAt(0.5 - beat.w * 0.7) - cc) * 1.6);
    gl_Position = qt_Matrix * vec4(at, 0.0, 1.0);
}
