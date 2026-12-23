#version 440
#extension GL_GOOGLE_include_directive : require

// The crystals of «Materia»: the walls of the geode, big quartz that grows in from the edges of the
// window, and a crown of it that grows out from under the cover. One quad each. The mesh is a ribbon two vertices wide
// (GridMesh 1 x n) with four rows a crystal: a corner twice, the foot, the tip and a corner twice,
// so what joins two of them has no area. Drawn in order: the walls, then the crown (long ones behind).
// `stage` 2 is the same mesh for what they throw (matter_spark.frag): the star at each tip and, past
// the last crystal, the splinters of each beat.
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
layout(location = 9) out vec4 inner;     // how high its light climbs 0..1; how lit by the pointer; its star; px of it in sight from its foot

#define MATTER
#include "glass.glsl"
#include "room.glsl"

const float WALLS = 30.0;
const float SPLINTERS = 54.0;            // eighteen for each of the last three beats
const float CLUSTERS = 8.0;
const float ROOT = 0.60;                 // of half the cover: the part hidden under it

vec4 hash4(float n)
{
    vec4 p = fract(vec4(n) * vec4(0.1031, 0.1030, 0.0973, 0.1099) + vec4(0.13, 0.57, 0.31, 0.79));
    p += dot(p, p.wzxy + 33.33);
    return fract((p.xxyz + p.yzzw) * p.zywx);
}
vec2 spun(vec2 v, float a) { return vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a)); }
float crossOf(vec2 a, vec2 b) { return a.x * b.y - a.y * b.x; }
float toSegment(vec2 p, vec2 a, vec2 b)
{
    vec2 v = b - a;
    return length(p - a - v * clamp(dot(p - a, v) / max(dot(v, v), 1.0), 0.0, 1.0));
}
// The pointer is a magnet and the crystals filings: each one turns toward it as far as its foot lets
// it, some at once and some late (the two followers). What it touches rings like glass: a small, quick
// swing that dies out, higher the shorter it is. `lit`: how much of its light they take.
float feelHand(vec2 foot, vec2 dir, float len, vec4 r, out float lit)
{
    float h = halfSide(), pitch = TAU * mix(15.0, 7.0, clamp(len / (1.5 * h), 0.0, 1.0)) * (0.85 + 0.3 * r.y);
    vec2 to = mix(hand.xy, hand.zw, r.x) - (foot + 0.45 * len * dir);
    float far = length(to) / h, by = feel.x * exp(-0.30 * far * far);
    float turnBy = 0.60 * by * crossOf(dir, to / max(length(to), 1.0)) * smoothstep(0.0, 0.35, far);
    float gap = toSegment(hand.xy, foot, foot + dir * len) / h;
    lit = feel.x * (0.45 + 0.55 * feel.y) * exp(-9.0 * gap * gap);
    vec4 touches[3] = vec4[3](touchA, touchB, touchC);
    for (int i = 0; i < 3; ++i) {
        vec4 t = touches[i];
        if (t.w <= 0.0)
            continue;
        float d = toSegment(t.xy, foot, foot + dir * len) / h, much = t.w * exp(-14.0 * d * d);
        turnBy += 0.060 * much * exp(-3.4 * t.z) * sin(pitch * t.z);
        lit += 0.75 * much * exp(-2.6 * t.z);
    }
    return turnBy;
}
// A crystal grows late or early (`r`), a little too much, and settles.
float grownBy(float r)
{
    float t = clamp((feel.z - 0.42 * r) / 0.58, 0.0, 1.0), b = 1.0 - t;
    return 1.0 - b * b * b + 0.55 * t * b * b * t * 4.0 * step(0.001, b);
}
// A blow (age 0..1): out in an instant, back slowly.
float blow(float age) { return (1.0 - exp(-16.0 * age)) * exp(-3.4 * age) * (1.0 - age); }

void main()
{
    float count = shards + (stage > 1.5 ? SPLINTERS : 0.0);
    float row = floor(qt_MultiTexCoord0.y * (4.0 * count - 1.0) + 0.5);
    float j = floor(row / 4.0), part = row - 4.0 * j;
    vec2 g = vec2(part < 0.5 ? -1.0 : part > 2.5 ? 1.0 : qt_MultiTexCoord0.x * 2.0 - 1.0, part < 1.5 ? 0.0 : 1.0);

    vec4 a = hash4(j + 1.0), b = hash4(j + 101.0), c = hash4(j + 211.0);
    float h = halfSide(), voice = music.y * wake, jelly = music.x * wake, swell = music.w * wake;
    float crown = shards - WALLS, k = j - WALLS;
    bool wall = k < 0.0;
    vec2 cc = centre(), foot, dir;
    float len, wide, lean, blur = 1.0, depth, heard, hit, hidden, lit, star = 0.0, grown = grownBy(c.w);
    vec3 hits;
    at = vec2(0.0); body = vec2(0.0);
    ridges = shoulders = build = axis = state = struck = sparks = inner = vec4(0.0);

    if (j > shards - 0.5) {
        // A splinter: it leaves the rim where its beat struck, slows down in the air, spins and falls.
        float n = j - shards, beat0 = mod(n, 3.0), age = beat0 < 0.5 ? waves.x : beat0 < 1.5 ? waves.y : waves.z;
        float spot = beat0 < 0.5 ? spots.x : beat0 < 1.5 ? spots.y : spots.z, life = (1.0 - age) * wake;
        float turn0 = spot + 0.16 * (a.x - 0.5);
        vec2 rim = rimAt(turn0), out0 = spun(normalize(rim - cc), 1.5 * (a.y - 0.5));
        vec2 p = rim + out0 * h * (0.15 + (0.35 + 1.15 * a.z) * (1.0 - exp(-3.2 * age))) + vec2(0.0, 0.55 * h * age * age);
        float size = h * mix(0.012, 0.040, a.w * a.w) * smoothstep(0.0, 0.06, age), turnAt = TAU * (b.x + (b.y - 0.5) * 3.0 * age);
        float q = max(quiet(p, quietA, 40.0), max(quiet(p, quietB, 60.0), quiet(p, quietC, 30.0)));
        body = vec2(g.x, 2.0 * g.y - 1.0);
        at = p + spun(body * vec2(0.34 + 0.4 * abs(sin(turnAt * 1.7)), 1.0) * size, turnAt);
        // It flashes when one of its faces meets the lamp.
        ridges = vec4(1.0, pow(abs(sin(turnAt * 1.7 + b.z * TAU)), 6.0), life * (1.0 - q), b.w);
        shoulders = vec4(size, 0.0, 0.0, 0.0);
        gl_Position = life * (1.0 - q) < 0.02 || size < 0.2 ? vec4(2.0, 2.0, 0.0, 1.0) : qt_Matrix * vec4(at, 0.0, 1.0);
        return;
    }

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
        len *= 1.0 - 0.28 * quiet(tip, quietB, 120.0);
        foot = cc + rim * (1.0 - ROOT);
        dir = spun(dir, feelHand(foot, dir, len + ROOT * h, b, lit));
        len *= grown * (1.0 + 0.22 * lit);
        hidden = ROOT * h;
        len += hidden;
        foot += dir * h * (0.07 * jelly + 0.62 * hit * (0.55 + 0.45 * b.x)) * grown;
        hidden -= dot(foot - cc - rim * (1.0 - ROOT), dir);
        lean = 0.55 * b.y + 0.35 * hit;
        // The star at its tip: a glint that leaps from one to the next with the treble, the blows, the
        // pointer; at rest only a few keep theirs.
        float leap = fract(turn0 - beat.w * 1.3 + 0.5) - 0.5, leap2 = fract(turn0 + beat.w * 0.9 + 0.5) - 0.5;
        star = 0.75 * step(0.86, c.z) * (0.7 + 0.3 * sin(TAU * (roam * 40.0 / 64.0 * 3.0 + a.w)))
             + 1.15 * music.z * wake * (exp(-leap * leap * 900.0) + exp(-leap2 * leap2 * 900.0))
             + 0.8 * min(hit, 1.0) * step(0.62, b.w) + 1.1 * lit * lit;
        star *= smoothstep(0.7, 1.0, grown);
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
        dir = spun(dir, feelHand(foot, dir, len, b, lit));
        len *= mix(0.55, 1.0, grown);
        hidden = 0.22 * h;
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
    // The light that climbs inside it: as high as what it hears is loud; at rest, each at its own height.
    inner = vec4(mix(0.30 + 0.45 * a.w, 0.10 + 1.05 * heard, wake * (wall ? 0.6 : 1.0)) + 0.5 * min(lit, 1.4) + 0.5 * min(hit, 1.0), min(lit, 1.5), star, hidden);
    if (stage > 1.5) {
        vec2 tip = foot + dir * len + vec2(-dir.y, dir.x) * build.z;
        star *= 1.0 - max(quiet(tip, quietA, 40.0), max(quiet(tip, quietB, 40.0), quiet(tip, quietC, 30.0)));     // never on the text
        float size = h * (0.10 + 0.16 * min(star, 1.6)) * (0.7 + 0.6 * c.y);
        body = vec2(g.x, 2.0 * g.y - 1.0);
        at = tip + body * size;
        ridges = vec4(0.0, hit + lit, star, 0.0);
        shoulders = vec4(size, 0.0, 0.0, 0.0);
        gl_Position = wall || star < 0.06 || len < 0.7 * h ? vec4(2.0, 2.0, 0.0, 1.0) : qt_Matrix * vec4(at, 0.0, 1.0);
        return;
    }
    // One with no room to grow is not drawn at all.
    gl_Position = len < 0.05 * h ? vec4(2.0, 2.0, 0.0, 1.0) : qt_Matrix * vec4(at, 0.0, 1.0);
}
