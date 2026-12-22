#version 440
#extension GL_GOOGLE_include_directive : require

// One shard: a plate of polished glass with a bevelled edge. Each facet faces its own way, so each
// one bends another piece of the picture and catches the studio's lamps at another moment.
layout(location = 0) in vec2 at;
layout(location = 1) in vec2 plate;
layout(location = 2) in vec4 frameX;
layout(location = 3) in vec4 frameY;
layout(location = 4) in vec4 frameZ;
layout(location = 5) in vec4 home;
layout(location = 6) in vec4 sparks;
layout(location = 0) out vec4 fragColor;
#include "glass.glsl"
#include "room.glsl"
layout(binding = 1) uniform sampler2D artNow;
layout(binding = 2) uniform sampler2D artBefore;
layout(binding = 3) uniform sampler2D sea;
#include "glass_optics.glsl"

float rnd(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void main()
{
    float seed = floor(frameX.w + 0.5), h = halfSide();
    // The outline: five or six cuts.
    float sides = rnd(seed) < 0.5 ? 5.0 : 6.0;
    float d = -9.0, d2 = -9.0;
    vec2 way = vec2(0.0), way2 = vec2(0.0);
    for (int i = 0; i < 6; ++i) {
        if (float(i) >= sides)
            break;
        float a = TAU * (float(i) + 0.62 * rnd(seed * 7.0 + float(i))) / sides + seed;
        vec2 u = vec2(cos(a), sin(a));
        float e = dot(plate, u) - 0.46 - 0.34 * rnd(seed * 3.0 + float(i) * 5.0);
        if (e > d) { d2 = d; way2 = way; d = e; way = u; }
        else if (e > d2) { d2 = e; way2 = u; }
    }
    float side = max(frameY.w, 1.0), px = max(fwidth(plate.x) + fwidth(plate.y), 1e-4) * 0.75;
    float near = max(frameZ.w - 0.86, 0.0) / 0.14, blur = 1.0 + 7.0 * near;
    float solid = clamp(0.5 - d / (px * blur), 0.0, 1.0) * home.z;
    if (solid <= 0.0)
        discard;

    // The facets: a flat table, and a bevel along each cut that leans outwards.
    float bevel = 0.20 + 0.10 * rnd(seed + 0.5);
    float onBevel = clamp(0.5 + (d + bevel) / (px * blur), 0.0, 1.0);
    vec2 lean = mix(way, way2, clamp(0.5 - 0.5 * (d - d2) / (px * blur), 0.0, 0.5));
    vec3 flatN = vec3(0.10 * (vec2(rnd(seed + 2.0), rnd(seed + 3.0)) - 0.5), 1.0);
    vec3 n = normalize(mix(flatN, vec3(lean * 0.95, 1.0), onBevel));
    n = n.x * frameX.xyz + n.y * frameY.xyz + n.z * frameZ.xyz;
    n = normalize(n.z < 0.0 ? -n : n);

    vec3 through = refract(vec3(0.0, 0.0, -1.0), n, 1.0 / 1.52);
    vec2 bend = through.xy / max(-through.z, 0.2) * (0.9 * h + side);
    const float split = 0.07;
    vec2 pr = at + bend * (1.0 - split), pg = at + bend, pb = at + bend * (1.0 + split);
    vec3 light = vec3(seaAt(pr).r, seaAt(pg).g, seaAt(pb).b);
    float q = calm(at);
    vec3 seen = light;
    if (hasArt > 0.5) {
        vec3 pic = vec3(artAt(wallUv(pr), 2.0).r, artAt(wallUv(pg), 2.0).g, artAt(wallUv(pb), 2.0).b);
        // Each one took its piece of the cover with it.
        vec3 own = artAt(home.xy + plate * 0.07 + n.xy * 0.10, 1.5);
        pic = mix(pic, own, 0.55);
        seen = light * 0.5 + mix(vec3(lumOf(pic)), pic, 1.3) * (0.55 + 1.6 * lumOf(light));
        seen = max(seen, 0.0);
        seen = mix(seen, lumOf(seen) * light / max(lumOf(light), 0.004), 0.7 * q);
    }
    float fres = 0.05 + 0.95 * pow(1.0 - n.z, 4.0);
    vec3 col = mix(seen, seaAt(at + n.xy * 2.4 * h) * 1.7, fres);

    vec2 m = facing(n);
    // A flat facet meets a lamp whole, so the lamps are wider and softer here than on the drops.
    float flash = box(m - vec2(0.0, 0.62), vec2(0.42, 0.20), 0.10) + 0.4 * box(m - vec2(0.05, -0.80), vec2(0.5, 0.10), 0.08);
    float rimLine = 1.0 - smoothstep(0.0, 1.6, abs(d / px + 1.2));
    float ridge = 1.0 - smoothstep(0.0, 1.3, abs((d + bevel) / px));
    float lit = 0.35 + 0.65 * max(m.y, 0.0);
    vec3 white = mix(vec3(1.0), light / max(lumOf(light), 0.02), 0.25);
    vec3 shine = white * (0.85 * flash * (0.55 + 0.45 * plate.y * sign(m.y)) + (0.55 * rimLine + 0.22 * ridge) * lit) / blur;

    vec2 toA = (sparks.xy - at) / h, toB = (sparks.zw - at) / h;
    float lamp = exp(-dot(toA, toA) * 2.2) + exp(-dot(toB, toB) * 2.2);
    shine += toLinear(pop.rgb) * (rimLine * 1.8 + 0.5 * onBevel * flash + 0.35 * onBevel * step(0.86, rnd(seed + 9.0))) * lamp * music.z * wake;
    shine += toLinear(pop.rgb) * home.w * (rimLine + 0.4 * onBevel) * step(0.6, rnd(seed + 9.0));

    // Far away the air takes them.
    float haze = 0.55 * smoothstep(0.2, -1.0, frameZ.w);
    col = mix(col, seaAt(at), haze);
    shine *= 1.0 - haze;
    fragColor = vec4(finish(at, col, shine, 1.0, q), 1.0) * solid * (1.0 - 0.45 * near) * qt_Opacity;
}
