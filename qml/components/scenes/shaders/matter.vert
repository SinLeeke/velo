#version 440
#extension GL_GOOGLE_include_directive : require

// The shards of «Materia»: plates of cut glass that came off the cover's rim and orbit it in depth.
// One quad each. The mesh is a ribbon two vertices wide (GridMesh 1 x n) with four rows a shard:
// a corner twice, the top edge, the bottom edge and a corner twice, so what joins two shards has
// no area. They are drawn in order: the far ones first.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 at;        // px of the scene
layout(location = 1) out vec2 plate;     // on the shard, -1..1
layout(location = 2) out vec4 frameX;    // the shard's axes in the room; w: its seed
layout(location = 3) out vec4 frameY;    // w: half its side, px
layout(location = 4) out vec4 frameZ;    // w: depth, -1 far .. 1 near
layout(location = 5) out vec4 home;      // where on the art it came from (0..1); alpha; how hit it is
layout(location = 6) out vec4 sparks;

#include "glass.glsl"

vec4 hash4(float n)
{
    vec4 p = fract(vec4(n) * vec4(0.1031, 0.1030, 0.0973, 0.1099) + vec4(0.13, 0.57, 0.31, 0.79));
    p += dot(p, p.wzxy + 33.33);
    return fract((p.xxyz + p.yzzw) * p.zywx);
}
mat3 turnAround(vec3 u, float a)
{
    float c = cos(a), s = sin(a), k = 1.0 - c;
    return mat3(c + k * u.x * u.x, k * u.x * u.y + s * u.z, k * u.x * u.z - s * u.y,
                k * u.x * u.y - s * u.z, c + k * u.y * u.y, k * u.y * u.z + s * u.x,
                k * u.x * u.z + s * u.y, k * u.y * u.z - s * u.x, c + k * u.z * u.z);
}
// A blow (age 0..1): out in an instant, back slowly.
float blow(float age) { return (1.0 - exp(-14.0 * age)) * exp(-3.2 * age) * (1.0 - age); }

void main()
{
    float row = floor(qt_MultiTexCoord0.y * (4.0 * shards - 1.0) + 0.5);
    float j = floor(row / 4.0), part = row - 4.0 * j;
    vec2 g = vec2(part < 0.5 ? -1.0 : part > 2.5 ? 1.0 : qt_MultiTexCoord0.x * 2.0 - 1.0, part < 1.5 ? -1.0 : 1.0);

    vec4 a = hash4(j + 1.0), b = hash4(j + 101.0), c = hash4(j + 211.0);
    float h = halfSide(), deep = mix(-1.0, 1.0, (j + 0.5) / shards);
    float voice = music.y * wake, jelly = music.x * wake, swell = music.w * wake;

    // The orbit: slower the farther it is; each one breathes out into the room and back to the rim.
    float far0 = pow(a.y, 1.5);
    float breath = 0.5 - 0.5 * cos(TAU * (roam * (24.0 + floor(24.0 * a.z)) / 64.0 + a.w));
    float out0 = far0 * (0.30 + 0.70 * breath);
    float angle = TAU * (a.x + roam * (6.0 + floor(14.0 * (1.0 - far0))) / 64.0);
    vec2 cc = centre();
    float lean = clamp((area.x - 2.0 * cc.x) / area.x, -0.6, 0.6);
    angle -= lean * 0.9 * sin(angle);
    vec2 dir = vec2(cos(angle), sin(angle));

    // The beat: what was struck flies, more the nearer it was.
    float here = atan(dir.x, -dir.y) / TAU;
    vec3 gap = abs(fract(here - spots.xyz + 0.5) - 0.5);
    vec3 hits = vec3(blow(waves.x), blow(waves.y), blow(waves.z)) * exp(-gap * gap * 40.0) * wake;
    float hit = hits.x + hits.y + hits.z;

    vec2 rim = rimAt(here) - cc;
    vec2 side = smoothstep(-0.5, 0.5, dir), space = mix(cc, area - cc, side);
    vec2 edge = dir * max(space, vec2(1.3 * h));
    out0 += hit * (0.16 + 0.20 * b.x) + 0.05 * jelly + 0.05 * swell * a.y;
    vec2 place = mix(rim * (0.98 + 0.14 * b.y), edge * 1.08, clamp(out0, 0.0, 1.25));
    // The voice carries them across the orbit, in a slow wave.
    vec2 across = vec2(-dir.y, dir.x);
    place += across * h * (0.05 + 0.26 * voice) * sin(TAU * (flow + a.w) + 3.0 * out0) * (0.3 + out0);

    float size = h * (0.045 + 0.035 * b.z + 0.20 * pow(b.w, 5.0)) * (0.75 + 0.7 * smoothstep(0.0, 0.7, out0));
    size *= deep > 0.86 ? 1.9 : 1.0;                         // a few come very near
    vec3 axis = normalize(c.xyz - 0.5 + vec3(0.001, 0.0, 0.0));
    float roll = TAU * (c.w + roam * (24.0 + floor(56.0 * b.x)) / 32.0) + 1.6 * hit + 0.5 * jelly * (b.y - 0.5);
    mat3 r = turnAround(axis, roll);

    vec3 corner3 = r * vec3(g * size, 0.0);
    float z = deep * 0.75 * h * (0.4 + out0) + corner3.z;
    float w = max(1.0 - z / (3.4 * h), 0.25);                // a lens, looking at the cover's centre
    vec2 px = cc + (place + corner3.xy) / w;

    at = px;
    plate = g;
    frameX = vec4(r[0], j);
    frameY = vec4(r[1], size / w);
    frameZ = vec4(r[2], deep);
    home = vec4(0.5 + 0.5 * clamp(rim / h, -1.0, 1.0) * 0.86, 1.0, hit);
    sparks.xy = cc + (rimAt(beat.w) - cc) * 1.35;
    sparks.zw = cc + (rimAt(0.5 - beat.w * 0.7) - cc) * 1.9;
    gl_Position = (qt_Matrix * vec4(px, 0.0, 1.0)) * w;      // w: the plate's face is read in perspective
}
