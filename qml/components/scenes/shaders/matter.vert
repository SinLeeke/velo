#version 440
#extension GL_GOOGLE_include_directive : require

// The crystals of «Materia»: the walls of the geode, big quartz that grows in from the edges of the
// window, and a crown of it that grows out from under the cover. One quad each. The mesh is a ribbon two vertices wide
// (GridMesh 1 x n) with four rows a crystal: a corner twice, the foot, the tip and a corner twice,
// so what joins two of them has no area. Drawn in order: the walls, then the crown (long ones behind).
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 at;        // px of the scene
layout(location = 1) out vec2 body;      // px on the crystal: across, and along from its foot
layout(location = 2) out vec4 ridges;    // the four edges in sight, radians round its axis
layout(location = 3) out vec4 shoulders; // where each one bends to the tip, px along
layout(location = 4) out vec4 build;     // half width, length, tip across, width at the tip (1 = same)
layout(location = 5) out vec4 axis;      // where it points; how much it leans to the eye; its seed
layout(location = 6) out vec4 state;     // on the walls; blur, px; how far the music carried it; the part of the music it hears
layout(location = 7) out vec4 struck;    // how much each of the last three beats hit it; its depth 0..1
layout(location = 8) out vec4 sparks;

#include "glass.glsl"
#include "room.glsl"

const float WALLS = 30.0;
const float CLUSTERS = 8.0;
const float ROOT = 0.60;                 // of half the cover: the part hidden under it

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
    float crown = shards - WALLS, k = j - WALLS;
    bool wall = k < 0.0;
    vec2 cc = centre(), foot, dir;
    float len, wide, lean, blur = 1.0, depth, heard, hit;
    vec3 hits;

    if (!wall) {
        // Three sizes, the long ones behind. Each size hears its own part of the music: the long ones
        // the bass, the middle ones the voice, the small ones the treble.
        float t = (k + 0.5) / crown;
        float turn0 = fract(0.07 + k * 0.6180340);
        // They grow in clusters: each one fans out from its own middle, where the longest stand.
        float cluster = floor(turn0 * CLUSTERS);
        vec4 own = hash4(cluster + 401.0);
        float mid = (cluster + 0.5 + 0.5 * (own.x - 0.5)) / CLUSTERS, off = (turn0 - mid) * CLUSTERS;
        turn0 = mid + off * 0.62 / CLUSTERS;
        float peak = mix(1.0, 1.28 - 1.15 * abs(off), 0.75) * mix(0.82, 1.22, own.y);
        vec2 rim = rimAt(turn0) - cc;
        dir = normalize(rim);
        if (t < 0.22)      { len = 0.95 + 0.50 * a.x; wide = 0.140 + 0.110 * a.y; heard = beat.y * wake; }
        else if (t < 0.58) { len = 0.50 + 0.32 * a.x; wide = 0.070 + 0.055 * a.y; heard = voice; }
        else               { len = 0.20 + 0.22 * a.x; wide = 0.045 + 0.040 * a.y; heard = music.z * wake; }
        len *= peak;
        depth = t;

        // The beat: what was struck shoots out and opens away from the blow.
        vec3 gap = fract(turn0 - spots.xyz + 0.5) - 0.5;
        hits = vec3(blow(waves.x), blow(waves.y), blow(waves.z)) * (0.42 + 0.58 * exp(-gap * gap * 34.0)) * wake;
        hit = hits.x + hits.y + hits.z;
        float fan = dot(hits, sign(gap) * exp(-gap * gap * 60.0)) * 0.30;
        // The voice combs them, in a wave that runs round the crown.
        float comb = (0.035 + 0.15 * voice) * sin(TAU * (2.0 * turn0 - 3.0 * flow) + 2.0 * a.w);
        dir = spun(dir, 0.75 * off + 0.40 * (own.z - 0.5) + 0.22 * (a.z - 0.5) + fan + comb);

        len *= h * (1.0 + 0.30 * heard + 0.10 * swell);
        wide *= h;
        // They keep short where there is text to read.
        vec2 tip = rim + cc + dir * len;
        len *= 1.0 - 0.62 * max(quiet(tip, quietA, 90.0), quiet(rim + cc + 0.5 * dir * len, quietA, 60.0));
        len = len * (1.0 - 0.28 * quiet(tip, quietB, 120.0)) + ROOT * h;
        foot = cc + rim * (1.0 - ROOT) + dir * h * (0.07 * jelly + 0.62 * hit * (0.55 + 0.45 * b.x));
        lean = 0.55 * b.y + 0.35 * hit;
    } else {
        // Along the four sides of the window, the big ones behind; none where the crown already is.
        depth = (j + 0.5) / WALLS;
        heard = voice;
        float u = fract(0.11 + j * 0.6180340) * 2.0 * (area.x + area.y);
        vec2 p, inward;
        if (u < area.x)                            { p = vec2(u, 0.0); inward = vec2(0.0, 1.0); }
        else if (u < area.x + area.y)              { p = vec2(area.x, u - area.x); inward = vec2(-1.0, 0.0); }
        else if (u < 2.0 * area.x + area.y)        { p = vec2(2.0 * area.x + area.y - u, area.y); inward = vec2(0.0, -1.0); }
        else                                       { p = vec2(0.0, 2.0 * (area.x + area.y) - u); inward = vec2(1.0, 0.0); }
        vec2 toCover = normalize(cc - p);
        dir = spun(normalize(inward + 0.55 * toCover), 0.95 * (a.z - 0.5) + 0.05 * sin(TAU * (flow + a.w)) * (1.0 + 2.0 * voice));
        float clear = smoothstep(0.9, 2.3, length(p - cc) / h - 1.0);
        hits = vec3(blow(waves.x), blow(waves.y), blow(waves.z)) * wake;
        hit = 0.30 * (hits.x + hits.y + hits.z);
        hits *= 0.35;
        len = h * (mix(1.45, 0.62, depth) * (0.75 + 0.5 * a.x)) * clear * step(0.35, clear) * (1.0 + 0.10 * voice + 0.10 * swell);
        wide = min(h * mix(0.30, 0.13, depth) * (0.75 + 0.5 * a.y), 0.24 * len);
        foot = p - dir * h * (0.22 - 0.30 * hit);
        lean = 0.5 * b.y;
        blur = mix(2.6, 1.4, depth);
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

    float taper = 0.60 + 0.42 * b.w;
    vec2 size = vec2(1.32 * wide + 2.0 + blur, len + 4.0 + 2.0 * blur);
    body = vec2(g.x * size.x, g.y * size.y - 2.0 - blur);
    at = foot + vec2(-dir.y, dir.x) * body.x + dir * body.y;
    build = vec4(wide, len, 0.5 * wide * (c.y - 0.5), taper);
    axis = vec4(dir, lean, j);
    state = vec4(wall ? 1.0 : 0.0, blur, hit, heard);
    struck = vec4(hits, depth);
    sparks = vec4(cc + (rimAt(beat.w) - cc) * 1.35, cc + (rimAt(0.5 - beat.w * 0.7) - cc) * 1.6);
    // One with no room to grow is not drawn at all.
    gl_Position = len < 0.05 * h ? vec4(2.0, 2.0, 0.0, 1.0) : qt_Matrix * vec4(at, 0.0, 1.0);
}
